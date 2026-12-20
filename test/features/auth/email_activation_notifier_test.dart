import 'dart:async';
import 'dart:convert';
import 'package:dict_ai/core/error/app_exception.dart';
import 'package:dict_ai/core/network/api_client.dart';
import 'package:dict_ai/core/storage/secure_storage.dart';
import 'package:dict_ai/features/auth/data/auth_api.dart';
import 'package:dict_ai/features/auth/data/dto/register_request.dart';
import 'package:dict_ai/features/auth/presentation/auth_notifier.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../support/fakes.dart';
import '../../support/registration_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ScriptedAdapter adapter;
  late Dio dio;
  late AuthApi api;
  late AuthNotifier auth;
  late DateTime clock;
  var keyNumber = 0;
  const storage = SecureStorage();
  setUp(() {
    resetStorageFakes();
    keyNumber = 0;
    clock = DateTime.utc(2026, 12, 5);
    adapter = ScriptedAdapter();
    dio = createDio(baseUrl: 'https://fixture.invalid', storage: storage)
      ..httpClientAdapter = adapter;
    api = AuthApi(dio, now: () => clock);
    auth = AuthNotifier(
      api,
      storage,
      now: () => clock,
      newRegistrationKey: () => 'fixture-registration-key-${++keyNumber}',
    );
  });
  tearDown(() {
    if (auth.mounted) auth.dispose();
    dio.close(force: true);
  });
  Map<String, dynamic> challenge(String id, {int ttl = 600, int wait = 60}) =>
      registrationFixture(
        clock: clock,
        challengeId: id,
        codeTtl: ttl,
        wait: wait,
      );
  Future<void> start({int lifetime = 1800}) async {
    adapter.enqueue(202, registrationFixture(clock: clock, lifetime: lifetime));
    await auth.register(
      email: ' owner@example.invalid ',
      password: 'password',
      onSuccess: () {},
    );
  }

  Future<void> waitRequests(int count) async {
    for (var i = 0; i < 100 && adapter.requests.length < count; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(adapter.requests, hasLength(count));
  }

  void limit(String code, String retry) {
    adapter.defer().complete(
      ResponseBody.fromString(
        jsonEncode({'code': code}),
        429,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
          'retry-after': [retry],
        },
      ),
    );
  }

  test(
    'register automatically obtains attempt but cannot access session before verification',
    () async {
      await start();
      expect(
        auth.state.pending!.registrationToken,
        'fixture-capability-attempt-a',
      );
      expect(
        adapter.requests.single.headers['Idempotency-Key'],
        'fixture-registration-key-1',
      );
      expect(await auth.hasValidSession(), isFalse);
      expect(await storage.getToken(), isNull);
      expect(await storage.getEmail(), isNull);
      expect(adapter.requests, hasLength(1));
    },
  );
  test(
    'verify sends capability and leading zeros, saves JWT and never logs in again',
    () async {
      await start();
      adapter.enqueue(200, verifiedFixture(clock));
      await auth.verifyEmail('001234');
      expect(adapter.requests.last.data, {
        'registration_token': 'fixture-capability-attempt-a',
        'challenge_id': 'challenge-a',
        'code': '001234',
      });
      expect(auth.state.pending, isNull);
      expect(auth.state.status, AuthStatus.success);
      expect(await auth.hasValidSession(), isTrue);
      expect(await storage.getToken(), registrationJwt(clock));
      expect(await storage.getEmail(), 'owner@example.invalid');
      expect(adapter.requests.any((r) => r.path == '/auth/login'), isFalse);
    },
  );
  test('incomplete codes never submit', () async {
    await start();
    for (final code in ['', '123', '12a456', '1234567']) {
      await auth.verifyEmail(code);
    }
    expect(adapter.requests, hasLength(1));
  });
  test(
    'ambiguous register retry reuses key; explicit new registration uses a new UUID intent',
    () async {
      final first = adapter.defer();
      final request = auth.register(
        email: 'a@b.c',
        password: 'password',
        onSuccess: () {},
      );
      await waitRequests(1);
      first.completeError(
        DioException(
          requestOptions: adapter.requests.last,
          type: DioExceptionType.receiveTimeout,
        ),
      );
      await request;
      adapter.enqueue(202, registrationFixture(clock: clock));
      await auth.register(
        email: 'a@b.c',
        password: 'password',
        onSuccess: () {},
      );
      expect(
        adapter.requests[0].headers['Idempotency-Key'],
        adapter.requests[1].headers['Idempotency-Key'],
      );
      adapter.enqueue(200, {'status': 'cancelled'});
      await auth.cancelRegistration();
      adapter.enqueue(202, registrationFixture(clock: clock, id: 'attempt-b'));
      await auth.register(
        email: 'a@b.c',
        password: 'password',
        onSuccess: () {},
      );
      expect(
        adapter.requests.last.headers['Idempotency-Key'],
        'fixture-registration-key-2',
      );
    },
  );
  test(
    'changed credentials after failed start receive new key; no automatic registration replay',
    () async {
      adapter.enqueue(503, '');
      await auth.register(
        email: 'a@b.c',
        password: 'password',
        onSuccess: () {},
      );
      expect(adapter.requests, hasLength(1));
      adapter.enqueue(202, registrationFixture(clock: clock));
      await auth.register(
        email: 'a@b.c',
        password: 'different',
        onSuccess: () {},
      );
      expect(
        adapter.requests.last.headers['Idempotency-Key'],
        'fixture-registration-key-2',
      );
    },
  );

  for (final terminal in [
    'registration_expired',
    'registration_cancelled',
    'registration_superseded',
    'registration_inactive',
  ]) {
    test(
      'register timeout → $terminal → explicit submit gets new key',
      () async {
        final response = adapter.defer();
        final first = auth.register(
          email: 'a@b.c',
          password: 'password',
          onSuccess: () {},
        );
        await waitRequests(1);
        response.completeError(
          DioException(
            requestOptions: adapter.requests.last,
            type: DioExceptionType.receiveTimeout,
          ),
        );
        await first;
        adapter.enqueue(410, {'code': terminal});
        await auth.register(
          email: 'a@b.c',
          password: 'password',
          onSuccess: () {},
        );
        expect(
          adapter.requests[0].headers['Idempotency-Key'],
          adapter.requests[1].headers['Idempotency-Key'],
        );
        expect(auth.state.editEmail, isTrue);
        adapter.enqueue(202, registrationFixture(clock: clock));
        await auth.register(
          email: 'a@b.c',
          password: 'password',
          onSuccess: () {},
        );
        expect(
          adapter.requests.last.headers['Idempotency-Key'],
          'fixture-registration-key-2',
        );
      },
    );
  }
  test(
    'uncertain register retry preserves key through rate limiting',
    () async {
      final response = adapter.defer();
      final first = auth.register(
        email: 'a@b.c',
        password: 'password',
        onSuccess: () {},
      );
      await waitRequests(1);
      response.completeError(
        DioException(
          requestOptions: adapter.requests.last,
          type: DioExceptionType.receiveTimeout,
        ),
      );
      await first;
      limit('rate_limited', '20');
      await auth.register(
        email: 'a@b.c',
        password: 'password',
        onSuccess: () {},
      );
      expect(auth.state.errorMessage, contains('Too many requests'));
      clock = clock.add(const Duration(seconds: 21));
      adapter.enqueue(202, registrationFixture(clock: clock));
      await auth.register(
        email: 'a@b.c',
        password: 'password',
        onSuccess: () {},
      );
      expect(
        adapter.requests.map((r) => r.headers['Idempotency-Key']).toSet(),
        {'fixture-registration-key-1'},
      );
    },
  );
  test(
    'leaving a failed registration form clears its RAM retry credentials/key',
    () async {
      adapter.enqueue(503, '');
      await auth.register(
        email: 'a@b.c',
        password: 'password',
        onSuccess: () {},
      );
      auth.abandonPublicPage(verification: false);
      await Future<void>.delayed(Duration.zero);
      adapter.enqueue(202, registrationFixture(clock: clock));
      await auth.register(
        email: 'a@b.c',
        password: 'password',
        onSuccess: () {},
      );
      expect(
        adapter.requests.last.headers['Idempotency-Key'],
        'fixture-registration-key-2',
      );
    },
  );
  test(
    'successful resend rotates challenge and preserves total lifetime / verify limit',
    () async {
      await start();
      final original = auth.state.pending!;
      limit('attempts_exhausted', '120');
      await auth.verifyEmail('123456');
      final verifyLimit = auth.state.pending!.verifyAt;
      clock = clock.add(const Duration(seconds: 60));
      adapter.enqueue(
        202,
        registrationFixture(
          clock: clock,
          challengeId: 'rotated',
          lifetime: 1740,
          wait: 17,
        ),
      );
      await auth.resendCode(onSuccess: () {});
      expect(adapter.requests.last.data, {
        'registration_token': original.registrationToken,
        'challenge_id': original.challengeId,
      });
      expect(auth.state.pending!.challengeId, 'rotated');
      expect(
        auth.state.pending!.registrationEndsAt,
        original.registrationEndsAt,
      );
      expect(auth.state.pending!.verifyAt, verifyLimit);
      expect(
        auth.state.pending!.resendAt,
        clock.add(const Duration(seconds: 17)),
      );
    },
  );
  test(
    'resend network retry uses old challenge and restores current reference without extending deadline',
    () async {
      await start();
      clock = clock.add(const Duration(minutes: 1));
      final response = adapter.defer();
      final request = auth.resendCode(onSuccess: () {});
      await waitRequests(2);
      response.completeError(
        DioException(
          requestOptions: adapter.requests.last,
          type: DioExceptionType.connectionError,
        ),
      );
      await request;
      expect(auth.state.pending!.challengeId, 'challenge-a');
      adapter.enqueue(
        202,
        registrationFixture(
          clock: clock,
          challengeId: 'server-current',
          lifetime: 1740,
          wait: 0,
        ),
      );
      await auth.resendCode(onSuccess: () {});
      expect(adapter.requests[1].data, adapter.requests[2].data);
      expect(auth.state.pending!.challengeId, 'server-current');
    },
  );
  for (final code in ['invalid_code', 'code_expired', 'challenge_superseded']) {
    test('$code is safe and keeps current registration', () async {
      await start();
      final original = auth.state.pending!;
      adapter.enqueue(code == 'challenge_superseded' ? 409 : 400, {
        'code': code,
        'error': 'private raw data',
      });
      await auth.verifyEmail('123456');
      expect(auth.state.pending!.registrationToken, original.registrationToken);
      expect(auth.state.errorMessage, isNot(contains('private raw data')));
      expect(await storage.getToken(), isNull);
    });
  }
  for (final code in [
    'registration_expired',
    'registration_cancelled',
    'registration_superseded',
    'registration_inactive',
    'confirmation_replay_expired',
    'registration_invalid',
    'registration_completed',
    'challenge_conflict',
  ]) {
    test('$code clears capability and chooses safe re-entry', () async {
      await start();
      final status = code == 'registration_invalid'
          ? 400
          : code == 'registration_completed' || code == 'challenge_conflict'
          ? 409
          : 410;
      adapter.enqueue(status, {'code': code});
      await auth.verifyEmail('123456');
      expect(auth.state.pending, isNull);
      expect(await storage.getToken(), isNull);
      expect(
        auth.state.editEmail,
        code != 'confirmation_replay_expired' &&
            code != 'registration_completed',
      );
    });
  }
  test(
    '429 verify and resend limits are separate; malformed Retry-After falls back safely',
    () async {
      await start();
      final pending = auth.state.pending!;
      limit('attempts_exhausted', 'invalid');
      await auth.verifyEmail('123456');
      expect(
        auth.state.pending!.verifyAt,
        clock.add(const Duration(seconds: 60)),
      );
      expect(auth.state.pending!.resendAt, pending.resendAt);
      clock = clock.add(const Duration(seconds: 60));
      limit('resend_cooldown', '19');
      await auth.resendCode(onSuccess: () {});
      expect(
        auth.state.pending!.resendAt,
        clock.add(const Duration(seconds: 19)),
      );
      expect(auth.state.pending!.expiresAt, pending.expiresAt);
    },
  );
  test('ordinary 503/network error never cancels registration', () async {
    await start();
    final original = auth.state.pending!;
    adapter.enqueue(503, '');
    await auth.verifyEmail('123456');
    expect(auth.state.pending!.registrationId, original.registrationId);
    expect(auth.state.errorMessage, contains('temporarily unavailable'));
    adapter.enqueue(200, verifiedFixture(clock));
    await auth.verifyEmail('123456');
    expect(auth.state.status, AuthStatus.success);
  });
  test(
    'explicit cancellation clears local state before network completes, and does not erase new attempt',
    () async {
      await start();
      final response = adapter.defer();
      final cancel = auth.cancelRegistration();
      expect(auth.state.pending, isNull);
      expect(auth.state.editEmail, isTrue);
      await waitRequests(2);
      expect(adapter.requests.last.data, {
        'registration_token': 'fixture-capability-attempt-a',
      });
      adapter.enqueue(202, registrationFixture(clock: clock, id: 'new'));
      await auth.register(
        email: 'a@b.c',
        password: 'password',
        onSuccess: () {},
      );
      response.complete(ScriptedAdapter.reply(503, ''));
      await cancel;
      expect(auth.state.pending!.registrationId, 'new');
    },
  );
  test(
    'failed cancellation still clears RAM attempt with a safe message',
    () async {
      await start();
      adapter.enqueue(503, '');
      await auth.cancelRegistration();
      expect(auth.state.pending, isNull);
      expect(auth.state.errorMessage, contains('could not be confirmed'));
    },
  );
  test('total expiry fences late verify and blocks JWT publication', () async {
    await start(lifetime: 2);
    final response = adapter.defer();
    final verify = auth.verifyEmail('123456');
    await waitRequests(2);
    clock = clock.add(const Duration(seconds: 3));
    auth.checkRegistrationExpiry();
    response.complete(ScriptedAdapter.reply(200, verifiedFixture(clock)));
    await verify;
    expect(auth.state.pending, isNull);
    expect(auth.state.editEmail, isTrue);
    expect(await storage.getToken(), isNull);
  });
  test(
    'late register after cancel is discarded and its own capability is cancelled',
    () async {
      final response = adapter.defer();
      final old = auth.register(
        email: 'old@b.c',
        password: 'password',
        onSuccess: () => fail('stale callback'),
      );
      await waitRequests(1);
      auth.cancelActivation(editEmail: true);
      adapter.enqueue(202, registrationFixture(clock: clock, id: 'new'));
      await auth.register(
        email: 'new@b.c',
        password: 'password',
        onSuccess: () {},
      );
      adapter.enqueue(200, {'status': 'cancelled'});
      response.complete(
        ScriptedAdapter.reply(
          202,
          registrationFixture(clock: clock, id: 'old'),
        ),
      );
      await old;
      await waitRequests(3);
      expect(auth.state.pending!.registrationId, 'new');
      expect(adapter.requests.last.data, {
        'registration_token': 'fixture-capability-old',
      });
    },
  );
  for (final resend in [false, true]) {
    test(
      'late ${resend ? 'resend' : 'verify'} after cancellation cannot affect replacement',
      () async {
        await start();
        clock = clock.add(const Duration(minutes: 1));
        final response = adapter.defer();
        final old = resend
            ? auth.resendCode(onSuccess: () => fail('stale resend'))
            : auth.verifyEmail('123456');
        await waitRequests(2);
        adapter.enqueue(200, {'status': 'cancelled'});
        await auth.cancelRegistration();
        adapter.enqueue(202, registrationFixture(clock: clock, id: 'new'));
        await auth.register(
          email: 'new@b.c',
          password: 'password',
          onSuccess: () {},
        );
        response.complete(
          ScriptedAdapter.reply(
            resend ? 202 : 200,
            resend
                ? registrationFixture(clock: clock, challengeId: 'old-rotated')
                : verifiedFixture(clock),
          ),
        );
        await old;
        expect(auth.state.pending!.registrationId, 'new');
        expect(await storage.getToken(), isNull);
      },
    );
  }
  test(
    'double presses and conflicting verify/resend issue only one request',
    () async {
      await start();
      clock = clock.add(const Duration(minutes: 1));
      final response = adapter.defer();
      final first = auth.verifyEmail('123456');
      await auth.verifyEmail('123456');
      await auth.resendCode(onSuccess: () => fail('busy'));
      await waitRequests(2);
      response.complete(ScriptedAdapter.reply(400, {'code': 'invalid_code'}));
      await first;
      expect(adapter.requests, hasLength(2));
    },
  );
  test('cold restart has no registration state or persisted secret', () async {
    await start();
    auth.dispose();
    auth = AuthNotifier(api, storage, now: () => clock);
    expect(auth.state.pending, isNull);
    expect(await storage.getEmail(), isNull);
    expect(await storage.getToken(), isNull);
    expect(await auth.hasValidSession(), isFalse);
  });
  test('login email_unverified never invokes email-only resend', () async {
    adapter.enqueue(403, {'code': 'email_unverified'});
    await auth.login(
      email: 'pending@b.c',
      password: 'password',
      onSuccess: () => fail('pending'),
    );
    expect(auth.state.offerRecovery, isTrue);
    expect(auth.state.pending, isNull);
    await auth.resendCode(onSuccess: () => fail('no capability'));
    expect(adapter.requests, hasLength(1));
  });
  test(
    'all activation operations strip stale Bearer without logout, refresh or replay',
    () async {
      await storage.saveToken('old-session');
      for (final path in [
        '/auth/register',
        '/auth/login',
        '/auth/verify-email',
        '/auth/resend-code',
        '/auth/cancel-registration',
      ]) {
        for (final status in [400, 401, 403, 410, 429, 503]) {
          adapter.enqueue(status, '');
          await expectLater(
            dio.post(path, data: {}),
            throwsA(isA<DioException>()),
          );
          expect(adapter.requests.last.headers['Authorization'], isNull);
          expect(await storage.getToken(), 'old-session');
        }
      }
      expect(adapter.requests, hasLength(30));
      expect(adapter.requests.any((r) => r.path == '/auth/refresh'), isFalse);
    },
  );
  test(
    'DTO rejects old email-only response, missing JWT type, or malformed deadline',
    () async {
      for (final body in [
        {},
        {'challenge_id': 'old', 'expires_in': 600, 'resend_after': 60},
        {
          ...registrationFixture(clock: clock),
          'registration_expires_at': '2026-12-05',
        },
      ]) {
        adapter.enqueue(202, body);
        await expectLater(
          api.register(
            const RegisterRequest(email: 'a@b.c', password: 'password'),
            idempotencyKey: 'fixture-registration-key',
          ),
          throwsA(isA<ApiFailure>()),
        );
      }
      adapter.enqueue(200, {
        'status': 'verified',
        'token': registrationJwt(clock),
      });
      await expectLater(
        api.verifyEmail(
          registrationToken: 'cap',
          challengeId: 'ref',
          code: '000001',
        ),
        throwsA(isA<ApiFailure>()),
      );
    },
  );
  for (final newer in [false, true]) {
    test(
      'cancel verification during OS JWT write rolls back and preserves newer session=$newer',
      () async {
        final secrets = _BlockingTokenWrite();
        final guarded = SecureStorage(
          secrets: secrets,
          preferences: _EmptyPreferences(),
          namespace: 'verify-write-$newer',
        );
        final notifier = AuthNotifier(api, guarded, now: () => clock);
        addTearDown(notifier.dispose);
        adapter.enqueue(202, registrationFixture(clock: clock));
        await notifier.register(
          email: 'a@b.c',
          password: 'password',
          onSuccess: () {},
        );
        adapter.enqueue(200, verifiedFixture(clock));
        final verify = notifier.verifyEmail('000001');
        await secrets.started.future;
        adapter.enqueue(200, {'status': 'cancelled'});
        await notifier.cancelRegistration();
        final next = newer
            ? guarded.saveToken('newer-session')
            : Future<void>.value();
        secrets.release.complete();
        await verify;
        await next;
        expect(await guarded.getToken(), newer ? 'newer-session' : null);
        expect(notifier.state.pending, isNull);
        expect(notifier.state.status, isNot(AuthStatus.success));
      },
    );
  }

  test(
    'lost verify response retries exact capability/challenge/code and receives JWT without login',
    () async {
      await start();
      final response = adapter.defer();
      final first = auth.verifyEmail('001234');
      await waitRequests(2);
      response.completeError(
        DioException(
          requestOptions: adapter.requests.last,
          type: DioExceptionType.receiveTimeout,
        ),
      );
      await first;
      expect(auth.state.pending, isNotNull);
      expect(await storage.getToken(), isNull);
      expect(adapter.requests, hasLength(2));
      adapter.enqueue(200, verifiedFixture(clock));
      await auth.verifyEmail('001234');
      expect(adapter.requests[1].data, adapter.requests[2].data);
      expect(await storage.getToken(), registrationJwt(clock));
      expect(adapter.requests.any((r) => r.path == '/auth/login'), isFalse);
    },
  );
  for (final dispose in [false, true]) {
    test(
      'verification OS write after ${dispose ? 'dispose' : 'total expiry'} cannot publish JWT',
      () async {
        final secrets = _BlockingTokenWrite();
        final guarded = SecureStorage(
          secrets: secrets,
          preferences: _EmptyPreferences(),
          namespace: 'expiry-write-$dispose',
        );
        final notifier = AuthNotifier(api, guarded, now: () => clock);
        addTearDown(() {
          if (notifier.mounted) notifier.dispose();
        });
        adapter.enqueue(202, registrationFixture(clock: clock, lifetime: 2));
        await notifier.register(
          email: 'a@b.c',
          password: 'password',
          onSuccess: () {},
        );
        adapter.enqueue(200, verifiedFixture(clock));
        final verification = notifier.verifyEmail('001234');
        await secrets.started.future;
        if (dispose) {
          notifier.dispose();
        } else {
          clock = clock.add(const Duration(seconds: 3));
          notifier.checkRegistrationExpiry();
        }
        secrets.release.complete();
        await verification;
        expect(await guarded.getToken(), isNull);
        expect(await guarded.getEmail(), isNull);
      },
    );
  }
  for (final newerLogin in [false, true]) {
    test(
      'cancel during OS token write rolls back without deleting newer login=$newerLogin',
      () async {
        final secrets = _BlockingTokenWrite();
        final guardedStorage = SecureStorage(
          secrets: secrets,
          preferences: _EmptyPreferences(),
          namespace: 'cancel-write-$newerLogin',
        );
        final guardedAuth = AuthNotifier(api, guardedStorage, now: () => clock);
        addTearDown(guardedAuth.dispose);
        String encode(Object value) => base64Url
            .encode(utf8.encode(jsonEncode(value)))
            .replaceAll('=', '');
        final jwt =
            '${encode({'alg': 'HS256'})}.${encode({'iss': 'dictai-auth-v2', 'aud': 'dictai-user', 'user_id': 'owner', 'exp': clock.add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000})}.fixture';
        adapter.enqueue(200, {'token': jwt});
        var callbacks = 0;
        final login = guardedAuth.login(
          email: 'old@example.invalid',
          password: 'password',
          onSuccess: () => callbacks++,
        );
        await secrets.started.future;
        guardedAuth.cancelActivation(editEmail: true);
        adapter.enqueue(202, challenge('pending-new-registration'));
        await guardedAuth.register(
          email: 'new@example.invalid',
          password: 'password',
          onSuccess: () {},
        );
        final replacement = newerLogin
            ? guardedStorage.saveToken('newer-session')
            : Future<void>.value();
        secrets.release.complete();
        await login;
        await replacement;
        expect(callbacks, 0);
        expect(guardedAuth.state.pending!.email, 'new@example.invalid');
        expect(
          await guardedStorage.getToken(),
          newerLogin ? 'newer-session' : null,
        );
        expect(await guardedStorage.getEmail(), isNull);
        if (!newerLogin) expect(await guardedAuth.hasValidSession(), isFalse);
      },
    );
  }
  test(
    'failed logout then cancelled login preserves suppression; later authorized login works',
    () async {
      final secrets = _BlockingTokenWrite()..block = false;
      final guarded = SecureStorage(
        secrets: secrets,
        preferences: _EmptyPreferences(),
        namespace: 'suppressed-cancellation',
      );
      await guarded.saveToken('locally-revoked-token');
      secrets.failDelete = true;
      await expectLater(guarded.deleteToken(), throwsA(isA<AppException>()));
      expect(guarded.credentialCleanupPending, isTrue);
      secrets.failDelete = false;
      secrets.block = true;
      var current = true;
      final publication = guarded.saveSessionIfCurrent(
        email: 'new@example.invalid',
        token: 'cancelled-token',
        isCurrent: () => current,
      );
      await secrets.started.future;
      current = false;
      secrets.release.complete();
      expect(await publication, isFalse);
      expect(guarded.credentialCleanupPending, isTrue);
      expect(await guarded.getToken(), isNull);
      expect(await guarded.readCredential(), isNull);
      expect(await guarded.hasToken(), isFalse);
      final protected = createDio(
        baseUrl: 'https://fixture.invalid',
        storage: guarded,
      )..httpClientAdapter = adapter;
      addTearDown(() => protected.close(force: true));
      adapter.enqueue(200, {});
      await protected.get('/protected');
      expect(adapter.requests.last.headers['Authorization'], isNull);
      await guarded.saveSessionIfCurrent(
        email: 'new@example.invalid',
        token: 'authorized-token',
        isCurrent: () => true,
      );
      expect(await guarded.getToken(), 'authorized-token');
      expect(guarded.credentialCleanupPending, isFalse);
    },
  );
}

class _BlockingTokenWrite implements SecretStore {
  final values = <String, String>{};
  final started = Completer<void>(), release = Completer<void>();
  bool block = true;
  bool failDelete = false;
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async {
    if (block && key.endsWith('jwt_token')) {
      block = false;
      started.complete();
      await release.future;
    }
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    if (failDelete && key.endsWith('jwt_token')) {
      throw StateError('locked keychain');
    }
    values.remove(key);
  }
}

class _EmptyPreferences implements LegacyPreferences {
  @override
  Future<String?> read(String key) async => null;
  @override
  Future<void> write(String key, String value) async {}
  @override
  Future<void> delete(String key) async {}
}
