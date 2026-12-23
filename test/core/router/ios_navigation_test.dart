import 'package:dict_ai/features/auth/presentation/profile_screen.dart';
import 'package:dict_ai/features/auth/presentation/particle_logo.dart';
import 'package:dict_ai/features/auth/presentation/profile_notifier.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dict_ai/app.dart';
import 'package:dict_ai/core/config/app_config.dart';
import 'package:dict_ai/core/router/app_router.dart';
import 'package:dict_ai/core/shell/main_shell.dart';
import 'package:dict_ai/core/shell/tab_transition.dart';
import 'package:dict_ai/core/storage/secure_storage.dart';
import 'package:dict_ai/core/theme/app_colors.dart';
import 'package:dict_ai/core/theme/app_theme.dart';
import 'package:dict_ai/features/record/presentation/record_notifier.dart';
import 'package:dict_ai/features/results/presentation/results_notifier.dart';
import 'package:dict_ai/shared/providers/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/fakes.dart';

const _content = Key('route-content');
final _bar = find.byKey(const ValueKey('bottom-navigation-capsule'));
Finder _tab(int index) => find.byKey(ValueKey('shell-tab-$index'));
const _workspaceId = '22222222-2222-4222-8222-222222222222';
const _ownerId = '11111111-1111-4111-8111-111111111111';

class _NavigationAdapter extends ScriptedAdapter {
  _NavigationAdapter({this.displayName = ''});
  final String displayName;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final workspace = {
      'workspace_id': _workspaceId,
      'owner_user_id': _ownerId,
      'name': 'Mobile workspace',
      'created_at': '2026-11-16T12:00:00Z',
    };
    if (options.method != 'GET') {
      throw StateError('Unexpected mutation in navigation test');
    }
    return ScriptedAdapter.reply(200, switch (options.path) {
      '/auth/me' => {
        'user_id': _ownerId,
        'email': 'owner@example.invalid',
        'display_name': displayName,
      },
      '/workspaces/' => {
        'data': [workspace],
        'pagination': {'page': 1, 'limit': 20, 'total': 1, 'total_pages': 1},
      },
      '/workspaces/$_workspaceId' => workspace,
      '/workspaces/$_workspaceId/participants' => [],
      '/meetings/results' => {
        'data': [],
        'pagination': {'page': 1, 'limit': 20, 'total': 0, 'total_pages': 0},
      },
      _ => throw StateError('Unexpected path ${options.path}'),
    });
  }
}

