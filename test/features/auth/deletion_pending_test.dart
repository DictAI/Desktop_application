import 'dart:async';
import 'dart:convert';

import 'package:dict_ai/core/error/app_exception.dart';
import 'package:dict_ai/core/network/api_client.dart';
import 'package:dict_ai/core/network/auth_interceptor.dart';
import 'package:dict_ai/core/network/deletion_wait.dart';
import 'package:dict_ai/core/storage/secure_storage.dart';
import 'package:dict_ai/core/theme/app_theme.dart';
import 'package:dict_ai/features/auth/data/auth_api.dart';
import 'package:dict_ai/features/auth/presentation/auth_notifier.dart';
import 'package:dict_ai/features/auth/presentation/profile_notifier.dart';
import 'package:dict_ai/features/auth/presentation/profile_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';
import '../../support/deletion_fixtures.dart'
    show flush, MemorySecrets, EmptyPreferences;

void pending(ScriptedAdapter adapter, {String retry = '1'}) {
  adapter.defer().complete(
    ResponseBody.fromString(
      jsonEncode({'code': 'account_deletion_pending'}),
      503,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
        'retry-after': [retry],
      },
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ScriptedAdapter adapter;
  late SecureStorage storage;
  late Dio dio;
  late AuthApi api;
  late AuthNotifier auth;
  setUp(() async {
    resetStorageFakes();
    storage = SecureStorage(
      secrets: MemorySecrets(),
      preferences: EmptyPreferences(),
    );
    await storage.saveToken('original-session');
    adapter = ScriptedAdapter();
    dio = Dio(
      BaseOptions(
        baseUrl: 'https://fixture.invalid',
        headers: {'Authorization': 'Bearer original-session'},
      ),
    )..httpClientAdapter = adapter;
    api = AuthApi(dio);
    auth = AuthNotifier(api, storage);
  });
  tearDown(() {
    auth.dispose();
    dio.close(force: true);
  });

  Future<ProfileNotifier> controller(
    WidgetTester tester, {
    Future<void> Function(String, bool Function())? clear,
  }) async {
    dio.close(force: true);
    adapter = ScriptedAdapter();
    dio = createDio(
      baseUrl: 'https://fixture.invalid',
      storage: storage,
      isDeletingCredential: (c) => auth.isDeletingCredential(c),
    )..httpClientAdapter = adapter;
    api = AuthApi(dio);
    auth.dispose();
    auth = AuthNotifier(api, storage);
    final notifier = ProfileNotifier(
      api,
      storage,
      auth,
      clearLocalData: clear ?? (_, __) async {},
      deletionWait: () => DeletionWait(now: tester.binding.clock.now),
    );
    adapter.enqueue(200, {
      'user_id': '11111111-1111-4111-8111-111111111111',
      'email': 'owner@example.invalid',
    });
    final loaded = notifier.load();
    await flush(tester);
    await loaded;
    addTearDown(() {
      if (notifier.mounted) notifier.dispose();
    });
    return notifier;
  }

  testWidgets(
    'pending → pending → deleted: keeps credential/data until exact success',
    (tester) async {
      var cleanup = 0;
      bool? cleanupWasCurrent;
      final notifier = await controller(
        tester,
        clear: (_, current) async {
          cleanup++;
          cleanupWasCurrent = current();
        },
      );
      pending(adapter, retry: '3');
      pending(adapter, retry: '2');
      adapter.enqueue(200, {'status': 'deleted'});
      final result = notifier.deleteAccount();
      await flush(tester);
      await notifier.deleteAccount();
      expect(notifier.state.busy, isTrue);
      expect(notifier.state.error, isNull);
      expect(cleanup, 0);
      expect(await storage.getToken(), 'original-session');
      await tester.pump(const Duration(seconds: 2));
      expect(adapter.requests.where((r) => r.method == 'DELETE'), hasLength(1));
      await tester.pump(const Duration(seconds: 1));
      await flush(tester);
      expect(cleanup, 0);
      expect(adapter.requests.where((r) => r.method == 'DELETE'), hasLength(2));
      await tester.pump(const Duration(seconds: 2));
      await flush(tester);
      await result;
      expect(cleanup, 1);
      expect(cleanupWasCurrent, isTrue);
      expect(await storage.getToken(), isNull);
      expect(auth.state.status, AuthStatus.idle);
      expect(
        adapter.requests
            .where((r) => r.method == 'DELETE')
            .every(
              (r) =>
                  r.path == '/auth/me' &&
                  r.headers['Authorization'] == 'Bearer original-session',
            ),
        isTrue,
      );
    },
  );

  testWidgets(
    'bounded wait permits manual retry, with no premature local cleanup',
    (tester) async {
      var cleanup = 0;
      final notifier = await controller(
        tester,
        clear: (_, __) async => cleanup++,
      );
      pending(adapter, retry: '120');
      final first = notifier.deleteAccount();
      await flush(tester);
      await tester.pump(const Duration(minutes: 2));
      await flush(tester);
      await first;
      expect(notifier.state.busy, isFalse);
      expect(notifier.state.deletionPending, isTrue);
      expect(notifier.state.error, contains('Automatic waiting stopped'));
      expect(cleanup, 0);
      adapter.enqueue(200, {'status': 'deleted'});
      final second = notifier.deleteAccount();
      await flush(tester);
      await second;
      expect(cleanup, 1);
      expect(await storage.getToken(), isNull);
    },
  );

  testWidgets(
    'Profile shows Deleting and a disabled check button for exact pending',
    (tester) async {
      final notifier = await controller(tester);
      final container = ProviderContainer(
        overrides: [profileNotifierProvider.overrideWith((_) => notifier)],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const Scaffold(body: ProfileScreen()),
          ),
        ),
      );
      pending(adapter, retry: '2');
      adapter.enqueue(200, {'status': 'deleted'});
      final result = notifier.deleteAccount();
      await flush(tester);
      final button = find.widgetWithText(TextButton, 'Deleting…');
      expect(button, findsOneWidget);
      expect(tester.widget<TextButton>(button).onPressed, isNull);
      expect(find.textContaining('service is temporarily'), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      await flush(tester);
      await result;
      expect(await storage.getToken(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final (status, body) in <(int, Object?)>[
    (503, {'error': 'account_deletion_pending'}),
    (503, {'code': 'service_unavailable'}),
    (401, null),
    (404, null),
    (201, {'status': 'deleted'}),
    (200, {'status': 'pending'}),
  ]) {
    testWidgets(
      '$status $body is not pending/success and never clears owner data',
      (tester) async {
        var cleanup = 0;
        final notifier = await controller(
          tester,
          clear: (_, __) async => cleanup++,
        );
        adapter.enqueue(status, body);
        final result = notifier.deleteAccount();
        await flush(tester);
        await result;
        expect(cleanup, 0);
        expect(notifier.state.error, contains('not confirmed'));
        await tester.pump(const Duration(minutes: 3));
        expect(
          adapter.requests.where((r) => r.method == 'DELETE'),
          hasLength(1),
        );
        if (status != 401) expect(await storage.getToken(), 'original-session');
      },
    );
  }

  testWidgets(
    'lost response stops automatic checks, keeps credential and allows retry',
    (tester) async {
      var cleanup = 0;
      final notifier = await controller(
        tester,
        clear: (_, __) async => cleanup++,
      );
      final response = adapter.defer();
      final result = notifier.deleteAccount();
      await flush(tester);
      response.completeError(
        DioException(
          requestOptions: adapter.requests.last,
          type: DioExceptionType.receiveTimeout,
        ),
      );
      await flush(tester);
      await result;
      expect(cleanup, 0);
      expect(await storage.getToken(), 'original-session');
      expect(notifier.state.error, contains('not confirmed'));
      adapter.enqueue(200, {'status': 'deleted'});
      final retry = notifier.deleteAccount();
      await flush(tester);
      await retry;
      expect(cleanup, 1);
    },
  );

  for (final dispose in [true, false]) {
    testWidgets(
      'dispose/session close stops timer and late DELETE completion: $dispose',
      (tester) async {
        var cleanup = 0;
        final notifier = await controller(
          tester,
          clear: (_, __) async => cleanup++,
        );
        pending(adapter);
        final result = notifier.deleteAccount();
        await flush(tester);
        if (dispose) {
          notifier.dispose();
        } else {
          notifier.closeSession();
        }
        await flush(tester);
        await result;
        await tester.pump(const Duration(minutes: 3));
        expect(cleanup, 0);
        expect(
          adapter.requests.where((r) => r.method == 'DELETE'),
          hasLength(1),
        );
        expect(await storage.getToken(), 'original-session');
      },
    );
  }

  testWidgets(
    'new credential during cleanup is preserved and invalidates cleanup predicate',
    (tester) async {
      final started = Completer<void>(), release = Completer<void>();
      bool Function()? current;
      final notifier = await controller(
        tester,
        clear: (_, guard) async {
          current = guard;
          started.complete();
          await release.future;
        },
      );
      adapter.enqueue(200, {'status': 'deleted'});
      final result = notifier.deleteAccount();
      await flush(tester);
      await started.future;
      await storage.saveToken('new-session');
      expect(current!(), isFalse);
      release.complete();
      await flush(tester);
      await result;
      expect(await storage.getToken(), 'new-session');
    },
  );

  test('bound request cannot acquire the replacement session Bearer', () async {
    final boundDio = createDio(
      baseUrl: 'https://fixture.invalid',
      storage: storage,
    )..httpClientAdapter = adapter;
    addTearDown(() => boundDio.close(force: true));
    final boundApi = AuthApi(boundDio);
    final original = await storage.readCredential();
    await storage.saveToken('new-session');
    await expectLater(
      boundApi.deleteAccount(credential: original),
      throwsA(isA<UnauthorizedException>()),
    );
    expect(adapter.requests, isEmpty);
    expect(await storage.getToken(), 'new-session');
    expect(AuthInterceptor.expectedCredentialKey, isNotEmpty);
  });

  test(
    'JWT CAS queued behind delayed replacement write never deletes replacement',
    () async {
      final secrets = _DelayedSecrets();
      final queuedStorage = SecureStorage(
        secrets: secrets,
        namespace: 'delete-cas',
        preferences: EmptyPreferences(),
      );
      await queuedStorage.saveToken('old');
      final queuedAuth = AuthNotifier(api, queuedStorage);
      addTearDown(queuedAuth.dispose);
      final original = (await queuedAuth.beginAccountDeletion())!;
      secrets.block = true;
      final writing = queuedStorage.saveToken('replacement');
      await secrets.started.future;
      final finish = queuedAuth.finishAccountDeletion(original);
      secrets.release.complete();
      await writing;
      expect(await finish, isFalse);
      expect(await queuedStorage.getToken(), 'replacement');
    },
  );

  test(
    'keychain delete failure closes local auth and permits a fresh sign in',
    () async {
      final secrets = _DelayedSecrets();
      final failingStorage = SecureStorage(
        secrets: secrets,
        preferences: EmptyPreferences(),
        namespace: 'delete-failure',
      );
      await failingStorage.saveToken('old');
      final failingAuth = AuthNotifier(api, failingStorage);
      addTearDown(failingAuth.dispose);
      final credential = (await failingAuth.beginAccountDeletion())!;
      secrets.failDelete = true;
      await expectLater(
        failingAuth.finishAccountDeletion(credential),
        throwsA(isA<AppException>()),
      );
      expect(await failingStorage.readCredential(), isNull);
      expect(failingAuth.state.deletingAccount, isFalse);
      expect(failingAuth.state.status, AuthStatus.error);
      secrets.failDelete = false;
      String encode(Object value) =>
          base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
      final token =
          '${encode({'alg': 'HS256'})}.${encode({'iss': 'dictai-auth-v2', 'aud': 'dictai-user', 'user_id': 'owner', 'exp': DateTime.now().add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000})}.fixture';
      adapter.enqueue(200, {'token': token});
      var signedIn = false;
      await failingAuth.login(
        email: 'new@example.invalid',
        password: 'fixture-password',
        onSuccess: () => signedIn = true,
      );
      expect(signedIn, isTrue);
      expect(await failingStorage.getToken(), token);
    },
  );
}

class _DelayedSecrets implements SecretStore {
  final values = <String, String>{};
  final started = Completer<void>(), release = Completer<void>();
  bool block = false;
  bool failDelete = false;
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> delete(String key) async {
    if (failDelete) throw StateError('fixture keychain locked');
    values.remove(key);
  }

  @override
  Future<void> write(String key, String value) async {
    if (block && key.endsWith('jwt_token')) {
      block = false;
      started.complete();
      await release.future;
    }
    values[key] = value;
  }
}
