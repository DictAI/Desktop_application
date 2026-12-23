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
import 'package:dict_ai/features/results/presentation/recording_card.dart';
import 'package:dict_ai/features/results/presentation/results_notifier.dart';
import 'package:dict_ai/features/results/presentation/results_screen.dart';
import 'package:dict_ai/core/theme/glass_widgets.dart';
import 'package:dict_ai/core/theme/sobrano.dart';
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
  final deleted = <String>{};
  final renamed = <String, String>{};
  final names = [
    'Design team',
    'Product research',
    'Engineering',
    'Marketing',
    'Studio',
    'Operations',
    'Long workspace name for the team meetings',
  ];
  String spaceId(int i) =>
      i == 0 ? ws : '22222222-2222-4222-8222-22222222222${i + 2}';

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async {
    requests.add(o);
    if (o.method == 'DELETE' && o.path.startsWith('/meetings/results/')) {
      deleted.add(o.path.split('/').last);
      return ScriptedAdapter.reply(204, null);
    }
    if (o.method == 'PATCH' || o.method == 'PUT') {
      renamed[o.path.split('/').last] = (o.data as Map)['title'] as String;
      return ScriptedAdapter.reply(204, null);
    }
    final filter = o.queryParameters['workspace_id'];
    final rows = [
      for (var i = 0; i < 16; i++)
        if (!deleted.contains('audio-$i') &&
            (filter == null ||
                filter == (i % 5 == 3 ? 'personal' : spaceId(i % 3))))
          {
            'result_id': 'job-$i',
            'audio_id': 'audio-$i',
            'title': renamed['audio-$i'] ?? 'Meeting $i',
            'workspace_id': i % 5 == 3 ? '' : spaceId(i % 3),
            'workspace_name': i % 5 == 3 ? '' : names[i % 3],
            'upload_user_id': owner,
            'summary_url': '',
            'transcript_url': '',
            'status': ['done', 'failed', 'pending'][i % 3],
            'created_at':
                '2026-12-${(22 - i).toString().padLeft(2, '0')}T12:00:00Z',
          },
    ];
    return ScriptedAdapter.reply(200, switch (o.path) {
      '/auth/me' => {
        'user_id': owner,
        'display_name': 'Alex Morgan',
        'email': 'alex@example.invalid',
      },
      '/workspaces/' => {
        'data': [
          for (final (i, name) in names.indexed)
            {
              'workspace_id': spaceId(i),
              'owner_user_id': owner,
              'name': name,
              'contact_count': 3,
              'contact_initials': ['A', 'M', 'L'],
              'created_at': '2026-12-01T10:00:00Z',
            },
        ],
        'pagination': {
          'page': 1,
          'limit': 20,
          'total': names.length,
          'total_pages': 1,
        },
      },
      '/workspaces/membership/inbox' => [],
      '/meetings/results' => {
        'data': rows,
        'pagination': {
          'page': 1,
          'limit': 20,
          'total': rows.length,
          'total_pages': 1,
        },
      },
      final p when p.endsWith('/speech-status') || p.endsWith('/structured') =>
        {
          'job_id': o.queryParameters['job_id'] ?? 'job-0',
          'processing_version': 'fixture',
          'workspace_id': ws,
          'job_status':
              (int.tryParse(
                            (o.queryParameters['job_id'] as String? ?? 'job-0')
                                .split('-')
                                .last,
                          ) ??
                          0) %
                      3 ==
                  2
              ? 'running'
              : 'failed',
          'transcript_status':
              (int.tryParse(
                            (o.queryParameters['job_id'] as String? ?? 'job-0')
                                .split('-')
                                .last,
                          ) ??
                          0) %
                      3 ==
                  2
              ? 'pending'
              : 'failed',
          'summary_status': 'pending',
          'summary_error': null,
        },
      _ => throw StateError('Unexpected ${o.method} ${o.path}'),
    });
  }
}

