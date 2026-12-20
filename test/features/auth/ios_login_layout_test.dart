import 'dart:convert';

import 'package:dict_ai/core/config/app_config.dart';
import 'package:dict_ai/core/storage/secure_storage.dart';
import 'package:dict_ai/core/theme/app_theme.dart';
import 'package:dict_ai/features/auth/presentation/login_screen.dart';
import 'package:dict_ai/features/auth/presentation/email_activation_screen.dart';
import 'package:dict_ai/shared/providers/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/fakes.dart';
import '../../support/registration_fixtures.dart';

Finder _field(String label) => find.byKey(ValueKey('auth-field-$label'));

Finder get _notice => find.byKey(const ValueKey('auth-notice'));

Color _noticeGlow(WidgetTester tester) {
  final rim = find.descendant(
    of: _notice,
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is AnimatedContainer &&
          widget.decoration is BoxDecoration &&
          (widget.decoration! as BoxDecoration).boxShadow != null,
    ),
  );
  final decoration =
      tester.widget<AnimatedContainer>(rim).decoration! as BoxDecoration;
  return decoration.boxShadow!.single.color;
}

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

  for (final width in [320.0, 375.0, 430.0]) {
    testWidgets('forms and validation scroll above keyboard at width $width', (
      tester,
    ) async {
      final fixture = await mount(
        tester,
        size: Size(width, 812),
        textScale: 2,
        keyboard: 280,
      );
      await tapVisible(tester, find.byType(ElevatedButton));
      expect(find.text('Email is required'), findsOneWidget);
      expect(find.text('Password is required'), findsOneWidget);
      await tapVisible(tester, find.text('Sign Up'));
      expect(find.text('Create Account'), findsOneWidget);
      expect(_field('Confirm Password'), findsOneWidget);
      await tapVisible(tester, find.byType(ElevatedButton));
      expect(find.text('Email is required'), findsOneWidget);
      expect(find.text('Please confirm your password'), findsOneWidget);
      final button = tester.getRect(find.byType(ElevatedButton));
      expect(button.left, greaterThanOrEqualTo(16));
      expect(button.right, lessThanOrEqualTo(width - 16));
      expect(button.height, greaterThanOrEqualTo(48));
      expect(fixture.adapter.requests, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('landscape signup keeps confirmation and submit reachable', (
    tester,
  ) async {
    await mount(
      tester,
      size: const Size(812, 375),
      keyboard: 150,
      textScale: 2,
    );
    await tapVisible(tester, find.text('Sign Up'));
    await tester.ensureVisible(_field('Confirm Password'));
    await tester.enterText(_field('Confirm Password'), 'mismatch');
    await tapVisible(tester, find.byType(ElevatedButton));
    expect(find.text('Passwords do not match'), findsOneWidget);
    expect(find.text('Email is required'), findsOneWidget);
    await tester.ensureVisible(find.byType(ElevatedButton));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byType(ElevatedButton)).bottom,
      lessThanOrEqualTo(375 - 150),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'sign in submits unchanged credentials and navigates on success',
    (tester) async {
      final fixture = await mount(tester, keyboard: 280);
      fixture.adapter.enqueue(200, {'token': _token()});
      await tester.enterText(_field('Email'), ' owner@example.invalid ');
      await tester.enterText(_field('Password'), '短');
      await tapVisible(tester, find.byType(ElevatedButton));
      expect(fixture.router.routeInformationProvider.value.uri.path, '/record');
      expect(find.text('Authenticated route'), findsOneWidget);
      expect(fixture.adapter.requests.single.path, '/auth/login');
      expect(fixture.adapter.requests.single.data, {
        'email': 'owner@example.invalid',
        'password': '短',
      });
      expect(await const SecureStorage().getToken(), isNotNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('signup keeps UTF-8 byte validation and opens verification', (
    tester,
  ) async {
    final fixture = await mount(tester, textScale: 2, keyboard: 280);
    await tapVisible(tester, find.text('Sign Up'));
    await tester.enterText(_field('Email'), 'new@example.invalid');
    await tester.enterText(_field('Password'), 'яяя');
    await tester.enterText(_field('Confirm Password'), 'яяя');
    await tapVisible(tester, find.byType(ElevatedButton));
    expect(
      find.text('Password must be at least 8 UTF-8 bytes'),
      findsOneWidget,
    );
    expect(fixture.adapter.requests, isEmpty);
    await tester.enterText(_field('Password'), 'яяяя');
    await tester.enterText(_field('Confirm Password'), 'яяяя');
    fixture.adapter.enqueue(202, registrationFixture());
    await tapVisible(tester, find.byType(ElevatedButton));
    expect(fixture.adapter.requests.single.path, '/auth/register');
    expect(fixture.adapter.requests.single.data, {
      'email': 'new@example.invalid',
      'password': 'яяяя',
    });
    expect(_field('Confirm Password'), findsNothing);
    expect(find.text('Verify your email'), findsOneWidget);
    expect(find.text('new@example.invalid'), findsOneWidget);
    expect(
      fixture.router.routeInformationProvider.value.uri.path,
      '/verify-email',
    );
    expect(await const SecureStorage().getToken(), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'loading disables submit and tab changes clear the server error',
    (tester) async {
      final fixture = await mount(tester, textScale: 2, keyboard: 280);
      final response = fixture.adapter.defer();
      await tester.enterText(_field('Email'), 'owner@example.invalid');
      await tester.enterText(_field('Password'), 'fixture');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(ElevatedButton));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(ElevatedButton));
      await tester.pump();
      expect(
        tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
        isNull,
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      response.complete(
        ScriptedAdapter.reply(401, {'error': 'wrong password'}),
      );
      await tester.pumpAndSettle();
      expect(fixture.adapter.requests, hasLength(1));
      expect(
        find.descendant(
          of: _notice,
          matching: find.text(
            'Could not sign in. Check your email and password.',
          ),
        ),
        findsOneWidget,
      );
      await tapVisible(tester, find.text('Sign Up'));
      expect(
        find.text('Could not sign in. Check your email and password.'),
        findsNothing,
      );
      await tapVisible(tester, find.text('Sign In').first);
      expect(
        tester.widget<TextField>(_field('Email')).controller!.text,
        'owner@example.invalid',
      );
      expect(
        tester.widget<TextField>(_field('Password')).controller!.text,
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'registration idempotency conflict and server downtime share the glass notice',
    (tester) async {
      final fixture = await mount(tester);
      await tapVisible(tester, find.text('Sign Up'));
      await tester.enterText(_field('Email'), 'owner@example.invalid');
      await tester.enterText(_field('Password'), 'fixture password');
      await tester.enterText(_field('Confirm Password'), 'fixture password');

      final submit = find.byType(ElevatedButton);
      final card = find.byKey(const ValueKey('auth-card'));
      const accountExists =
          'This registration request has changed. Start a new registration.';
      const serverUnavailable =
          'Registration could not be confirmed. Retry with the same email and password to safely continue this request.';
      fixture.adapter.enqueue(409, {
        'error': 'email already exists',
        'code': 'idempotency_conflict',
      });
      await tapVisible(tester, submit);
      expect(
        find.descendant(of: _notice, matching: find.text(accountExists)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text(accountExists)),
        findsNothing,
      );
      final conflictGlow = _noticeGlow(tester);

      fixture.adapter.enqueue(503, {'error': 'service unavailable'});
      await tapVisible(tester, submit);
      expect(
        find.descendant(of: _notice, matching: find.text(serverUnavailable)),
        findsOneWidget,
      );
      expect(find.text(accountExists), findsNothing);
      expect(_noticeGlow(tester), conflictGlow);
      expect(fixture.adapter.requests, hasLength(2));
    },
  );

  for (final signingUp in [false, true]) {
    testWidgets('connection notice stays below the form, signup=$signingUp', (
      tester,
    ) async {
      final keyboard = signingUp ? 280.0 : 0.0;
      final fixture = await mount(
        tester,
        size: const Size(320, 812),
        keyboard: keyboard,
        textScale: signingUp ? 2 : 1,
      );
      if (signingUp) await tapVisible(tester, find.text('Sign Up'));

      final submit = find.byType(ElevatedButton);
      await tapVisible(tester, submit);
      final errorColor = tester
          .widget<Text>(find.text('Email is required'))
          .style!
          .color;
      await tester.enterText(_field('Email'), 'owner@example.invalid');
      await tester.enterText(_field('Password'), 'fixture password');
      if (signingUp) {
        await tester.enterText(_field('Confirm Password'), 'fixture password');
      }

      final response = fixture.adapter.defer();
      await tester.pumpAndSettle();
      await tester.ensureVisible(submit);
      await tester.pumpAndSettle();
      await tester.tap(submit);
      for (
        var frame = 0;
        frame < 10 && fixture.adapter.requests.isEmpty;
        frame++
      ) {
        await tester.pump(const Duration(milliseconds: 1));
      }
      expect(fixture.adapter.requests, hasLength(1));
      final request = fixture.adapter.requests.single;
      final card = find.byKey(const ValueKey('auth-card'));
      final startTop = tester.getTopLeft(card).dy;
      response.completeError(
        signingUp
            ? DioException.receiveTimeout(
                timeout: const Duration(seconds: 30),
                requestOptions: request,
              )
            : DioException.connectionError(
                requestOptions: request,
                reason: 'offline fixture',
              ),
      );
      final pendingNotice = find.byKey(
        const ValueKey('auth-notice'),
        skipOffstage: false,
      );
      for (
        var frame = 0;
        frame < 10 && pendingNotice.evaluate().isEmpty;
        frame++
      ) {
        await tester.pump(const Duration(milliseconds: 1));
      }
      expect(pendingNotice, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 160));
      final movingTop = tester.getTopLeft(card).dy;
      await tester.pumpAndSettle();
      if (!signingUp) {
        expect(movingTop, lessThan(startTop));
        expect(movingTop, greaterThan(tester.getTopLeft(card).dy));
      }

      final message = find.text(
        signingUp
            ? 'Registration could not be confirmed. Retry with the same email and password to safely continue this request.'
            : 'Could not reach the server. Check your connection.',
      );
      final notice = find.byKey(const ValueKey('auth-notice'));
      final glassRim = find.byWidgetPredicate(
        (widget) =>
            widget is AnimatedContainer &&
            widget.decoration is BoxDecoration &&
            (widget.decoration! as BoxDecoration).boxShadow != null,
      );
      final noticePreview = find.descendant(of: notice, matching: glassRim);
      final fieldPreview = find.ancestor(
        of: _field('Email'),
        matching: glassRim,
      );
      final decoration =
          tester.widget<AnimatedContainer>(noticePreview).decoration!
              as BoxDecoration;
      expect(decoration.gradient, isA<LinearGradient>());
      expect(
        decoration.boxShadow!.single.color,
        errorColor!.withValues(alpha: 0.34),
      );
      expect(tester.getSize(noticePreview), tester.getSize(fieldPreview));
      expect(tester.getRect(notice).center.dx, tester.getRect(card).center.dx);
      expect(find.descendant(of: card, matching: message), findsNothing);
      expect(
        tester.getRect(notice).top,
        greaterThan(tester.getRect(card).bottom),
      );
      await tester.ensureVisible(notice);
      await tester.pumpAndSettle();
      expect(tester.getRect(notice).bottom, lessThanOrEqualTo(812 - keyboard));
      await tester.ensureVisible(submit);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(submit).bottom,
        lessThan(tester.getRect(notice).top),
      );

      if (signingUp) {
        await tester.binding.setSurfaceSize(const Size(570, 380));
        await tester.pumpAndSettle();
        final offscreenNotice = find.byKey(
          const ValueKey('auth-notice'),
          skipOffstage: false,
        );
        await tester.ensureVisible(offscreenNotice);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(message, findsOneWidget);
        expect(tester.getRect(notice).top, lessThan(380 - keyboard));
        await tester.binding.setSurfaceSize(const Size(320, 812));
        await tester.pumpAndSettle();
      }

      await tapVisible(tester, find.text(signingUp ? 'Sign In' : 'Sign Up'));
      expect(message, findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('fields and password controls expose accessible labels', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await mount(tester);
    expect(find.bySemanticsLabel(RegExp('Email')), findsAtLeastNWidgets(1));
    expect(find.bySemanticsLabel(RegExp('Password')), findsAtLeastNWidgets(1));
    final password = _field('Password');
    final eye = find.descendant(
      of: password,
      matching: find.byIcon(Icons.visibility),
    );
    expect(
      tester.getRect(password).right - tester.getCenter(eye).dx,
      greaterThan(28),
    );
    await tapVisible(tester, find.byTooltip('Show password'));
    expect(find.byTooltip('Hide password'), findsOneWidget);
    expect(tester.widget<TextField>(_field('Password')).obscureText, isFalse);
    await tapVisible(tester, find.text('Sign Up'));
    expect(find.byTooltip('Show confirmation password'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('both modes keep the same card and submit geometry', (
    tester,
  ) async {
    await mount(tester);
    final card = find.byKey(const ValueKey('auth-card'));
    final submit = find.byType(ElevatedButton);
    final loginCard = tester.getRect(card);
    final loginSubmit = tester.getRect(submit);
    final loginEmail = tester.getRect(_field('Email'));
    final loginPassword = tester.getRect(_field('Password'));
    expect(find.text('Sobrano'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(loginSubmit.width, lessThan(tester.getSize(_field('Email')).width));
    expect(
      loginSubmit.height,
      lessThan(tester.getSize(_field('Email')).height),
    );

    await tapVisible(tester, find.text('Sign Up'));
    expect(tester.getRect(card), loginCard);
    expect(tester.getRect(submit), loginSubmit);
    final signupEmail = tester.getRect(_field('Email'));
    final signupPassword = tester.getRect(_field('Password'));
    final signupConfirm = tester.getRect(_field('Confirm Password'));
    expect(
      loginEmail.center.dy,
      closeTo((signupEmail.center.dy + signupPassword.center.dy) / 2, 0.01),
    );
    expect(
      loginPassword.center.dy,
      closeTo((signupPassword.center.dy + signupConfirm.center.dy) / 2, 0.01),
    );
    final password = tester.widget<TextField>(_field('Password')).decoration!;
    final confirmation = tester
        .widget<TextField>(_field('Confirm Password'))
        .decoration!;
    expect(
      (password.prefixIcon as Icon).icon,
      (confirmation.prefixIcon as Icon).icon,
    );
  });

  testWidgets(
    'focus moves the label above the glass and invalid input uses error color',
    (tester) async {
      await mount(tester);
      final email = _field('Email');
      TextField field() => tester.widget<TextField>(email);

      expect(field().decoration!.hintText, 'Email');
      expect(field().decoration!.prefixIcon, isA<Icon>());
      final surface = find.ancestor(
        of: email,
        matching: find.byType(DecoratedBox),
      );
      Color glow() => tester
          .widgetList<DecoratedBox>(surface)
          .map(
            (container) => (container.decoration as BoxDecoration?)?.boxShadow,
          )
          .whereType<List<BoxShadow>>()
          .first
          .single
          .color;
      final idleGlow = glow();
      final buttonColor = tester
          .widget<ElevatedButton>(find.byType(ElevatedButton))
          .style!
          .backgroundColor!
          .resolve({});
      await tester.tap(email);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      final intermediateGlow = glow();
      await tester.pumpAndSettle();
      final focusedColor = field().cursorColor!;
      expect(focusedColor, buttonColor);
      expect(intermediateGlow.a, greaterThan(idleGlow.a));
      expect(intermediateGlow.a, lessThan(glow().a));
      expect(glow(), focusedColor.withValues(alpha: 0.34));
      expect(field().decoration!.hintText, isNull);
      expect(field().decoration!.prefixIcon, isNull);
      final visibleLabel = find.descendant(
        of: find.byWidgetPredicate(
          (widget) => widget is AnimatedOpacity && widget.opacity == 1,
        ),
        matching: find.text('Email'),
      );
      expect(
        tester.getRect(visibleLabel).bottom,
        lessThan(tester.getRect(email).top),
      );

      await tester.enterText(email, 'owner name@example.invalid');
      await tester.pumpAndSettle();
      expect(field().cursorColor, isNot(focusedColor));
      expect(glow(), field().cursorColor!.withValues(alpha: 0.34));
      final error = find.text('Enter a valid email');
      expect(
        tester.getRect(error).top,
        greaterThan(tester.getRect(email).bottom),
      );
      expect(tester.widget<Text>(error).textAlign, TextAlign.right);
      expect(
        tester.getRect(error).right,
        closeTo(tester.getRect(email).right - 10.6, 0.01),
      );
      await tester.enterText(email, 'owner@example.invalid');
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid email'), findsNothing);
      expect(field().cursorColor, focusedColor);
      await tapVisible(tester, _field('Password'));
      expect(field().decoration!.prefixIcon, isNull);
    },
  );

  testWidgets('confirmation revalidates when the original password changes', (
    tester,
  ) async {
    await mount(tester);
    await tapVisible(tester, find.text('Sign Up'));
    await tester.enterText(_field('Password'), 'original password');
    await tester.enterText(_field('Confirm Password'), 'different password');
    await tester.pumpAndSettle();
    expect(find.text('Passwords do not match'), findsOneWidget);
    await tapVisible(tester, find.text('Sign In').first);
    await tapVisible(tester, find.text('Sign Up'));
    expect(
      tester.widget<TextField>(_field('Password')).controller!.text,
      isEmpty,
    );
    expect(
      tester.widget<TextField>(_field('Confirm Password')).controller!.text,
      isEmpty,
    );
    await tester.enterText(_field('Password'), 'original password');
    await tester.enterText(_field('Confirm Password'), 'different password');
    await tapVisible(tester, find.byType(ElevatedButton));
    expect(find.text('Passwords do not match'), findsOneWidget);
    await tester.enterText(_field('Password'), 'different password');
    await tester.pumpAndSettle();
    expect(find.text('Passwords do not match'), findsNothing);
    await tester.enterText(_field('Password'), 'original password');
    await tester.pumpAndSettle();
    expect(find.text('Passwords do not match'), findsOneWidget);
  });

  testWidgets('desktop retains a centered constrained form', (tester) async {
    await mount(
      tester,
      size: const Size(1280, 800),
      platform: TargetPlatform.macOS,
    );
    final field = tester.getRect(_field('Email'));
    expect(field.width, lessThan(440));
    expect(field.center.dx, 640);
    expect(find.text('Sobrano'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
