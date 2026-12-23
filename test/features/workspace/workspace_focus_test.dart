import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dict_ai/app.dart';
import 'package:dict_ai/core/config/app_config.dart';
import 'package:dict_ai/core/router/app_router.dart';
import 'package:dict_ai/core/storage/secure_storage.dart';
import 'package:dict_ai/core/theme/sobrano_controls.dart';
import 'package:dict_ai/features/record/presentation/record_notifier.dart';
import 'package:dict_ai/features/results/presentation/result_detail_screen.dart';
import 'package:dict_ai/features/workspace/presentation/workspace_focus_screen.dart';
import 'package:dict_ai/shared/providers/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';

const owner = '11111111-1111-4111-8111-111111111111';
const ws = '22222222-2222-4222-8222-222222222222';
const joined = '22222222-2222-4222-8222-222222222223';

class _Recording extends RecordNotifier {
  _Recording()
    : super(
        captureFactory: (_) => throw StateError('No hardware'),
        session: () async => throw StateError('No upload'),
      );
}

class _Adapter extends ScriptedAdapter {
  String name = 'Product & Design';
  bool inviteFails = false;
  bool resultsFail = false;
  bool pending = true;
  Completer<void>? invitationGate;
  Map<String, Object> get workspace => {
    'workspace_id': ws,
    'owner_user_id': owner,
    'name': name,
    'created_at': '2026-12-01T10:00:00Z',
  };

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async {
    requests.add(o);
    if (o.method == 'PUT' && o.path == '/workspaces/$ws') {
      name = (o.data as Map)['name'];
      return ScriptedAdapter.reply(200, workspace);
    }
    if (o.method == 'POST' && o.path.endsWith('/membership/invite')) {
      if (invitationGate != null) await invitationGate!.future;
      return ScriptedAdapter.reply(
        inviteFails ? 503 : 204,
        inviteFails ? {'error': 'unavailable'} : null,
      );
    }
    if (o.path == '/meetings/results' && resultsFail) {
      return ScriptedAdapter.reply(503, {'error': 'unavailable'});
    }
    return ScriptedAdapter.reply(200, switch (o.path) {
      '/auth/me' => {
        'user_id': owner,
        'display_name': 'Alex Morgan',
        'email': 'alex@example.invalid',
      },
      '/workspaces/' => {
        'data': [workspace],
        'pagination': {'page': 1, 'limit': 20, 'total': 1, 'total_pages': 1},
      },
      '/workspaces/membership/inbox' => [
        for (final (i, label) in [
          'Daria',
          'Mila',
          'Nikita',
          'Vera',
          'Yana',
          'Alexander',
        ].indexed)
          {
            'id': 'member-$i',
            'workspace_id': ws,
            'workspace_name': name,
            'display_name': label,
            'role': 'member',
            if (i == 1) 'email': 'mila@example.invalid',
          },
        {
          'id': 'joined',
          'workspace_id': joined,
          'workspace_name': 'Shared studio',
          'display_name': 'Taylor',
          'role': 'accepted',
          'member_count': 3,
        },
      ],
      '/meetings/results' => {
        'data': [
          if (o.queryParameters['workspace_id'] != joined)
            for (var i = 0; i < 7; i++)
              {
                'result_id': 'job-$i',
                'audio_id': 'audio-$i',
                'workspace_id': ws,
                'workspace_name': name,
                'upload_user_id': owner,
                'summary_url': '',
                'transcript_url': '',
                'status': i == 0
                    ? 'done'
                    : i == 1
                    ? 'failed'
                    : i == 2 && pending
                    ? 'pending'
                    : 'done',
                'created_at': '2026-12-22T12:00:00Z',
              },
        ],
        'pagination': {'page': 1, 'limit': 20, 'total': 7, 'total_pages': 1},
      },
      final p when p.endsWith('/speech-status') => {
        'job_id': 'job-0',
        'processing_version': 'fixture',
        'workspace_id': ws,
        'job_status': 'failed',
        'transcript_status': 'failed',
        'summary_status': 'failed',
      },
      final p when p.endsWith('/structured') => {
        'job_id': 'job-0',
        'processing_version': 'fixture',
        'workspace_id': ws,
        'job_status': 'failed',
        'transcript_status': 'failed',
        'summary_status': 'failed',
      },
      _ => throw StateError('Unexpected ${o.method} ${o.path}'),
    });
  }
}

