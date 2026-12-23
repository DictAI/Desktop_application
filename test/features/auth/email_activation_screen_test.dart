import 'package:dict_ai/core/config/app_config.dart';
import 'package:dict_ai/core/router/app_router.dart';
import 'package:dict_ai/core/storage/secure_storage.dart';
import 'package:dict_ai/core/theme/app_theme.dart';
import 'package:dict_ai/features/auth/data/auth_api.dart';
import 'package:dict_ai/features/auth/presentation/auth_notifier.dart';
import 'package:dict_ai/features/auth/presentation/auth_ui.dart';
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
    if (field('Name').evaluate().isEmpty) {
      await tap(tester, find.text('Continue with Email'));
    }
    await tester.enterText(field('Name'), 'Яна');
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
    await tap(tester, find.text('Create account'));
    expect(router.routeInformationProvider.value.uri.path, '/login');
    expect(find.text('Verify your email'), findsOneWidget);
  }

  final submit = find.byKey(const ValueKey('verify-submit'));
  Future<void> closeModal(WidgetTester tester) async =>
      tap(tester, find.byTooltip('Close verification'));

  testWidgets('registration opens overlay, no session, first cooldown', (
    tester,
  ) async {
    await mount(tester);
    await signup(tester);
    expect(find.text('new@example.invalid'), findsAtLeastNWidgets(1));
    expect(find.text('Resend code in 00:09'), findsOneWidget);
    expect(adapter.requests, hasLength(1));
    expect(await const SecureStorage().getToken(), isNull);
    expect(await const SecureStorage().getEmail(), isNull);
    expect(tester.widget<IconButton>(submit).onPressed, isNull);
    expect(find.text('Create an account'), findsOneWidget);
    final modal = tester.widget<Material>(
      find
          .ancestor(
            of: find.text('Verify your email'),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(modal.color, Colors.black);
    final cells = find.descendant(
      of: find.byType(CodeCapsules),
      matching: find.byType(AnimatedContainer),
    );
    expect(cells, findsNWidgets(6));
    expect(
      tester
          .widgetList<AnimatedContainer>(cells)
          .every(
            (c) => (c.decoration as BoxDecoration).color == Colors.transparent,
          ),
      isTrue,
    );
    await tester.enterText(codeField, '123456');
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<AnimatedContainer>(cells)
          .every(
            (c) => (c.decoration as BoxDecoration).color == AuthPalette.mint,
          ),
      isTrue,
    );
    final button = tester.widget<AnimatedContainer>(
      find.ancestor(of: submit, matching: find.byType(AnimatedContainer)).first,
    );
    expect((button.decoration as BoxDecoration).color, Colors.white);
  });

  testWidgets(
    'numeric paste preserves leading zeros, no auto verification; success opens Record',
    (tester) async {
      await mount(tester);
      await signup(tester);
      final input = tester.widget<TextField>(codeField);
      expect(input.keyboardType, TextInputType.number);
      expect(input.autofillHints, contains(AutofillHints.oneTimeCode));
      await tester.enterText(codeField, '001');
      await tester.pump();
      expect(tester.widget<IconButton>(submit).onPressed, isNull);
      await tester.enterText(codeField, '00a1234');
      await tester.pump();
      expect(input.controller!.text, '001234');
      expect(tester.widget<IconButton>(submit).onPressed, isNotNull);
      expect(adapter.requests, hasLength(1));
      adapter.enqueue(200, verifiedFixture(clock));
      adapter.enqueue(200, {
        'data': [],
        'pagination': {'page': 1, 'limit': 20, 'total': 0, 'total_pages': 0},
      });
      await tap(tester, submit);
      expect(router.routeInformationProvider.value.uri.path, '/record');
      expect(await const SecureStorage().getToken(), registrationJwt(clock));
      expect(container.read(authNotifierProvider).pending, isNull);
      expect(adapter.requests[1].path, '/auth/verify-email');
      expect((adapter.requests[1].data as Map)['code'], '001234');
    },
  );

  testWidgets(
    'incorrect clears cells, focus restored; expired code is handled separately',
    (tester) async {
      await mount(tester);
      await signup(tester);
      await tester.enterText(codeField, '000001');
      adapter.enqueue(400, {'code': 'invalid_code'});
      await tap(tester, submit);
      expect(tester.widget<TextField>(codeField).controller!.text, isEmpty);
      expect(find.text('Incorrect verification code'), findsOneWidget);
      expect(tester.widget<TextField>(codeField).focusNode!.hasFocus, isTrue);
      expect(tester.widget<IconButton>(submit).onPressed, isNull);
      await tester.enterText(codeField, '000002');
      adapter.enqueue(400, {'code': 'code_expired'});
      await tap(tester, submit);
      expect(tester.widget<TextField>(codeField).controller!.text, '000002');
      expect(
        find.text('This code has expired. Request a new code.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'resend rotates challenge, preserves overall deadline and clears code',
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
    },
  );

  testWidgets('network resend failure retains current code and challenge', (
    tester,
  ) async {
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
  });

  testWidgets('close and reopen preserves capability and resend deadline', (
    tester,
  ) async {
    await mount(tester);
    await signup(tester);
    final pending = container.read(authNotifierProvider).pending;
    await closeModal(tester);
    expect(find.text('Verify your email'), findsNothing);
    expect(field('Email'), findsOneWidget);
    expect(container.read(authNotifierProvider).pending, same(pending));
    await tap(tester, find.text('Verify email'));
    expect(find.text('Resend code in 00:09'), findsOneWidget);
    expect(adapter.requests, hasLength(1));
    await closeModal(tester);
    await tap(tester, find.byTooltip('Back'));
    await tap(tester, find.text('Continue with Email'));
    expect(find.text('Verify your email'), findsOneWidget);
    expect(container.read(authNotifierProvider).pending, same(pending));
    expect(adapter.requests, hasLength(1));
  });

  testWidgets(
    'new registration immediately clears form and revokes old capability',
    (tester) async {
      await mount(tester);
      await signup(tester);
      final oldKey = adapter.requests.first.headers['Idempotency-Key'];
      await tester.enterText(codeField, '123');
      await closeModal(tester);
      adapter.enqueue(200, {'status': 'cancelled'});
      await tap(tester, find.text('Start a new registration'));
      expect(find.byType(AlertDialog), findsNothing);
      expect(container.read(authNotifierProvider).pending, isNull);
      expect(adapter.requests.last.path, '/auth/cancel-registration');
      for (final name in ['Name', 'Email', 'Password', 'Confirm Password']) {
        expect(
          tester.widget<TextFormField>(field(name)).controller!.text,
          isEmpty,
        );
      }
      await signup(tester);
      expect(adapter.requests.last.headers['Idempotency-Key'], isNot(oldKey));
      expect(tester.widget<TextField>(codeField).controller!.text, isEmpty);
    },
  );

  for (final password in ['password123', 'different-password']) {
    testWidgets(
      'existing-account conflict for $password stays on registration and clears on edit',
      (tester) async {
        await mount(tester);
        await tap(tester, find.text('Continue with Email'));
        await tester.enterText(field('Name'), 'Name');
        await tester.enterText(field('Email'), 'existing@example.invalid');
        await tester.enterText(field('Password'), password);
        await tester.enterText(field('Confirm Password'), password);
        adapter.enqueue(409, {'code': 'email_already_exists'});
        await tap(tester, find.text('Create account'));
        expect(find.text('Verify your email'), findsNothing);
        expect(adapter.requests, hasLength(1));
        expect(adapter.requests.single.path, '/auth/register');
        expect((adapter.requests.single.data as Map)['password'], password);
        expect(find.text('Create an account'), findsOneWidget);
        expect(container.read(authNotifierProvider).pending, isNull);
        expect(
          find.text('An account with this email already exists.'),
          findsOneWidget,
        );
        expect(
          tester.widget<TextFormField>(field('Email')).forceErrorText,
          isNotNull,
        );
        await tester.enterText(field('Email'), 'other@example.invalid');
        await tester.pumpAndSettle();
        expect(
          find.text('An account with this email already exists.'),
          findsNothing,
        );
        expect(
          tester.widget<TextFormField>(field('Email')).forceErrorText,
          isNull,
        );
        await tap(tester, find.text('Log in'));
        expect(find.text('Welcome back'), findsOneWidget);
      },
    );
  }

  testWidgets('background/resume recomputes cooldown without requests', (
    tester,
  ) async {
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
    expect(find.text('Resend code'), findsOneWidget);
    expect(adapter.requests, hasLength(1));
  });

  testWidgets('total expiry returns to form with no capability/session', (
    tester,
  ) async {
    await mount(tester);
    await signup(tester, lifetime: 2);
    clock = clock.add(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Verify your email'), findsNothing);
    expect(find.text('Create account'), findsOneWidget);
    expect(
      find.text('Your registration has expired. Sign up again.'),
      findsOneWidget,
    );
    expect(container.read(authNotifierProvider).pending, isNull);
    expect(adapter.requests, hasLength(1));
  });

  testWidgets('correct password for unverified account opens new challenge', (
    tester,
  ) async {
    await mount(tester);
    await tap(tester, find.text('Continue with Email'));
    await tap(tester, find.text('Log in'));
    await tester.enterText(field('Email'), 'pending@example.invalid');
    await tester.enterText(field('Password'), 'password');
    adapter.enqueue(403, {'code': 'email_unverified'});
    adapter.enqueue(202, registrationFixture(clock: clock, wait: 9));
    await tap(tester, find.text('Log in'));
    expect(find.text('Verify your email'), findsOneWidget);
    expect(adapter.requests.map((r) => r.path), [
      '/auth/login',
      '/auth/register',
    ]);
  });

  testWidgets('protected navigation while pending cannot open data', (
    tester,
  ) async {
    await mount(tester);
    await signup(tester);
    router.go('/workspaces');
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/login');
    expect(container.read(authNotifierProvider).pending, isNotNull);
    expect(adapter.requests, hasLength(1));
  });

  testWidgets('direct verify link after cold start returns welcome', (
    tester,
  ) async {
    await mount(tester, route: '/verify-email');
    expect(router.routeInformationProvider.value.uri.path, '/login');
    expect(find.text('Welcome'), findsOneWidget);
    expect(adapter.requests, isEmpty);
  });

  testWidgets('320px large text and keyboard keep code and close reachable', (
    tester,
  ) async {
    await mount(tester, width: 320, scale: 2, keyboard: 280);
    await signup(tester);
    await tester.ensureVisible(codeField);
    await tester.enterText(codeField, '001234');
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.widget<IconButton>(submit).onPressed, isNotNull);
  });
}
