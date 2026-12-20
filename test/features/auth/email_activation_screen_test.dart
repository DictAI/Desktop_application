import 'package:dict_ai/core/config/app_config.dart';
import 'package:dict_ai/core/router/app_router.dart';
import 'package:dict_ai/core/storage/secure_storage.dart';
import 'package:dict_ai/core/theme/app_theme.dart';
import 'package:dict_ai/features/auth/data/auth_api.dart';
import 'package:dict_ai/features/auth/presentation/auth_notifier.dart';
import 'package:dict_ai/shared/providers/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:dict_ai/features/record/presentation/record_notifier.dart';
import '../../support/fakes.dart';
import '../../support/registration_fixtures.dart';

Finder field(String name) => find.byKey(ValueKey('auth-field-$name'));
Finder get codeField => find.byKey(const ValueKey('verification-code'));

class _NoNativeRecord extends RecordNotifier {
  _NoNativeRecord()
    : super(
        captureFactory: (_) => throw StateError('No capture in auth tests'),
        session: () async => throw StateError('No uploads in auth tests'),
      );
  @override
  Future<void> refreshDevices() async {}
}

void main() {
  late DateTime clock;
  late ProviderContainer container;
  late ScriptedAdapter adapter;
  late GoRouter router;
  setUp(() {
    resetStorageFakes();
    clock = DateTime.utc(2026, 12, 5);
  });

  Future<void> mount(
    WidgetTester tester, {
    double width = 375,
    double scale = 1,
    double keyboard = 0,
    String route = '/login',
  }) async {
    reduceDecorativeMotion(tester);
    await tester.binding.setSurfaceSize(Size(width, 812));
    container = ProviderContainer(
      overrides: [
        recordNotifierProvider.overrideWith((ref) => _NoNativeRecord()),
        appConfigProvider.overrideWithValue(
          AppConfig.parse(apiBaseUrl: 'https://fixture.invalid'),
        ),
        authApiProvider.overrideWith(
          (ref) => AuthApi(ref.read(dioProvider), now: () => clock),
        ),
        authNotifierProvider.overrideWith(
          (ref) => AuthNotifier(
            ref.read(authApiProvider),
            ref.read(secureStorageProvider),
            now: () => clock,
          ),
        ),
      ],
    );
    adapter = ScriptedAdapter();
    final dio = container.read(dioProvider)..httpClientAdapter = adapter;
    router = container.read(routerProvider)..go(route);
    final thisRouter = router;
    final thisContainer = container;
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      thisRouter.dispose();
      thisContainer.dispose();
      dio.close(force: true);
      await tester.binding.setSurfaceSize(null);
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: AppTheme.dark,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              viewInsets: EdgeInsets.only(bottom: keyboard),
            ),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.pumpAndSettle();
    await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> signup(WidgetTester tester, {int lifetime = 1800}) async {
    await tap(tester, find.text('Sign Up'));
    await tester.enterText(field('Email'), 'new@example.invalid');
    await tester.enterText(field('Password'), 'password123');
    await tester.enterText(field('Confirm Password'), 'password123');
    adapter.enqueue(
      202,
      registrationFixture(
        clock: clock,
        codeTtl: 71,
        wait: 9,
        lifetime: lifetime,
      ),
    );
    await tap(tester, find.text('Create Account'));
    expect(router.routeInformationProvider.value.uri.path, '/verify-email');
  }

  Future<void> confirmCancel(WidgetTester tester) async {
    await tap(tester, find.text('Cancel registration').first);
    expect(find.text('Cancel registration?'), findsOneWidget);
    adapter.enqueue(200, {'status': 'cancelled'});
    await tap(tester, find.text('Cancel registration').last);
    expect(router.routeInformationProvider.value.uri.path, '/login');
  }

  testWidgets(
    'register 202 opens verification automatically with first cooldown and no session',
    (tester) async {
      await mount(tester);
      await signup(tester);
      expect(find.text('Verify your email'), findsOneWidget);
      expect(find.byIcon(Icons.mark_email_unread_rounded), findsOneWidget);
      expect(find.text('new@example.invalid'), findsOneWidget);
      expect(find.text('Resend code in 00:09'), findsOneWidget);
      expect(adapter.requests, hasLength(1));
      expect(await const SecureStorage().getToken(), isNull);
      expect(await const SecureStorage().getEmail(), isNull);
      expect(
        tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
        isNull,
      );
    },
  );
  testWidgets(
    'numeric paste preserves leading zeros; only full code enables verify; success goes straight to Record',
    (tester) async {
      await mount(tester);
      await signup(tester);
      final input = tester.widget<TextField>(codeField);
      expect(input.keyboardType, TextInputType.number);
      expect(input.autofillHints, contains(AutofillHints.oneTimeCode));
      await tester.enterText(codeField, '001');
      await tester.pump();
      expect(
        tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
        isNull,
      );
      await tester.enterText(codeField, '00a1234');
      await tester.pump();
      expect(tester.widget<TextField>(codeField).controller!.text, '001234');
      expect(
        tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
        isNotNull,
      );
      adapter.enqueue(200, verifiedFixture(clock));
      adapter.enqueue(200, {
        'data': [],
        'pagination': {'page': 1, 'limit': 20, 'total': 0, 'total_pages': 0},
      });
      await tap(tester, find.text('Verify email'));
      expect(router.routeInformationProvider.value.uri.path, '/record');
      expect(await const SecureStorage().getToken(), registrationJwt(clock));
      expect(container.read(authNotifierProvider).pending, isNull);
      expect(
        adapter.requests
            .where((r) => r.path.startsWith('/auth/'))
            .map((r) => r.path),
        ['/auth/register', '/auth/verify-email'],
      );
      expect((adapter.requests[1].data as Map)['code'], '001234');
    },
  );
  testWidgets('wrong and expired code keep form and offer retry/resend', (
    tester,
  ) async {
    await mount(tester);
    await signup(tester);
    await tester.enterText(codeField, '000001');
    for (final code in ['invalid_code', 'code_expired']) {
      adapter.enqueue(400, {'code': code});
      await tap(tester, find.text('Verify email'));
      expect(router.routeInformationProvider.value.uri.path, '/verify-email');
      expect(tester.widget<TextField>(codeField).controller!.text, '000001');
    }
    expect(
      find.text('This code has expired. Request a new code.'),
      findsOneWidget,
    );
  });
  testWidgets(
    'resend uses capability/current challenge, clears old code, updates mm:ss, keeps total deadline',
    (tester) async {
      await mount(tester);
      await signup(tester);
      final end = container
          .read(authNotifierProvider)
          .pending!
          .registrationEndsAt;
      await tester.enterText(codeField, '000001');
      clock = clock.add(const Duration(seconds: 9));
      await tester.pump(const Duration(seconds: 1));
      adapter.enqueue(
        202,
        registrationFixture(
          clock: clock,
          challengeId: 'rotated',
          lifetime: 1791,
          wait: 59,
        ),
      );
      await tap(tester, find.text('Resend code'));
      expect(adapter.requests.last.data, {
        'registration_token': 'fixture-capability-attempt-a',
        'challenge_id': 'challenge-a',
      });
      expect(tester.widget<TextField>(codeField).controller!.text, isEmpty);
      expect(find.text('Resend code in 00:59'), findsOneWidget);
      expect(
        container.read(authNotifierProvider).pending!.registrationEndsAt,
        end,
      );
      expect(
        find.textContaining('A new code has been requested'),
        findsOneWidget,
      );
    },
  );
  testWidgets(
    'network resend failure retains code/current reference and permits safe retry',
    (tester) async {
      await mount(tester);
      await signup(tester);
      clock = clock.add(const Duration(seconds: 9));
      await tester.pump(const Duration(seconds: 1));
      await tester.enterText(codeField, '000001');
      adapter.enqueue(503, '');
      await tap(tester, find.text('Resend code'));
      expect(tester.widget<TextField>(codeField).controller!.text, '000001');
      expect(
        container.read(authNotifierProvider).pending!.challengeId,
        'challenge-a',
      );
      expect(find.text('Resend code'), findsOneWidget);
    },
  );
  testWidgets(
    'cancel requires confirmation; keep registering sends no request; confirm returns empty Sign Up',
    (tester) async {
      await mount(tester);
      await signup(tester);
      await tap(tester, find.text('Cancel registration'));
      await tap(tester, find.text('Keep registering'));
      expect(adapter.requests, hasLength(1));
      expect(find.text('Verify your email'), findsOneWidget);
      await confirmCancel(tester);
      expect(find.text('Create Account'), findsOneWidget);
      expect(
        tester.widget<TextField>(field('Password')).controller!.text,
        isEmpty,
      );
      expect(container.read(authNotifierProvider).pending, isNull);
      expect(adapter.requests.last.path, '/auth/cancel-registration');
    },
  );
  testWidgets(
    'system back offers cancellation and keeps attempt when declined',
    (tester) async {
      await mount(tester);
      await signup(tester);
      final back = tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Cancel registration?'), findsOneWidget);
      await tap(tester, find.text('Keep registering'));
      await back;
      expect(container.read(authNotifierProvider).pending, isNotNull);
      expect(adapter.requests, hasLength(1));
      final cancelBack = tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      adapter.enqueue(200, {'status': 'cancelled'});
      await tap(tester, find.text('Cancel registration').last);
      await cancelBack;
      expect(router.routeInformationProvider.value.uri.path, '/login');
      expect(container.read(authNotifierProvider).pending, isNull);
    },
  );
  testWidgets(
    'background/resume keeps attempt and recomputes cooldown without sending/cancelling',
    (tester) async {
      await mount(tester);
      await signup(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      clock = clock.add(const Duration(minutes: 3));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Verify your email'), findsOneWidget);
      expect(find.text('Resend code'), findsOneWidget);
      expect(adapter.requests, hasLength(1));
      expect(await const SecureStorage().getToken(), isNull);
    },
  );
  testWidgets(
    'total expiry returns new Sign Up with no capability or session',
    (tester) async {
      await mount(tester);
      await signup(tester, lifetime: 2);
      clock = clock.add(const Duration(seconds: 3));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/login');
      expect(find.text('Create Account'), findsOneWidget);
      expect(
        find.text('Your registration has expired. Sign up again.'),
        findsOneWidget,
      );
      expect(container.read(authNotifierProvider).pending, isNull);
      expect(adapter.requests, hasLength(1));
    },
  );
  testWidgets(
    'cold launch never restores pending registration or sends email-only recovery',
    (tester) async {
      await mount(tester);
      await signup(tester);
      await tester.enterText(codeField, '123456');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await mount(tester);
      expect(router.routeInformationProvider.value.uri.path, '/login');
      expect(find.text('Verify your email'), findsNothing);
      expect(find.text('Sign In'), findsNWidgets(2));
      expect(adapter.requests, isEmpty);
      expect(container.read(authNotifierProvider).pending, isNull);
      expect(find.text('Request verification code'), findsNothing);
    },
  );
  testWidgets(
    'new registration with same email after cancel starts a fresh key',
    (tester) async {
      await mount(tester);
      await signup(tester);
      final old = adapter.requests.first.headers['Idempotency-Key'];
      await confirmCancel(tester);
      await signup(tester);
      expect(adapter.requests.last.headers['Idempotency-Key'], isNot(old));
      expect(find.text('Verify your email'), findsOneWidget);
    },
  );
  testWidgets(
    'unverified login offers new Sign Up without separate first-code request',
    (tester) async {
      await mount(tester);
      await tester.enterText(field('Email'), 'pending@example.invalid');
      await tester.enterText(field('Password'), 'password');
      adapter.enqueue(403, {'code': 'email_unverified'});
      await tap(tester, find.byType(ElevatedButton));
      expect(find.text('Sign up again'), findsOneWidget);
      expect(find.text('Request verification code'), findsNothing);
      await tap(tester, find.text('Sign up again'));
      expect(find.text('Create Account'), findsOneWidget);
      expect(adapter.requests, hasLength(1));
    },
  );
  testWidgets(
    'protected navigation while pending requires confirmed cancellation and never opens data',
    (tester) async {
      await mount(tester);
      await signup(tester);
      router.go('/workspaces');
      await tester.pumpAndSettle();
      expect(find.text('Cancel registration?'), findsOneWidget);
      await tap(tester, find.text('Keep registering'));
      expect(router.routeInformationProvider.value.uri.path, '/verify-email');
      expect(adapter.requests, hasLength(1));
    },
  );
  testWidgets(
    'cancel during verification rejects late success and remains signed out',
    (tester) async {
      await mount(tester);
      await signup(tester);
      await tester.enterText(codeField, '123456');
      final response = adapter.defer();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Verify email'));
      await tester.tap(find.text('Verify email'));
      await tester.pump();
      expect(
        tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
        isNull,
      );
      await confirmCancel(tester);
      response.complete(ScriptedAdapter.reply(200, verifiedFixture(clock)));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/login');
      expect(await const SecureStorage().getToken(), isNull);
      expect(container.read(authNotifierProvider).pending, isNull);
    },
  );
  testWidgets('direct verify link after cold start returns Sign In', (
    tester,
  ) async {
    await mount(tester, route: '/verify-email');
    expect(router.routeInformationProvider.value.uri.path, '/login');
    expect(adapter.requests, isEmpty);
  });
  testWidgets(
    '320px large text and keyboard keep full code and cancellation controls reachable',
    (tester) async {
      await mount(tester, width: 320, scale: 2, keyboard: 280);
      await signup(tester);
      await tester.ensureVisible(codeField);
      await tester.enterText(codeField, '001234');
      await tester.ensureVisible(find.text('Cancel registration'));
      expect(tester.takeException(), isNull);
      await confirmCancel(tester);
      expect(find.text('Create Account'), findsOneWidget);
    },
  );
}
