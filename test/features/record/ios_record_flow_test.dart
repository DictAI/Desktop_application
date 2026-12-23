import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:dict_ai/core/theme/app_theme.dart';

import 'package:dict_ai/features/record/data/dto/upload_options.dart';
import 'package:dict_ai/features/record/presentation/finish_recording_dialog.dart';
import 'package:dict_ai/features/record/presentation/record_button.dart';
import 'package:dict_ai/features/record/presentation/record_notifier.dart';
import 'package:dict_ai/features/record/presentation/record_screen.dart';
import 'package:dict_ai/shared/providers/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';

class _Record extends RecordNotifier {
  _Record()
    : super(
        captureFactory: (_) =>
            throw StateError('No native capture in UI tests'),
        session: () async => throw StateError('No uploads in layout tests'),
      );

  var refreshes = 0;

  void snapshot(RecordStatus status, {String? error}) => state = state.copyWith(
    status: status,
    errorMessage: error,
    clearError: error == null,
  );

  @override
  bool get supportsPause => true;

  @override
  Future<void> refreshDevices() async {
    refreshes++;
  }

  @override
  Future<void> togglePause() async => snapshot(
    state.status == RecordStatus.paused
        ? RecordStatus.recording
        : RecordStatus.paused,
  );
}

void main() {
  setUp(resetStorageFakes);

  Future<_Record> mount(
    WidgetTester tester, {
    Size size = const Size(375, 812),
    double textScale = 1,
    TargetPlatform platform = TargetPlatform.iOS,
  }) async {
    reduceDecorativeMotion(tester);
    await tester.binding.setSurfaceSize(size);
    final record = _Record();
    final adapter = ScriptedAdapter()
      ..enqueue(200, {
        'data': [],
        'pagination': {'page': 1, 'limit': 20, 'total': 0, 'total_pages': 0},
      });
    final dio = Dio(BaseOptions(baseUrl: 'https://fixture.invalid'))
      ..httpClientAdapter = adapter;
    final container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(dio),
        recordNotifierProvider.overrideWith((_) => record),
      ],
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      dio.close(force: true);
      await tester.binding.setSurfaceSize(null);
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.dark.copyWith(platform: platform),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              padding: const EdgeInsets.only(top: 47, bottom: 34),
              viewPadding: const EdgeInsets.only(top: 47, bottom: 34),
            ),
            child: child!,
          ),
          home: const Scaffold(body: SafeArea(child: RecordScreen())),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return record;
  }

  testWidgets(
    'idle, loop boundaries, phase interruption, and reduced motion render continuously',
    (tester) async {
      Future<void> show(RecordStatus status, {bool reduceMotion = false}) =>
          tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.dark.copyWith(platform: TargetPlatform.iOS),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(disableAnimations: reduceMotion),
                child: child!,
              ),
              home: Scaffold(
                body: Center(
                  child: RecordButton(status: status, onTap: () {}),
                ),
              ),
            ),
          );

      final boundary = find.byWidgetPredicate(
        (widget) =>
            widget is RepaintBoundary &&
            widget.child?.key == const ValueKey('record-button-surface'),
      );
      Future<Uint8List> pixels() async {
        final result = await tester.runAsync(() async {
          final render = tester.renderObject<RenderRepaintBoundary>(boundary);
          final image = await render.toImage();
          final rgba = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          image.dispose();
          return rgba!.buffer.asUint8List();
        });
        return result!;
      }

      int pixelDelta(Uint8List a, Uint8List b) {
        var difference = 0;
        for (var i = 0; i < a.length; i++) {
          difference += (a[i] - b[i]).abs();
        }
        return difference;
      }

      List<int> pixel(Uint8List frame, int dx, int dy) {
        final size = math.sqrt(frame.length ~/ 4).round();
        final center = size ~/ 2;
        final index = ((center + dy) * size + center + dx) * 4;
        return frame.sublist(index, index + 4);
      }

      final surface = find.byKey(const ValueKey('record-button-surface'));
      await show(RecordStatus.idle);
      final center = tester.getCenter(surface);
      final idle = await pixels();
      expect(pixel(idle, 94, 0).last, 255);
      expect(pixel(idle, 98, 0).last, 0);
      await tester.pump(const Duration(milliseconds: 5400));
      expect(await pixels(), orderedEquals(idle));

      await show(RecordStatus.recording);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 260));
      final wave = await pixels();
      expect(pixel(wave, 26, 0), orderedEquals(pixel(idle, 26, 0)));
      expect(pixel(wave, 45, 0)[1], greaterThan(pixel(idle, 45, 0)[1]));
      await tester.pump(const Duration(milliseconds: 240));
      final outside = await pixels();
      expect(pixel(outside, 110, 0).last, greaterThan(0));
      await tester.pump(const Duration(milliseconds: 180));
      final live = await pixels();
      expect(pixel(live, 110, 0).last, 0);
      for (var cycle = 0; cycle < 2; cycle++) {
        await tester.pump(const Duration(milliseconds: 2700));
        expect(pixelDelta(live, await pixels()), greaterThan(100000));
        await tester.pump(const Duration(milliseconds: 2700));
        expect(pixelDelta(live, await pixels()), lessThan(2000));
      }

      Uint8List? previousGather, previousPause;
      for (final offset in [100, 1460]) {
        await tester.pump(Duration(milliseconds: offset));
        final beforePause = await pixels();
        await show(RecordStatus.paused);
        expect(await pixels(), orderedEquals(beforePause));
        await tester.pump(const Duration(milliseconds: 280));
        final gathering = await pixels();
        expect(pixelDelta(gathering, beforePause), greaterThan(100000));
        if (previousGather != null) {
          expect(pixelDelta(gathering, previousGather), greaterThan(100000));
        }
        previousGather = gathering;
        await tester.pump(const Duration(milliseconds: 280));
        final paused = await pixels();
        if (previousPause != null) expect(paused, orderedEquals(previousPause));
        previousPause = paused;
        expect(tester.getCenter(surface), center);
        await tester.pump(const Duration(milliseconds: 350));
        expect(await pixels(), orderedEquals(paused));
        await show(RecordStatus.recording);
        expect(await pixels(), orderedEquals(paused));
        await tester.pump(const Duration(milliseconds: 290));
        final resuming = await pixels();
        expect(pixel(resuming, 110, 0).last, 0);
        expect(pixelDelta(paused, resuming), greaterThan(100000));
        await show(RecordStatus.paused);
        expect(await pixels(), orderedEquals(resuming));
        await tester.pump(const Duration(milliseconds: 560));
        expect(await pixels(), orderedEquals(paused));
        await show(RecordStatus.recording);
        await tester.pump(const Duration(milliseconds: 580));
      }

      await show(RecordStatus.paused);
      await tester.pump(const Duration(milliseconds: 580));
      await show(RecordStatus.idle);
      await tester.pump(const Duration(milliseconds: 180));
      final returning = await pixels();
      expect(pixel(returning, 110, 0).last, 0);
      expect(pixel(returning, 51, 0), orderedEquals(pixel(idle, 51, 0)));
      await tester.pump(const Duration(milliseconds: 480));
      expect(await pixels(), orderedEquals(idle));

      await show(RecordStatus.recording, reduceMotion: true);
      final reduced = await pixels();
      await tester.pump(const Duration(milliseconds: 900));
      expect(await pixels(), orderedEquals(reduced));
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    },
  );

  for (final width in [320.0, 375.0, 430.0]) {
    for (final textScale in [1.0, 2.0]) {
      testWidgets('iOS Record fits width $width at text scale $textScale', (
        tester,
      ) async {
        final record = await mount(
          tester,
          size: Size(width, 812),
          textScale: textScale,
        );
        expect(record.refreshes, 0);
        expect(find.text('INPUT DEVICE'), findsNothing);
        expect(find.text('Also capture system audio'), findsNothing);
        expect(
          find.text('BlackHole detected — system audio will be captured'),
          findsNothing,
        );
        expect(find.text('No workspace'), findsNothing);
        expect(record.state.anonymous, isTrue);
        expect(find.text('Personal'), findsOneWidget);
        expect(find.text('Save to'), findsOneWidget);
        expect(
          tester
              .getSize(find.widgetWithText(OutlinedButton, 'Personal'))
              .height,
          closeTo(tester.getSize(find.byTooltip('Create workspace')).height, 1),
        );
        await tester.ensureVisible(find.text('Upload Audio'));
        await tester.pumpAndSettle();
        expect(find.text('Mixed'), findsOneWidget);
        final upload = find.widgetWithText(TextButton, 'Upload Audio');
        expect(tester.getSize(upload).height, greaterThanOrEqualTo(48));
        final style = tester.widget<TextButton>(upload).style!;
        expect(style.backgroundColor!.resolve({}), Colors.white);
        expect(style.foregroundColor!.resolve({}), Colors.black);
        expect(style.shape!.resolve({}), isA<StadiumBorder>());
        expect(
          style.overlayColor!.resolve({WidgetState.pressed}),
          Colors.transparent,
        );
        expect(style.splashFactory, NoSplash.splashFactory);
        expect(
          tester.getRect(find.text('or')).right,
          lessThanOrEqualTo(tester.getRect(upload).left),
        );
        if (textScale == 1) {
          expect(
            tester.getRect(find.text('Speech language')).top -
                tester.getRect(upload).bottom,
            greaterThanOrEqualTo(30),
          );
        }
        await tester.ensureVisible(find.text('Save to'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('landscape keeps file import reachable with large text', (
    tester,
  ) async {
    final record = await mount(
      tester,
      size: const Size(812, 375),
      textScale: 2,
    );
    record.setAnonymous(true);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Upload Audio'));
    await tester.pumpAndSettle();
    final rect = tester.getRect(find.text('Upload Audio'));
    expect(rect.bottom, lessThanOrEqualTo(375 - 34));
    expect(tester.takeException(), isNull);
  });

  testWidgets('record action has an accessible name and large tap target', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final record = await mount(tester);
    record.setAnonymous(true);
    await tester.pumpAndSettle();
    final action = find.bySemanticsLabel('Start recording');
    expect(action, findsOneWidget);
    expect(
      tester
          .getSemantics(action)
          .getSemanticsData()
          .hasAction(SemanticsAction.tap),
      isTrue,
    );
    expect(tester.getSize(action).shortestSide, greaterThanOrEqualTo(48));
    handle.dispose();
  });

  testWidgets('four exclusive modes retain Auto and Mixed wire semantics', (
    tester,
  ) async {
    final record = await mount(tester);
    final dot = find.byKey(const ValueKey('speech-mode-dot'));
    final centers = <double>[];
    for (final (label, language, mixed) in [
      ('Auto', UploadLanguage.auto, false),
      ('Ru', UploadLanguage.ru, false),
      ('En', UploadLanguage.en, false),
      ('Mixed', UploadLanguage.auto, true),
      ('Auto', UploadLanguage.auto, false),
    ]) {
      final choice = find.text(label);
      await tester.ensureVisible(choice);
      await tester.tap(choice);
      await tester.pumpAndSettle();
      expect(record.state.language, language);
      expect(record.state.mixed, mixed);
      expect(tester.getCenter(dot).dx, closeTo(tester.getCenter(choice).dx, 3));
      centers.add(tester.getCenter(dot).dx);
      expect(find.text('Mixed speech'), findsNothing);
    }
    expect(centers[0], lessThan(centers[1]));
    expect(centers[1], lessThan(centers[2]));
    expect(centers[2], lessThan(centers[3]));
    expect(centers[0], centers[4]);
  });

  testWidgets(
    'elapsed active time pauses for interrupted capture and resumes',
    (tester) async {
      final record = await mount(tester);
      expect(find.text('New recording'), findsOneWidget);
      record.snapshot(RecordStatus.starting);
      await tester.pump();
      record.snapshot(RecordStatus.recording);
      await tester.pump();
      final timer = find.byKey(const Key('record-elapsed'));
      expect(timer, findsOneWidget);
      final timerY = tester.getTopLeft(timer).dy;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1100)),
      );
      await tester.pump(const Duration(seconds: 1));
      final elapsed = tester
          .widget<Text>(find.byKey(const Key('record-elapsed')))
          .data;
      expect(elapsed, isNot('00:00'));
      record.snapshot(
        RecordStatus.paused,
        error: 'Запись прервана. Продолжите вручную.',
      );
      await tester.pump();
      expect(tester.getTopLeft(timer).dy, timerY);
      expect(find.text('Paused'), findsOneWidget);
      expect(find.text('Speech language'), findsNothing);
      expect(find.bySemanticsLabel('Stop recording'), findsOneWidget);
      expect(find.text('Send'), findsNothing);
      expect(find.bySemanticsLabel('Resume recording'), findsOneWidget);
      final pausedElapsed = tester
          .widget<Text>(find.byKey(const Key('record-elapsed')))
          .data;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1100)),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(
        tester.widget<Text>(find.byKey(const Key('record-elapsed'))).data,
        pausedElapsed,
      );
      await tester.tap(find.bySemanticsLabel('Resume recording'));
      await tester.pump();
      expect(record.state.status, RecordStatus.recording);
      record.snapshot(RecordStatus.error, error: 'Микрофон недоступен');
      await tester.pump();
      expect(find.byKey(const Key('record-elapsed')), findsNothing);
      await tester.ensureVisible(find.text('Микрофон недоступен'));
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('desktop preserves device and system capture controls', (
    tester,
  ) async {
    final record = await mount(
      tester,
      size: const Size(1280, 1000),
      platform: TargetPlatform.macOS,
    );
    expect(record.refreshes, 1);
    expect(find.text('INPUT DEVICE'), findsOneWidget);
    expect(find.text('Also capture system audio'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'finish confirmation actions fit narrow landscape and large text',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 375));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark.copyWith(platform: TargetPlatform.iOS),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showDialog<FinishRecordingAction>(
                  context: context,
                  builder: (_) => const FinishRecordingDialog(),
                ),
                child: const Text('Stop'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Stop'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Delete'));
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.byType(FinishRecordingDialog), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
