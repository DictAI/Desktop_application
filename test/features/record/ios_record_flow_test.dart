import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:dict_ai/core/theme/app_colors.dart';
import 'package:dict_ai/core/theme/app_theme.dart';
import 'package:dict_ai/core/theme/glass_widgets.dart';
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

  void snapshot(RecordStatus status, {String? error}) =>
      state = RecordState(status: status, anonymous: true, errorMessage: error);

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
    'microphone sweeps, morphs, and freezes with pause or reduced motion',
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

      int bubbleRadius(Uint8List frame, double angle) {
        for (var radius = 110; radius >= 80; radius--) {
          final x = (120 + radius * math.cos(angle)).round();
          final y = (120 + radius * math.sin(angle)).round();
          if (frame[(y * 240 + x) * 4 + 3] >= 250) return radius;
        }
        throw StateError('Missing bubble edge');
      }

      await show(RecordStatus.idle);
      final context = tester.element(find.byType(RecordButton));
      expect(Theme.of(context).textTheme.bodyMedium!.fontFamily, 'Manrope');
      expect(Theme.of(context).textTheme.labelLarge!.fontFamily, 'Manrope');
      final idle = await pixels();
      await tester.pump(const Duration(milliseconds: 2730));
      final sweeping = await pixels();
      expect(listEquals(idle, sweeping), isFalse);
      await tester.pump(const Duration(milliseconds: 70));
      final nextTurn = await pixels();
      // The arc is back at the top, but the palette moved within it.
      const rimGreen = (26 * 240 + 120) * 4 + 1;
      expect((idle[rimGreen] - nextTurn[rimGreen]).abs(), greaterThan(25));
      expect(listEquals(sweeping, nextTurn), isFalse);
      await tester.pump(const Duration(milliseconds: 150));
      expect(listEquals(nextTurn, await pixels()), isFalse);

      await show(RecordStatus.recording);
      await tester.pump(const Duration(milliseconds: 260));
      final transitioning = await pixels();
      await tester.pump(const Duration(milliseconds: 320));
      final recording = await pixels();
      expect(listEquals(sweeping, transitioning), isFalse);
      expect(listEquals(transitioning, recording), isFalse);
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 650));
      final nextShape = await pixels();
      var largestChange = 0;
      for (var i = 0; i < 16; i++) {
        final angle = i * math.pi / 8;
        final firstRadius = bubbleRadius(recording, angle);
        final nextRadius = bubbleRadius(nextShape, angle);
        expect(firstRadius, inInclusiveRange(84, 103));
        expect(nextRadius, inInclusiveRange(84, 103));
        largestChange = math.max(
          largestChange,
          (firstRadius - nextRadius).abs(),
        );
      }
      expect(largestChange, greaterThan(3));

      await show(RecordStatus.paused);
      final paused = await pixels();
      await tester.pump(const Duration(milliseconds: 900));
      expect(listEquals(paused, await pixels()), isTrue);
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);

      await show(RecordStatus.recording, reduceMotion: true);
      final reduced = await pixels();
      await tester.pump(const Duration(milliseconds: 900));
      expect(listEquals(reduced, await pixels()), isTrue);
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
        expect(find.text('No workspace'), findsOneWidget);
        final toggle = find.byKey(const Key('anonymous-recording-toggle'));
        final track = find.descendant(
          of: toggle,
          matching: find.byWidgetPredicate(
            (widget) => widget is GlassSurface && widget.height == 28,
          ),
        );
        expect(tester.widget<GlassSurface>(track).highlight, isNull);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(record.state.anonymous, isTrue);
        expect(tester.widget<GlassSurface>(track).highlight, AppColors.success);
        expect(
          find.descendant(
            of: toggle,
            matching: find.byIcon(Icons.check_rounded),
          ),
          findsNothing,
        );
        await tester.ensureVisible(find.text('Upload Audio'));
        await tester.pumpAndSettle();
        expect(find.text('Mixed speech'), findsOneWidget);
        expect(
          tester
              .getSize(find.widgetWithText(TextButton, 'Upload Audio'))
              .height,
          greaterThanOrEqualTo(48),
        );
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

  testWidgets('language options expand inline and update the chosen option', (
    tester,
  ) async {
    await mount(tester);
    final selector = find.text('Language: Auto');
    final mixed = find.text('Mixed speech');
    await tester.ensureVisible(mixed);
    final before = tester.getTopLeft(mixed).dy;
    await tester.tap(selector);
    await tester.pumpAndSettle();
    final english = find.text('Language: English');
    expect(english, findsOneWidget);
    expect(tester.getTopLeft(mixed).dy, greaterThan(before));
    expect(
      tester.getBottomLeft(english).dy,
      lessThan(tester.getTopLeft(mixed).dy),
    );
    await tester.ensureVisible(english);
    await tester.tap(english);
    await tester.pumpAndSettle();
    expect(find.text('Language: Russian'), findsNothing);
    expect(find.text('Language: English'), findsOneWidget);
    await tester.ensureVisible(mixed);
    await tester.tap(mixed);
    await tester.pumpAndSettle();
    expect(find.text('Language: Auto'), findsOneWidget);
  });

  testWidgets(
    'elapsed active time pauses for interrupted capture and resumes',
    (tester) async {
      final record = await mount(tester);
      final statusY = tester.getTopLeft(find.text('Ready to Record')).dy;
      record.snapshot(RecordStatus.starting);
      await tester.pump();
      record.snapshot(RecordStatus.recording);
      await tester.pump();
      final timer = find.byKey(const Key('record-elapsed'));
      expect(timer, findsOneWidget);
      expect(tester.getTopLeft(find.text('Recording...')).dy, statusY);
      expect(tester.getBottomLeft(timer).dy, lessThan(statusY));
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
      expect(tester.getTopLeft(find.text('Paused')).dy, statusY);
      final pausedHint = find.text(
        'Resume recording or send it for processing',
      );
      final send = find.byKey(const Key('send-paused-recording'));
      final discard = find.byKey(const Key('discard-paused-recording'));
      expect(
        tester.getTopLeft(send).dy,
        greaterThan(tester.getBottomLeft(pausedHint).dy),
      );
      expect(
        tester.getTopLeft(discard).dy,
        greaterThan(tester.getBottomLeft(pausedHint).dy),
      );
      expect(find.byTooltip('Delete recording'), findsNothing);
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
                onPressed: () => showDialog<bool>(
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
      await tester.ensureVisible(find.text('Resume recording'));
      await tester.tap(find.text('Resume recording'));
      await tester.pumpAndSettle();
      expect(find.byType(FinishRecordingDialog), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