void main() {
  setUp(resetStorageFakes);

  Future<GoRouter> mount(
    WidgetTester tester, {
    double width = 375,
    double height = 812,
    TargetPlatform platform = TargetPlatform.iOS,
    String location = '/record',
    double textScale = 1,
    double keyboard = 0,
    FutureOr<bool> Function()? canLeaveRecord,
    Widget? recordContent,
  }) async {
    await tester.binding.setSurfaceSize(Size(width, height));
    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: '/login',
          builder: (_, __) => const Center(child: Text('Signed out')),
        ),
        StatefulShellRoute(
          builder: (_, __, shell) => MainShell(child: shell),
          navigatorContainerBuilder: (_, shell, children) => TabTransition(
            index: shell.currentIndex,
            loaded: [
              for (var i = 0; i < shell.route.branches.length; i++)
                i == shell.currentIndex ||
                    shell.route.branches[i].navigatorKey.currentState != null,
            ],
            children: children,
          ),
          branches: [
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/record',
                  onExit: (_) => canLeaveRecord?.call() ?? true,
                  builder: (_, __) =>
                      recordContent ?? const SizedBox.expand(key: _content),
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/workspaces',
                  builder: (_, __) => const SizedBox.expand(key: _content),
                  routes: [
                    GoRoute(
                      path: ':workspaceId',
                      builder: (_, state) => Center(
                        key: _content,
                        child: Text(state.pathParameters['workspaceId']!),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/results',
                  builder: (_, __) => const SizedBox.expand(key: _content),
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/profile',
                  builder: (_, __) => const ProfileScreen(key: _content),
                ),
              ],
            ),
          ],
        ),
      ],
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
      await tester.binding.setSurfaceSize(null);
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(
            Dio(BaseOptions(baseUrl: 'https://fixture.invalid'))
              ..httpClientAdapter = _NavigationAdapter(),
          ),
          appConfigProvider.overrideWithValue(
            AppConfig.parse(apiBaseUrl: 'https://fixture.invalid'),
          ),
        ],
        child: MaterialApp.router(
          theme: AppTheme.dark.copyWith(platform: platform),
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              padding: EdgeInsets.fromLTRB(0, 47, 0, keyboard > 0 ? 0 : 34),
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
    return router;
  }

  int selected(WidgetTester tester) => List.generate(4, (i) => i).singleWhere(
    (i) =>
        tester
            .widget<Semantics>(
              find
                  .ancestor(of: _tab(i), matching: find.byType(Semantics))
                  .first,
            )
            .properties
            .selected ==
        true,
  );

  Future<void> select(WidgetTester tester, int index) async {
    await tester.tap(_tab(index));
    if (index == 3) {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
    } else {
      await tester.pumpAndSettle();
    }
  }

  for (final width in [320.0, 375.0, 430.0]) {
    testWidgets('iOS bottom tabs fit width $width and safe areas', (
      tester,
    ) async {
      final router = await mount(tester, width: width);
      expect(_bar, findsOneWidget);
      for (var i = 0; i < 4; i++) {
        expect(_tab(i), findsOneWidget);
      }
      expect(find.byTooltip('Log out'), findsNothing);
      expect(find.text('Log out'), findsNothing);
      expect(selected(tester), 0);
      final content = tester.getRect(find.byKey(_content));
      final bar = tester.getRect(_bar);
      expect(content.left, 0);
      expect(content.width, width);
      expect(content.top, greaterThanOrEqualTo(47 + kToolbarHeight));
      expect(content.bottom, lessThanOrEqualTo(bar.top));
      expect(bar.bottom, lessThanOrEqualTo(812 - 34));
      expect(bar.width, width - 24);
      expect(bar.center.dx, closeTo(width / 2, 0.01));
      expect(
        (tester.widget<DecoratedBox>(_bar).decoration as BoxDecoration).color,
        const Color(0xFF1C1C1E),
      );
      final indicator = find.byKey(
        const ValueKey('bottom-navigation-indicator'),
      );
      final indicatorDecoration =
          tester
                  .widget<DecoratedBox>(
                    find.descendant(
                      of: indicator,
                      matching: find.byType(DecoratedBox),
                    ),
                  )
                  .decoration
              as BoxDecoration;
      expect(indicatorDecoration.color, Colors.black);
      final labels = ['Record', 'Workspaces', 'Results', 'Profile'];
      for (var i = 0; i < labels.length; i++) {
        final tab = _tab(i);
        final icon = find.descendant(of: tab, matching: find.byType(Icon));
        final label = find.descendant(of: tab, matching: find.text(labels[i]));
        expect(tester.getRect(tab).width, closeTo((bar.width - 6) / 4, .01));
        expect(tester.widget<Icon>(icon).size, 26);
        if (i == 1) {
          expect(tester.widget<Icon>(icon).icon, Icons.folder_rounded);
        }
        if (i == 3) {
          expect(tester.widget<Icon>(icon).icon, Icons.person_rounded);
        }
        expect(
          tester.getRect(icon).bottom,
          lessThan(tester.getRect(label).top),
        );
        expect(
          tester.getCenter(icon).dx,
          closeTo(tester.getCenter(label).dx, .1),
        );
        expect(
          tester.widget<Icon>(icon).color,
          i == 0 ? const Color(0xFFA7F2E4) : Colors.white,
        );
        expect(
          tester.widget<Text>(label).style?.color,
          i == 0 ? const Color(0xFFA7F2E4) : const Color(0xFFE5E5E5),
        );
      }
      BoxDecoration background() =>
          tester
                  .widget<DecoratedBox>(
                    find.byKey(const ValueKey('app-shell-background')),
                  )
                  .decoration
              as BoxDecoration;
      expect(background().color, Colors.black);
      final title = tester.getRect(find.text('Sobrano'));
      final avatar = tester.getRect(
        find.byKey(const ValueKey('shell-profile-avatar')),
      );
      expect(title.left, closeTo(width - avatar.right, 0.1));
      expect(title.center.dy, closeTo(avatar.center.dy, 0.1));
      for (final label in ['Record', 'Workspaces', 'Results', 'Profile']) {
        expect(
          tester.getRect(find.text(label)).bottom,
          lessThanOrEqualTo(812 - 34),
        );
      }
      for (final (index, path) in [
        (1, '/workspaces'),
        (2, '/results'),
        (3, '/profile'),
        (0, '/record'),
      ]) {
        await select(tester, index);
        expect(router.routeInformationProvider.value.uri.path, path);
        if (path == '/record') {
          expect(background().color, Colors.black);
        } else {
          expect(background().gradient, AppColors.atmosphereGradient);
        }
        expect(selected(tester), index);
        expect(
          tester
              .getCenter(
                find.byKey(const ValueKey('bottom-navigation-indicator')),
              )
              .dx,
          closeTo(tester.getCenter(_tab(index)).dx, 0.1),
        );
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'iOS keeps bottom tabs in landscape with keyboard and large text',
    (tester) async {
      await mount(tester, width: 932, height: 430, textScale: 2, keyboard: 160);
      expect(_bar, findsOneWidget);
      expect(find.byTooltip('Log out'), findsNothing);
      expect(
        tester.getRect(find.byKey(_content)).bottom,
        lessThanOrEqualTo(tester.getRect(_bar).top),
      );
      await select(tester, 2);
      expect(selected(tester), 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('one pill slides across intermediate tab and retargets', (
    tester,
  ) async {
    final router = await mount(tester);
    final pill = find.byKey(const ValueKey('bottom-navigation-indicator'));
    final start = tester.getCenter(pill).dx;
    final destination = tester.getCenter(_tab(2)).dx;
    await tester.tap(_tab(2));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));
    final moving = tester.getRect(pill);
    var hasInterpolatedColor = false;
    for (var i = 0; i < 4; i++) {
      final tab = _tab(i);
      final bounds = tester.getRect(tab);
      final amount = (moving.intersect(bounds).width / bounds.width).clamp(
        0.0,
        1.0,
      );
      final icon = tester.widget<Icon>(
        find.descendant(of: tab, matching: find.byType(Icon)),
      );
      expect(
        icon.color,
        Color.lerp(Colors.white, const Color(0xFFA7F2E4), amount),
      );
      if (amount > 0 && amount < 1) hasInterpolatedColor = true;
    }
    expect(hasInterpolatedColor, isTrue);
    await tester.pump(const Duration(milliseconds: 70));
    final midway = tester.getCenter(pill).dx;
    expect(midway, greaterThan(start));
    expect(midway, lessThan(destination));
    expect(pill, findsOneWidget);
    await tester.tap(_tab(1));
    await tester.pump();
    expect(tester.getCenter(pill).dx, closeTo(midway, 1));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/workspaces');
    expect(
      tester.getCenter(pill).dx,
      closeTo(tester.getCenter(_tab(1)).dx, .1),
    );
    router.go('/workspaces/fixture');
    await tester.pumpAndSettle();
    await select(tester, 2);
    await select(tester, 1);
    expect(
      router.routeInformationProvider.value.uri.path,
      '/workspaces/fixture',
    );
    expect(find.text('fixture'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rapid reverse keeps the viewport covered by retained branches', (
    tester,
  ) async {
    final active = ValueNotifier(0);
    addTearDown(active.dispose);
    final children = List<Widget>.generate(
      4,
      (i) => ColoredBox(key: ValueKey('branch-$i'), color: Colors.primaries[i]),
    );
    const viewport = ValueKey('transition-viewport');
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark.copyWith(platform: TargetPlatform.iOS),
        home: Center(
          child: SizedBox(
            key: viewport,
            width: 320,
            height: 400,
            child: ValueListenableBuilder<int>(
              valueListenable: active,
              builder: (_, index, __) =>
                  TabTransition(index: index, children: children),
            ),
          ),
        ),
      ),
    );
    final bounds = tester.getRect(find.byKey(viewport));
    void covered() {
      final visible =
          [
              for (var i = 0; i < 4; i++)
                if (find.byKey(ValueKey('branch-$i')).evaluate().isNotEmpty)
                  tester
                      .getRect(find.byKey(ValueKey('branch-$i')))
                      .intersect(bounds),
            ].where((rect) => rect.width > 0).toList()
            ..sort((a, b) => a.left.compareTo(b.left));
      var edge = bounds.left;
      for (final rect in visible) {
        expect(rect.left, lessThanOrEqualTo(edge + .01));
        if (rect.right > edge) edge = rect.right;
      }
      expect(edge, closeTo(bounds.right, .01));
    }

    active.value = 3;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 140));
    covered();
    expect(
      tester.getRect(find.byKey(const ValueKey('branch-3'))).left,
      greaterThan(bounds.left),
    );
    active.value = 1;
    await tester.pump();
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 35));
      covered();
    }
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(const ValueKey('branch-1'))), bounds);
    for (final i in [0, 2, 3]) {
      expect(find.byKey(ValueKey('branch-$i')), findsNothing);
    }
    active.value = 0;
    await tester.pump();
    expect(
      tester.getRect(find.byKey(const ValueKey('branch-0'))).right,
      closeTo(bounds.left, .01),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'swipe tracks content and pill, cancels and commits in both directions',
    (tester) async {
      const record = ValueKey('record-swipe-fixture');
      final router = await mount(
        tester,
        recordContent: const SizedBox.expand(key: record),
      );
      // Visit once so the real retained neighbor is present during the gesture.
      await select(tester, 1);
      await select(tester, 0);
      final original = tester.getRect(find.byKey(record));
      final title = tester.getRect(find.text('Sobrano'));
      final bar = tester.getRect(_bar);
      final pill = find.byKey(const ValueKey('bottom-navigation-indicator'));
      final start = tester.getCenter(pill).dx;
      final span = tester.getCenter(_tab(1)).dx - start;
      final gesture = await tester.startGesture(original.center);
      await gesture.moveBy(const Offset(-35, 0));
      await tester.pump(const Duration(milliseconds: 50));
      await gesture.moveBy(const Offset(-75, 0));
      await tester.pump(const Duration(milliseconds: 50));
      final offset = original.left - tester.getRect(find.byKey(record)).left;
      expect(offset, greaterThan(60));
      expect(
        tester.getCenter(pill).dx,
        closeTo(start + offset / original.width * span, .1),
      );
      expect(tester.getRect(find.text('Sobrano')), title);
      expect(tester.getRect(_bar), bar);
      expect(router.routeInformationProvider.value.uri.path, '/record');
      expect(selected(tester), 0);
      final movingInk = tester
          .widget<Icon>(
            find.descendant(of: _tab(1), matching: find.byType(Icon)),
          )
          .color;
      expect(movingInk, isNot(Colors.white));
      expect(movingInk, isNot(const Color(0xFFA7F2E4)));
      await gesture.cancel();
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byKey(record)), original);
      expect(tester.getCenter(pill).dx, closeTo(start, .1));
      expect(selected(tester), 0);

      // Releasing a slow short gesture is also a cancellation.
      final short = await tester.startGesture(original.center);
      await short.moveBy(const Offset(-48, 0));
      await tester.pump(const Duration(milliseconds: 250));
      await short.up();
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/record');

      await tester.dragFrom(original.center, const Offset(-175, 0));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/workspaces');
      expect(selected(tester), 1);
      expect(
        tester.getCenter(pill).dx,
        closeTo(tester.getCenter(_tab(1)).dx, .1),
      );
      await tester.dragFrom(original.center, const Offset(170, 0));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/record');
      expect(tester.getRect(find.byKey(record)), original);
      // The first and last pages cannot overscroll into nonexistent branches.
      await tester.dragFrom(original.center, const Offset(175, 0));
      await tester.pumpAndSettle();
      expect(selected(tester), 0);
      await select(tester, 3);
      await tester.dragFrom(
        Offset(original.center.dx, original.top + 10),
        const Offset(-155, 0),
      );
      await tester.pump(const Duration(milliseconds: 350));
      expect(selected(tester), 3);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'swipe uses existing async exit guard and restores when rejected',
    (tester) async {
      var exits = 0;
      final authorization = Completer<bool>();
      final router = await mount(
        tester,
        canLeaveRecord: () {
          exits++;
          return authorization.future;
        },
      );
      final center = tester.getCenter(find.byKey(_content));
      await tester.dragFrom(center, const Offset(-180, 0));
      await tester.pump();
      expect(exits, 1);
      expect(router.routerDelegate.currentConfiguration.uri.path, '/record');
      authorization.complete(false);
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/record');
      expect(selected(tester), 0);
      expect(
        tester
            .getCenter(
              find.byKey(const ValueKey('bottom-navigation-indicator')),
            )
            .dx,
        closeTo(tester.getCenter(_tab(0)).dx, .1),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'vertical scroll, horizontal list, dismiss gesture and edge keep their priority',
    (tester) async {
      final vertical = ScrollController();
      final horizontal = ScrollController();
      addTearDown(vertical.dispose);
      addTearDown(horizontal.dispose);
      var dismissed = 0;
      final router = await mount(
        tester,
        recordContent: ListView(
          controller: vertical,
          children: [
            SizedBox(
              key: const ValueKey('nested-horizontal'),
              height: 110,
              child: ListView(
                controller: horizontal,
                scrollDirection: Axis.horizontal,
                children: List.generate(
                  8,
                  (_) => const SizedBox(
                    width: 120,
                    child: ColoredBox(color: Colors.blue),
                  ),
                ),
              ),
            ),
            Dismissible(
              key: const ValueKey('nested-dismiss'),
              direction: DismissDirection.horizontal,
              confirmDismiss: (_) async {
                dismissed++;
                return false;
              },
              child: const SizedBox(
                height: 76,
                child: ColoredBox(color: Colors.red),
              ),
            ),
            const SizedBox(height: 900, child: ColoredBox(color: Colors.green)),
          ],
        ),
      );
      final list = find.byKey(const ValueKey('nested-horizontal'));
      await tester.dragFrom(tester.getCenter(list), const Offset(-150, 0));
      await tester.pumpAndSettle();
      expect(horizontal.offset, greaterThan(50));
      expect(selected(tester), 0);
      await tester.dragFrom(
        tester.getCenter(find.byKey(const ValueKey('nested-dismiss'))),
        const Offset(-205, 0),
      );
      await tester.pumpAndSettle();
      expect(dismissed, 1);
      expect(selected(tester), 0);
      await tester.dragFrom(const Offset(170, 440), const Offset(0, -180));
      await tester.pumpAndSettle();
      expect(vertical.offset, greaterThan(80));
      expect(selected(tester), 0);
      // Right edge reserved for native gestures; do not capture even a leftward drag.
      await tester.dragFrom(const Offset(365, 470), const Offset(-190, 0));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/record');
      await tester.dragFrom(const Offset(180, 470), const Offset(-170, 0));
      await tester.pumpAndSettle();
      expect(selected(tester), 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('rapid swipe and tab presses share the current position', (
    tester,
  ) async {
    final router = await mount(tester);
    final center = tester.getCenter(find.byKey(_content));
    await tester.dragFrom(center, const Offset(-175, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    final pill = find.byKey(const ValueKey('bottom-navigation-indicator'));
    final previous = tester.getCenter(pill).dx;
    await tester.tap(_tab(3));
    await tester.pump();
    expect(tester.getCenter(pill).dx, closeTo(previous, 1));
    await tester.pump(const Duration(milliseconds: 90));
    await tester.tap(_tab(2));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/results');
    expect(selected(tester), 2);
    expect(
      tester.getCenter(pill).dx,
      closeTo(tester.getCenter(_tab(2)).dx, .1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'first swipe previews unloaded branch without committing and restores detailed route',
    (tester) async {
      final router = await mount(tester);
      final center = tester.getCenter(find.byKey(_content));
      final gesture = await tester.startGesture(center);
      await gesture.moveBy(const Offset(-100, 0));
      await tester.pump(const Duration(milliseconds: 40));
      // The branch Navigator is not created until its route commits.
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(router.routerDelegate.currentConfiguration.uri.path, '/record');
      await gesture.cancel();
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(selected(tester), 0);

      router.go('/workspaces/fixture');
      await tester.pumpAndSettle();
      expect(find.text('fixture'), findsOneWidget);
      await tester.dragFrom(center, const Offset(-180, 0));
      await tester.pumpAndSettle();
      expect(selected(tester), 2);
      await tester.dragFrom(center, const Offset(180, 0));
      await tester.pumpAndSettle();
      expect(
        router.routerDelegate.currentConfiguration.uri.path,
        '/workspaces/fixture',
      );
      expect(find.text('fixture'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'swipe is disabled while editing with visible keyboard, taps still work',
    (tester) async {
      final router = await mount(tester, keyboard: 160);
      final center = tester.getCenter(find.byKey(_content));
      await tester.dragFrom(center, const Offset(-180, 0));
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/record');
      expect(selected(tester), 0);
      await select(tester, 1);
      expect(selected(tester), 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'rapid consecutive swipes move by gesture direction, not previous animation direction',
    (tester) async {
      final router = await mount(tester);
      final center = tester.getCenter(find.byKey(_content));
      await tester.dragFrom(center, const Offset(-175, 0));
      await tester.pump();
      expect(
        router.routerDelegate.currentConfiguration.uri.path,
        '/workspaces',
      );
      await tester.pump(const Duration(milliseconds: 20));
      await tester.dragFrom(center, const Offset(-175, 0));
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/results');
      expect(selected(tester), 2);
      await tester.dragFrom(center, const Offset(175, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      await tester.dragFrom(center, const Offset(175, 0));
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/record');
      expect(selected(tester), 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('reselecting tabs preserves workspace path, query and extra', (
    tester,
  ) async {
    final router = await mount(tester, location: '/record?workspaceId=fixture');
    final extra = Object();
    router.go('/record?workspaceId=fixture', extra: extra);
    await tester.pumpAndSettle();
    await select(tester, 0);
    expect(router.routeInformationProvider.value.uri.queryParameters, {
      'workspaceId': 'fixture',
    });
    expect(router.routerDelegate.currentConfiguration.extra, same(extra));

    router.go('/workspaces/fixture');
    await tester.pumpAndSettle();
    expect(selected(tester), 1);
    await select(tester, 1);
    expect(
      router.routeInformationProvider.value.uri.path,
      '/workspaces/fixture',
    );
    expect(find.text('fixture'), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/workspaces');
    expect(selected(tester), 1);
    expect(find.byType(BackButton), findsNothing);
    router.go('/workspaces/fixture');
    await tester.pumpAndSettle();
    await router.routerDelegate.popRoute();
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/workspaces');
    expect(selected(tester), 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'rejected route exit keeps Record selected until guard allows it',
    (tester) async {
      var allow = false;
      var exits = 0;
      final router = await mount(
        tester,
        canLeaveRecord: () {
          exits++;
          return allow;
        },
      );
      await select(tester, 2);
      expect(exits, 1);
      expect(router.routeInformationProvider.value.uri.path, '/record');
      expect(selected(tester), 0);
      allow = true;
      await select(tester, 2);
      expect(exits, 2);
      expect(router.routeInformationProvider.value.uri.path, '/results');
      expect(selected(tester), 2);
    },
  );

  testWidgets('profile header follows swipe, cancellation and tab selection', (
    tester,
  ) async {
    final router = await mount(tester, location: '/results');
    final header = find.byKey(const ValueKey('shell-profile-opacity'));
    final logo = find.text('Sobrano');
    final titleRect = tester.getRect(logo);
    double opacity() => tester.widget<Opacity>(header).opacity;
    expect(opacity(), 1);
    final center = tester.getCenter(find.byKey(_content));
    final gesture = await tester.startGesture(center);
    await gesture.moveBy(const Offset(-100, 0));
    await tester.pump();
    expect(opacity(), inExclusiveRange(0, 1));
    final pill = find.byKey(const ValueKey('bottom-navigation-indicator'));
    final progress =
        (tester.getCenter(pill).dx - tester.getCenter(_tab(2)).dx) /
        tester.getSize(_tab(2)).width;
    expect(opacity(), closeTo(1 - progress, .01));
    expect(tester.getRect(logo), titleRect);
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(opacity(), 1);
    await select(tester, 3);
    expect(router.routeInformationProvider.value.uri.path, '/profile');
    expect(opacity(), 0);
    expect(tester.getRect(logo), titleRect);
    final animation = find.byType(ParticleLogo, skipOffstage: false);
    expect(tester.widget<ParticleLogo>(animation).active, isTrue);
    final departure = await tester.startGesture(const Offset(90, 300));
    await departure.moveBy(const Offset(90, 0));
    await tester.pump();
    expect(opacity(), inExclusiveRange(0, 1));
    await departure.cancel();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(opacity(), 0);
    expect(
      tester
          .widget<IgnorePointer>(
            find
                .ancestor(of: header, matching: find.byType(IgnorePointer))
                .first,
          )
          .ignoring,
      isTrue,
    );
    await select(tester, 2);
    expect(opacity(), 1);
    expect(tester.getRect(logo), titleRect);
    expect(tester.widget<ParticleLogo>(animation).active, isFalse);
  });

  testWidgets(
    'saved name and avatar update the retained shell profile identity',
    (tester) async {
      reduceDecorativeMotion(tester);
      await mount(tester, location: '/profile');
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ProfileScreen)),
      );
      final adapter = ScriptedAdapter();
      container.read(dioProvider).httpClientAdapter = adapter;
      await tester.tap(find.byTooltip('Edit name'));
      await tester.pumpAndSettle();
      final field = find.descendant(
        of: find.byKey(const ValueKey('profile-name-input')),
        matching: find.byType(TextField),
      );
      await tester.enterText(field, 'Updated owner');
      adapter.enqueue(200, {'display_name': 'Updated owner'});
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final bytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAYAAADED76LAAAAEklEQVR4nGOIqljwHx9mGBkKAFPYnEGPqigqAAAAAElFTkSuQmCC',
      );
      adapter.enqueue(204, '');
      unawaited(
        container
            .read(profileNotifierProvider.notifier)
            .saveAvatar(_ownerId, bytes),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('profile-name'))).data,
        'Updated owner',
      );
      await select(tester, 2);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('shell-profile-name')))
            .data,
        'Updated owner',
      );
      final avatar = tester.widget<CircleAvatar>(
        find.byKey(const ValueKey('shell-profile-avatar')),
      );
      expect((avatar.foregroundImage as MemoryImage).bytes, bytes);
    },
  );

  testWidgets('mobile logout clears credentials and leaves the shell', (
    tester,
  ) async {
    const storage = SecureStorage();
    await storage.saveEmail('fixture@example.invalid');
    await storage.saveToken('fixture-token');
    final router = await mount(tester);
    await select(tester, 3);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.ensureVisible(find.text('Log out'));
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    expect(await storage.getToken(), isNull);
    expect(await storage.getEmail(), isNull);
    expect(router.routeInformationProvider.value.uri.path, '/login');
    expect(find.text('Signed out'), findsOneWidget);
    expect(_bar, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide desktop keeps sidebar; narrow window uses bottom tabs', (
    tester,
  ) async {
    await mount(tester, width: 1280, platform: TargetPlatform.macOS);
    expect(_bar, findsNothing);
    expect(find.text('Log out'), findsOneWidget);
    await tester.tap(find.text('Results'));
    await tester.pumpAndSettle();
    await tester.binding.setSurfaceSize(const Size(375, 812));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(_bar, findsOneWidget);
    await tester.pump();
    expect(selected(tester), 2);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 375.0, 430.0]) {
    testWidgets('actual mobile app crosses feature routes at width $width', (
      tester,
    ) async {
      reduceDecorativeMotion(tester);
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await tester.binding.setSurfaceSize(Size(width, 812));
      const storage = SecureStorage();
      final directory = await tester.runAsync(
        () => Directory.systemTemp.createTemp('dictai-ios-navigation-'),
      );
      String encode(Object value) =>
          base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
      await storage.saveToken(
        '${encode({'alg': 'HS256'})}.${encode({'iss': 'dictai-auth-v2', 'aud': 'dictai-user', 'user_id': _ownerId, 'exp': DateTime.now().add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000})}.fixture',
      );
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWithValue(
            AppConfig.parse(apiBaseUrl: 'https://fixture.invalid'),
          ),
          batchApplicationSupportDirectoryProvider.overrideWithValue(
            () async => directory!,
          ),
        ],
      );
      final adapter = _NavigationAdapter(
        displayName: width == 320
            ? "An exceptionally long profile display name"
            : "",
      );
      final dio = container.read(dioProvider)..httpClientAdapter = adapter;
      final router = container.read(routerProvider)..go('/workspaces');
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        router.dispose();
        container.dispose();
        dio.close(force: true);
        await tester.runAsync(() => directory!.delete(recursive: true));
        debugDefaultTargetPlatformOverride = null;
        await tester.binding.setSurfaceSize(null);
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const App()),
      );
      await tester.pumpAndSettle();
      expect(selected(tester), 1);
      await tester.tap(find.text('Mobile workspace'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Close'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      router.go('/workspaces/$_workspaceId');
      await tester.pumpAndSettle();
      expect(
        router.routeInformationProvider.value.uri.path,
        '/workspaces/$_workspaceId',
      );
      expect(find.byType(BackButton), findsOneWidget);
      await tester.tap(find.text('New recording'));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.queryParameters, {
        'workspaceId': _workspaceId,
      });
      expect(
        container.read(recordNotifierProvider).selectedWorkspaceId,
        _workspaceId,
      );
      expect(selected(tester), 0);
      expect(find.text('Also capture system audio'), findsNothing);

      await tester.tap(_tab(2));
      await tester.pump();
      final session = (await tester.runAsync(
        () => container.read(batchSessionProvider.future),
      ))!;
      var loaded = false;
      for (var attempt = 0; attempt < 100; attempt++) {
        // The shell can restore the journal before Results mounts. Advance
        // widget-zone callbacks as well as real filesystem work on each turn.
        await tester.pump(const Duration(milliseconds: 10));
        final state = container.read(resultsNotifierProvider(session));
        if (!state.page.isLoading && !state.uploads.isLoading) {
          loaded = true;
          break;
        }
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
      }
      expect(
        loaded,
        isTrue,
        reason: 'Results did not load its page and journal',
      );
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/results');
      expect(selected(tester), 2);
      expect(
        adapter.requests.where(
          (r) =>
              r.path == '/meetings/results' &&
              !r.queryParameters.containsKey('workspace_id'),
        ),
        hasLength(1),
      );
      expect(adapter.requests.every((r) => r.method == 'GET'), isTrue);
      await tester.tap(_tab(3));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/profile');
      expect(find.text('owner@example.invalid'), findsOneWidget);
      if (width == 320) {
        final name = find.byKey(const ValueKey('shell-profile-name'));
        final avatar = find.byKey(const ValueKey('shell-profile-avatar'));
        expect(tester.widget<Text>(name).data, adapter.displayName);
        expect(tester.widget<Text>(name).overflow, TextOverflow.ellipsis);
        expect(
          tester.getRect(name).right,
          lessThan(tester.getRect(avatar).left),
        );
        expect(tester.getRect(avatar).right, closeTo(width - 16, .1));
      }

      expect(selected(tester), 3);
      await select(tester, 2);
      expect(
        adapter.requests.where(
          (r) =>
              r.path == '/meetings/results' &&
              !r.queryParameters.containsKey('workspace_id'),
        ),
        hasLength(1),
      );
      await select(tester, 3);
      await tester.ensureVisible(find.text('Log out'));
      await tester.tap(find.text('Log out'));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/login');
      expect(_bar, findsNothing);
      expect(find.text('Welcome'), findsOneWidget);
      expect(await storage.getToken(), isNull);
      expect(tester.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
    });
  }
}
