import 'dart:convert';

import 'package:dict_ai/core/config/app_config.dart';
import 'package:dict_ai/core/storage/secure_storage.dart';
import 'package:dict_ai/core/theme/app_theme.dart';
import 'package:dict_ai/features/auth/presentation/login_screen.dart';
import 'package:dict_ai/features/auth/presentation/email_activation_screen.dart';
import 'package:dict_ai/shared/providers/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/fakes.dart';
import '../../support/registration_fixtures.dart';

Finder _field(String label) => find.byKey(ValueKey('auth-field-$label'));

String _token() {
  String encode(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return '${encode({'alg': 'HS256'})}.${encode({'iss': 'dictai-auth-v2', 'aud': 'dictai-user', 'user_id': 'login-fixture', 'exp': DateTime.now().add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000})}.fixture';
}

void main() {
  setUp(resetStorageFakes);

  Future<({GoRouter router, ScriptedAdapter adapter})> mount(
    WidgetTester tester, {
    Size size = const Size(375, 812),
    double textScale = 1,
    double keyboard = 0,
    TargetPlatform platform = TargetPlatform.iOS,
  }) async {
    reduceDecorativeMotion(tester);
    await tester.binding.setSurfaceSize(size);
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWithValue(
          AppConfig.parse(apiBaseUrl: 'https://fixture.invalid'),
        ),
      ],
    );
    final adapter = ScriptedAdapter();
    final dio = container.read(dioProvider)..httpClientAdapter = adapter;
    final router = GoRouter(
      initialLocation: '/login',
      routes: [
        GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
        GoRoute(
          path: '/verify-email',
          builder: (_, __) => const EmailActivationScreen(),
        ),
        GoRoute(
          path: '/record',
          builder: (_, __) => const Scaffold(body: Text('Authenticated route')),
        ),
      ],
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
      container.dispose();
      dio.close(force: true);
      await tester.binding.setSurfaceSize(null);
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: AppTheme.dark.copyWith(platform: platform),
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              padding: EdgeInsets.only(top: 47, bottom: keyboard > 0 ? 0 : 34),
              viewPadding: const EdgeInsets.only(top: 47, bottom: 34),
              viewInsets: EdgeInsets.only(bottom: keyboard),
              textScaler: TextScaler.linear(textScale),
            ),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (router: router, adapter: adapter);
  }

  Future<void> tapVisible(WidgetTester tester, Finder target) async {
    await tester.pumpAndSettle();
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Finder button(String label) => find.widgetWithText(ElevatedButton, label);
  Future<void> open(WidgetTester tester) =>
      tapVisible(tester, button('Continue with Email'));
  Future<void> loginForm(WidgetTester tester) async {
    await open(tester);
    await tapVisible(tester, find.widgetWithText(TextButton, 'Log in'));
  }

  for (final width in [320.0, 375.0, 430.0]) {
    testWidgets(
      'registration and login scroll above keyboard at width $width',
      (tester) async {
        final fixture = await mount(
          tester,
          size: Size(width, 812),
          textScale: 2,
          keyboard: 280,
        );
        await open(tester);
        await tapVisible(tester, button('Create account'));
        expect(find.text('Email is required'), findsOneWidget);
        expect(find.text('Please confirm your password'), findsOneWidget);
        await tapVisible(tester, find.widgetWithText(TextButton, 'Log in'));
        await tapVisible(tester, button('Log in'));
        expect(find.text('Email is required'), findsOneWidget);
        expect(find.text('Password is required'), findsOneWidget);
        final rect = tester.getRect(button('Log in'));
        expect(rect.left, greaterThanOrEqualTo(16));
        expect(rect.right, lessThanOrEqualTo(width - 16));
        expect(rect.height, greaterThanOrEqualTo(48));
        expect(fixture.adapter.requests, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('landscape registration keeps submit reachable', (tester) async {
    await mount(
      tester,
      size: const Size(812, 375),
      textScale: 2,
      keyboard: 150,
    );
    await open(tester);
    await tester.ensureVisible(_field('Confirm Password'));
    await tester.enterText(_field('Confirm Password'), 'mismatch');
    await tapVisible(tester, button('Create account'));
    expect(find.text('Passwords do not match'), findsOneWidget);
    // Validation inserts error lines; the button remains reachable by scrolling.
    await tester.ensureVisible(button('Create account'));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(button('Create account')).bottom,
      lessThanOrEqualTo(375 - 150),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('welcome has correct actions; sheet backs out and opens again', (
    tester,
  ) async {
    await mount(tester);
    expect(find.text('Sobrano'), findsOneWidget);
    expect(find.text('Welcome'), findsOneWidget);
    expect(find.text('Your conversations, organized.'), findsOneWidget);
    expect(find.text('Continue with Apple'), findsOneWidget);
    expect(
      find.text(
        'By pressing “Continue with Email” or “Continue with Apple”, you agree to our Privacy Policy.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Terms of Service'), findsNothing);
    await open(tester);
    expect(find.text('Create an account'), findsOneWidget);
    await tapVisible(tester, find.byTooltip('Back'));
    expect(find.text('Create an account'), findsNothing);
    await loginForm(tester);
    expect(find.text('Welcome back'), findsOneWidget);
    expect(_field('Name'), findsNothing);
    expect(_field('Confirm Password'), findsNothing);
    await tapVisible(tester, find.text('Sign up'));
    expect(_field('Confirm Password'), findsOneWidget);
  });

  testWidgets('login submits unchanged credentials and navigates to Record', (
    tester,
  ) async {
    final fixture = await mount(tester, keyboard: 280);
    await loginForm(tester);
    fixture.adapter.enqueue(200, {'token': _token()});
    await tester.enterText(_field('Email'), ' owner@example.invalid ');
    await tester.enterText(_field('Password'), '短');
    await tapVisible(tester, button('Log in'));
    expect(fixture.router.routeInformationProvider.value.uri.path, '/record');
    expect(fixture.adapter.requests.single.data, {
      'email': 'owner@example.invalid',
      'password': '短',
    });
    expect(await const SecureStorage().getToken(), isNotNull);
  });

  testWidgets('UTF-8 password validation and submitted name preserved', (
    tester,
  ) async {
    final fixture = await mount(tester, textScale: 2, keyboard: 280);
    await open(tester);
    await tester.enterText(_field('Name'), 'Яна');
    await tester.enterText(_field('Email'), 'new@example.invalid');
    await tester.enterText(_field('Password'), 'яяя');
    await tester.enterText(_field('Confirm Password'), 'яяя');
    await tapVisible(tester, button('Create account'));
    expect(
      find.text('Password must be at least 8 UTF-8 bytes'),
      findsOneWidget,
    );
    expect(fixture.adapter.requests, isEmpty);
    await tester.enterText(_field('Password'), 'яяяя');
    await tester.enterText(_field('Confirm Password'), 'яяяя');
    fixture.adapter.enqueue(202, registrationFixture());
    await tapVisible(tester, button('Create account'));
    expect(fixture.adapter.requests.single.data, {
      'email': 'new@example.invalid',
      'password': 'яяяя',
      'display_name': 'Яна',
    });
    expect(find.text('Verify your email'), findsOneWidget);
    expect(fixture.router.routeInformationProvider.value.uri.path, '/login');
    expect(await const SecureStorage().getToken(), isNull);
  });

  testWidgets('login blocks double submit and displays server error', (
    tester,
  ) async {
    final fixture = await mount(tester);
    await loginForm(tester);
    await tester.enterText(_field('Email'), 'owner@example.invalid');
    await tester.enterText(_field('Password'), 'fixture');
    final response = fixture.adapter.defer();
    await tester.tap(button('Log in'));
    await tester.pump();
    expect(
      tester.widget<ElevatedButton>(find.byType(ElevatedButton).last).onPressed,
      isNull,
    );
    response.complete(
      ScriptedAdapter.reply(401, {'code': 'invalid_credentials'}),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Could not sign in. Check your email and password.'),
      findsOneWidget,
    );
    expect(fixture.adapter.requests, hasLength(1));
  });

  testWidgets('password visibility is reset when changing mode', (
    tester,
  ) async {
    await mount(tester);
    await open(tester);
    final field = find.descendant(
      of: _field('Password'),
      matching: find.byType(TextField),
    );
    final toggle = find.descendant(
      of: _field('Password'),
      matching: find.byTooltip('Show password'),
    );
    expect(tester.widget<TextField>(field).obscureText, isTrue);
    await tapVisible(tester, toggle);
    expect(tester.widget<TextField>(field).obscureText, isFalse);
    await tapVisible(tester, find.widgetWithText(TextButton, 'Log in'));
    expect(tester.widget<TextField>(field).obscureText, isTrue);
  });

  testWidgets('confirmation revalidates when original password changes', (
    tester,
  ) async {
    await mount(tester);
    await open(tester);
    await tester.enterText(_field('Password'), 'password1');
    await tester.enterText(_field('Confirm Password'), 'password2');
    await tapVisible(tester, button('Create account'));
    expect(find.text('Passwords do not match'), findsOneWidget);
    await tester.enterText(_field('Password'), 'password2');
    await tester.pumpAndSettle();
    expect(find.text('Passwords do not match'), findsNothing);
  });

  testWidgets('desktop panel remains horizontally centered', (tester) async {
    await mount(
      tester,
      size: const Size(1280, 800),
      platform: TargetPlatform.macOS,
    );
    await loginForm(tester);
    final rect = tester.getRect(_field('Email'));
    expect(rect.width, lessThan(520));
    expect(rect.center.dx, 640);
    expect(tester.takeException(), isNull);
  });
}