void main() {
  setUp(resetStorageFakes);
  testWidgets(
    'Workspace detail: owner membership, modals, status, filter and retained navigation',
    (tester) async {
      reduceDecorativeMotion(tester);
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await tester.binding.setSurfaceSize(const Size(390, 844));
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
      tester.view.viewPadding = tester.view.padding;
      final output = Platform.environment['WORKSPACE_DETAIL_CAPTURE'];
      if (output != null) {
        await tester.runAsync(() async {
          for (final entry in {
            'MaterialIcons': [
              'build/unit_test_assets/fonts/MaterialIcons-Regular.otf',
            ],
            'CupertinoSystemText': ['/System/Library/Fonts/SFNS.ttf'],
            'CupertinoSystemDisplay': ['/System/Library/Fonts/SFNS.ttf'],
            'Manrope': [
              'assets/fonts/Manrope-Regular.ttf',
              'assets/fonts/Manrope-SemiBold.ttf',
              'assets/fonts/Manrope-Bold.ttf',
            ],
          }.entries) {
            final loader = FontLoader(entry.key);
            for (final p in entry.value) {
              loader.addFont(
                Future.value(ByteData.sublistView(File(p).readAsBytesSync())),
              );
            }
            await loader.load();
          }
        });
      }
      String encode(Object data) =>
          base64Url.encode(utf8.encode(jsonEncode(data))).replaceAll('=', '');
      await const SecureStorage().saveToken(
        '${encode({'alg': 'HS256'})}.${encode({'iss': 'dictai-auth-v2', 'aud': 'dictai-user', 'user_id': owner, 'exp': DateTime.now().add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000})}.fixture',
      );
      final dir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('sobrano-detail-'),
      );
      final adapter = _Adapter();
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWithValue(
            AppConfig.parse(apiBaseUrl: 'https://fixture.invalid'),
          ),
          batchApplicationSupportDirectoryProvider.overrideWithValue(
            () async => dir!,
          ),
          recordNotifierProvider.overrideWith((_) => _Recording()),
        ],
      );
      final dio = container.read(dioProvider)..httpClientAdapter = adapter;
      final router = container.read(routerProvider)..go('/workspaces');
      final boundary = GlobalKey();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        router.dispose();
        container.dispose();
        dio.close(force: true);
        await tester.runAsync(() => dir!.delete(recursive: true));
        debugDefaultTargetPlatformOverride = null;
        tester.view.reset();
        await tester.binding.setSurfaceSize(null);
      });
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: UncontrolledProviderScope(
            container: container,
            child: const App(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (output != null)
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
      final focus = find.byType(WorkspaceFocusScreen);
      Finder inside(Finder f) => find.descendant(of: focus, matching: f);
      var frame = 0;
      Future<void> save(String name) async {
        if (output == null) return;
        await tester.runAsync(() async {
          final image =
              await (boundary.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final data = (await image.toByteData(
            format: ui.ImageByteFormat.png,
          ))!;
          File('$output/$name.png').writeAsBytesSync(data.buffer.asUint8List());
          image.dispose();
        });
      }

      Future<void> settle([String? name]) async {
        if (output != null) {
          for (var i = 0; i < 10; i++) {
            await tester.pump(const Duration(milliseconds: 33));
            await save('frame-${(frame++).toString().padLeft(4, '0')}');
          }
        }
        await tester.pumpAndSettle();
        if (name != null) await save(name);
      }

      await tester.tap(find.widgetWithText(SobranoCard, adapter.name));
      await settle('workspace');
      expect(focus, findsOneWidget);
      expect(inside(find.text('Alex Morgan')), findsOneWidget);
      expect(inside(find.text('alex@example.invalid')), findsOneWidget);
      expect(find.text('Retry invitations'), findsNothing);
      expect(find.text('Withdraw invitation'), findsNothing);
      expect(inside(find.text('Dec 22, 2026')), findsWidgets);
      expect(inside(find.text('Ready')), findsWidgets);
      expect(inside(find.text('Failed')), findsWidgets);
      expect(inside(find.text('Processing')), findsWidgets);
      final plus = find.byKey(const Key('workspace-invite'));
      final position = tester.getCenter(plus);
      final members = find.byKey(
        const PageStorageKey('workspace-members-scroll'),
      );
      await tester.drag(members, const Offset(-190, 0));
      await settle('members-scrolled');
      expect(tester.getCenter(plus), position);
      await tester.drag(members, const Offset(220, 0));
      await settle();
      await tester.tap(inside(find.text('Alex Morgan')));
      await settle('owner-profile');
      expect(find.text('alex@example.invalid'), findsNWidgets(2));
      await tester.tap(find.byTooltip('Close profile'));
      await settle();
      await tester.tap(inside(find.text('Daria')));
      await settle('profile');
      expect(find.text('Email unavailable'), findsOneWidget);
      await tester.tapAt(const Offset(2, 2));
      await settle();
      expect(find.byTooltip('Close profile'), findsNothing);
      await tester.tap(inside(find.byTooltip('Rename workspace')));
      await settle('rename');
      await tester.enterText(find.byType(TextField).last, 'Sobrano Studio');
      await tester.tap(find.widgetWithText(SobranoButton, 'Save'));
      await settle();
      expect(inside(find.text('Sobrano Studio')), findsOneWidget);
      expect(adapter.name, 'Sobrano Studio');
      await tester.tap(plus);
      await settle('invite');
      await tester.enterText(find.byType(TextField).last, 'invalid');
      await tester.tap(find.widgetWithText(SobranoButton, 'Invite'));
      await settle();
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      adapter.inviteFails = true;
      await tester.enterText(
        find.byType(TextField).last,
        'member@example.invalid',
      );
      await tester.tap(find.widgetWithText(SobranoButton, 'Invite'));
      await settle();
      expect(find.byTooltip('Close invitation'), findsOneWidget);
      expect(
        adapter.requests.where((r) => r.path.endsWith('/membership/invite')),
        hasLength(1),
      );
      adapter.inviteFails = false;
      adapter.invitationGate = Completer<void>();
      await tester.enterText(
        find.byType(TextField).last,
        'member@example.invalid',
      );
      await tester.tap(find.widgetWithText(SobranoButton, 'Invite'));
      await tester.pump(const Duration(milliseconds: 100));
      final pendingInvite = find.byWidgetPredicate(
        (w) => w is SobranoButton && w.label == 'Invite',
      );
      expect(tester.widget<SobranoButton>(pendingInvite).loading, isTrue);
      await tester.tap(pendingInvite, warnIfMissed: false);
      expect(
        adapter.requests.where((r) => r.path.endsWith('/membership/invite')),
        hasLength(2),
      );
      adapter.invitationGate!.complete();
      await settle();
      expect(find.byTooltip('Close invitation'), findsNothing);
      final filter = inside(find.byType(DateFilterButton));
      await tester.ensureVisible(filter);
      await tester.pumpAndSettle();
      await tester.tap(filter);
      await settle('date-picker');
      expect(find.text('Select dates'), findsOneWidget);
      await tester.tap(find.byTooltip('Close').last);
      await settle();
      tester
          .widget<DateFilterButton>(filter)
          .onChanged(
            DateTimeRange(
              start: DateTime(2026, 12, 22),
              end: DateTime(2026, 12, 22),
            ),
          );
      await settle();
      expect(tester.widget<DateFilterButton>(filter).value, isNotNull);
      expect(
        adapter.requests.where(
          (r) =>
              r.path == '/meetings/results' &&
              r.queryParameters.containsKey('start_date'),
        ),
        isNotEmpty,
      );
      final recording = find.byKey(
        const ValueKey('workspace-recording-audio-0'),
      );
      await tester.ensureVisible(recording);
      await tester.pumpAndSettle();
      final scroll = tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byKey(
                    const PageStorageKey('workspace-detail-scroll'),
                  ),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position;
      final offset = scroll.pixels;
      await tester.tap(recording);
      await settle();
      expect(find.byType(ResultDetailScreen), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await settle();
      expect(focus, findsOneWidget);
      expect(tester.widget<DateFilterButton>(filter).value, isNotNull);
      expect(scroll.pixels, closeTo(offset, 1));
      await tester.ensureVisible(recording);
      await tester.pumpAndSettle();
      await tester.tap(recording);
      await settle();
      expect(find.byType(ResultDetailScreen), findsOneWidget);
      await tester.dragFrom(const Offset(2, 400), const Offset(350, 0));
      await settle();
      expect(focus, findsOneWidget);
      expect(tester.widget<DateFilterButton>(filter).value, isNotNull);
      // Backend polling refreshes actual R01 status rather than inventing local states.
      adapter.pending = false;
      await tester.pump(const Duration(seconds: 16));
      await tester.pumpAndSettle();
      expect(inside(find.text('Processing')), findsNothing);
      adapter.resultsFail = true;
      tester.widget<DateFilterButton>(filter).onChanged(null);
      await settle();
      expect(
        find.byKey(const ValueKey('workspace-recording-audio-0')),
        findsNothing,
      );
      expect(find.textContaining('Try again'), findsWidgets);
      adapter.resultsFail = false;
      tester
          .widget<DateFilterButton>(filter)
          .onChanged(
            DateTimeRange(
              start: DateTime(2026, 12, 22),
              end: DateTime(2026, 12, 22),
            ),
          );
      await settle();
      expect(
        find.byKey(const ValueKey('workspace-recording-audio-0')),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('Close'));
      await settle();
      expect(
        find.widgetWithText(SobranoCard, 'Sobrano Studio'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(SobranoCard, 'Shared studio'));
      await settle('joined');
      expect(focus, findsOneWidget);
      expect(inside(find.text('Taylor')), findsOneWidget);
      expect(inside(find.byTooltip('Rename workspace')), findsNothing);
      expect(plus, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