void main() {
  setUp(resetStorageFakes);
  testWidgets('Results shared picker, filters, swipes and retained navigation', (
    tester,
  ) async {
    reduceDecorativeMotion(tester);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await tester.binding.setSurfaceSize(const Size(390, 844));
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
    tester.view.viewPadding = tester.view.padding;
    final output = Platform.environment['RESULTS_CAPTURE'];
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
    await tester.runAsync(() async {
      final session = await container.read(batchSessionProvider.future);
      final done = Completer<void>();
      final sub = container.listen(resultsNotifierProvider(session), (
        _,
        value,
      ) {
        if (!value.page.isLoading &&
            !value.uploads.isLoading &&
            !done.isCompleted)
          done.complete();
      }, fireImmediately: true);
      await done.future.timeout(const Duration(seconds: 5));
      sub.close();
    });
    final router = container.read(routerProvider)..go('/results');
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
    var frame = 0;
    Future<void> save(String name) async {
      if (output == null) return;
      await tester.runAsync(() async {
        final image =
            await (boundary.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: 2);
        final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        File('$output/$name.png').writeAsBytesSync(data.buffer.asUint8List());
        image.dispose();
      });
    }

    Future<void> settle([String? name]) async {
      if (output != null) {
        for (var i = 0; i < 9; i++) {
          await tester.pump(const Duration(milliseconds: 42));
          await save('frame-${(frame++).toString().padLeft(4, '0')}');
        }
      }
      await tester.pumpAndSettle();
      if (name != null) {
        await save(name);
      }
    }

    final session = container.read(batchSessionProvider).asData!.value;
    final notifier = container.read(resultsNotifierProvider(session).notifier);
    final provider = resultsNotifierProvider(session);
    final results = find.byType(ResultsScreen);
    final resultsHeading = find.descendant(
      of: results,
      matching: find.text('Results'),
    );
    final filter = find.descendant(
      of: results,
      matching: find.widgetWithText(TextButton, 'Filter'),
    );
    final date = find.byType(DateFilterButton);
    final pickerList = find.byKey(const ValueKey('workspace-picker-list'));
    final modal = find.byKey(const ValueKey('focus-dialog'));
    final apply = find.widgetWithText(SobranoButton, 'Filter');
    final reset = find.widgetWithText(SobranoButton, 'Reset');
    final search = find.descendant(of: modal, matching: find.byType(TextField));
    final scroll = find.byKey(const PageStorageKey('results-list'));
    Finder item(int i) => find.byKey(ValueKey('result-recording-audio-$i'));
    expect(find.text('Dec 22, 2026'), findsOneWidget);
    expect(find.text('Ready'), findsWidgets);
    expect(find.text('Failed'), findsWidgets);
    expect(find.text('Processing'), findsWidgets);
    expect(find.text('Personal workspace'), findsWidgets);
    expect(
      tester.widget<Text>(resultsHeading).style,
      SobranoType.recordingHeading,
    );
    await settle('Sobrano_Results');

    final header = tester.getTopLeft(resultsHeading);
    final filters = tester.getTopLeft(date);
    await tester.drag(scroll, const Offset(0, -490));
    await settle();
    expect(tester.getTopLeft(resultsHeading), header);
    expect(tester.getTopLeft(date), filters);
    tester
        .state<ScrollableState>(
          find.descendant(of: scroll, matching: find.byType(Scrollable)).first,
        )
        .position
        .jumpTo(0);
    await settle();
    await tester.tap(filter);
    await settle('Sobrano_Workspace_Filter');
    expect(find.text('Workspace filter'), findsOneWidget);
    final initialHeight = tester.getSize(modal).height;
    final buttonY = tester.getCenter(reset).dy;
    await tester.drag(pickerList, const Offset(0, -230));
    await settle();
    expect(tester.getCenter(reset).dy, buttonY);
    await tester.enterText(search, 'no such workspace');
    await settle();
    expect(tester.getSize(modal).height, initialHeight);
    expect(find.text('No matches'), findsOneWidget);
    expect(tester.getCenter(reset).dy, buttonY);
    await tester.enterText(search, 'design');
    await settle();
    await tester.tap(
      find.descendant(of: modal, matching: find.text('Design team')),
    );
    await settle('Sobrano_Filter_Selected');
    expect(container.read(provider).workspace, '');
    await tester.tap(apply);
    await settle();
    expect(container.read(provider).workspace, ws);
    await tester.runAsync(
      () => notifier.setDates((
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 22),
      )),
    );
    await settle();
    await tester.tap(filter);
    await settle();
    final selected = find.widgetWithText(CatalogCard, 'Design team');
    expect(tester.widget<CatalogCard>(selected).selected, true);
    await tester.tap(find.widgetWithText(CatalogCard, 'Product research'));
    await settle();
    await tester.tapAt(const Offset(2, 2));
    await settle();
    expect(container.read(provider).workspace, ws);
    await tester.tap(filter);
    await settle();
    await tester.tap(reset);
    await settle();
    expect(container.read(provider).workspace, '');
    expect(container.read(provider).dates, isNotNull);
    expect(
      adapter.requests
          .where((r) => r.path == '/meetings/results')
          .last
          .queryParameters
          .containsKey('start_date'),
      true,
    );
    expect(
      adapter.requests
          .where((r) => r.path == '/meetings/results')
          .last
          .queryParameters
          .containsKey('workspace_id'),
      false,
    );
    expect(find.byTooltip('Delete recording'), findsNothing);
    await tester.ensureVisible(item(0));
    Future<void> partial(Finder f, double distance) async {
      final g = await tester.startGesture(tester.getCenter(f));
      await g.moveBy(Offset(distance, 0));
      await tester.pump(const Duration(milliseconds: 260));
      await g.up();
      await settle();
    }

    await partial(item(0), -62);
    expect(find.byTooltip('Delete recording'), findsOneWidget);
    await save('Sobrano_Recording_Swipe');
    await partial(item(1), 62);
    expect(find.byTooltip('Delete recording'), findsNothing);
    expect(find.byTooltip('Rename recording'), findsOneWidget);
    await tester.tap(find.byTooltip('Rename recording'));
    await settle();
    expect(find.text('Rename recording'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle();
    await tester.drag(item(0), const Offset(-240, 0));
    await settle();
    expect(find.text('Delete recording?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle();
    expect(adapter.deleted, isEmpty);
    // Back button and iOS edge gesture must restore the same Results scroll.
    await tester.drag(scroll, const Offset(0, -330));
    await settle();
    ScrollPosition currentPosition() => tester
        .state<ScrollableState>(
          find.descendant(of: scroll, matching: find.byType(Scrollable)).first,
        )
        .position;
    final offset = currentPosition().pixels;
    final visible = find.byType(RecordingCard).hitTestable().first;
    await tester.tap(visible);
    await settle();
    expect(find.byType(ResultDetailScreen), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await settle();
    expect(currentPosition().pixels, closeTo(offset, 1));
    await tester.tap(find.byType(RecordingCard).hitTestable().first);
    await settle();
    await tester.dragFrom(const Offset(1, 400), const Offset(355, 0));
    await settle();
    expect(find.byType(ResultDetailScreen), findsNothing);
    expect(currentPosition().pixels, closeTo(offset, 1));
    expect(container.read(provider).dates, isNotNull);

    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    router.go('/record');
    await settle();
    await tester.tap(find.text('Personal'));
    await settle('Sobrano_Record_Workspace_Picker');
    expect(find.text('Use workspace'), findsOneWidget);
    expect(find.text('Use personal space'), findsOneWidget);
    final height = tester.getSize(modal).height;
    final bottom = tester.getCenter(find.text('Use personal space'));
    await tester.drag(pickerList, const Offset(0, -280));
    await settle();
    expect(tester.getCenter(find.text('Use personal space')), bottom);
    await tester.enterText(search, 'not found');
    await settle();
    expect(tester.getSize(modal).height, height);
    expect(tester.getCenter(find.text('Use personal space')), bottom);
    tester.view.viewInsets = const FakeViewPadding(bottom: 310);
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(find.text('Use personal space')).dy,
      lessThan(844 - 310),
    );
    expect(
      tester.getBottomLeft(find.text('Use workspace')).dy,
      lessThan(844 - 310),
    );
    expect(tester.takeException(), isNull);
    tester.view.viewInsets = const FakeViewPadding();
    await tester.pumpAndSettle();
    expect(tester.getSize(modal).height, height);
    await tester.tap(find.byTooltip('Close').last);
    await settle();
    router.go('/results');
    await settle();
    expect(tester.getTopLeft(resultsHeading), header);
    expect(currentPosition().pixels, closeTo(offset, 1));
    // Actual existing rename and delete flows must still reach the server.
    currentPosition().jumpTo(0);
    await tester.pumpAndSettle();
    await tester.drag(item(0), const Offset(240, 0));
    await tester.pumpAndSettle();
    expect(find.text('Rename recording'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).last, 'Renamed meeting');
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Save'));
      await Future<void>.delayed(const Duration(milliseconds: 80));
    });
    await tester.pumpAndSettle();
    expect(adapter.renamed['audio-0'], 'Renamed meeting');
    await tester.drag(item(0), const Offset(-240, 0));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Delete result'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(adapter.deleted, contains('audio-0'));
    expect(item(0), findsNothing);
    expect(item(1), findsOneWidget);
    await tester.tap(filter);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      container.read(sessionNotifierProvider).invalidate();
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(find.text('Workspace filter'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
