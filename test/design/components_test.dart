import 'package:dict_ai/core/theme/sobrano.dart';
import 'package:dict_ai/core/theme/sobrano_controls.dart';
import 'package:dict_ai/core/theme/sobrano_graphics.dart';
import 'package:dict_ai/features/record/data/dto/upload_options.dart';
import 'package:dict_ai/features/record/presentation/upload_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'preview.dart';

void main() {
  test('One local day includes afternoon and excludes the next midnight', () {
    final day = DateTime(2026, 12, 18);
    final range = DateTimeRange(start: day, end: day);
    expect(includesWorkspaceDate(day, range), isTrue);
    expect(
      includesWorkspaceDate(DateTime(2026, 12, 18, 14, 30).toUtc(), range),
      isTrue,
    );
    expect(includesWorkspaceDate(DateTime(2026, 12, 19), range), isFalse);
    expect(
      includesWorkspaceDate(DateTime(2026, 12, 17, 23, 59), range),
      isFalse,
    );
    expect(includesWorkspaceDate(DateTime(2026, 12, 19), null), isTrue);
  });

  Future<void> mount(
    WidgetTester t, {
    double width = 393,
    double scale = 1,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, 852);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    t.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpWidget(
      const ProviderScope(child: DesignPreview(animate: false)),
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String label) async {
    final finder = find.text(label);
    await t.ensureVisible(finder);
    await t.pumpAndSettle();
    await t.tap(finder);
    await t.pumpAndSettle();
  }

  testWidgets('Card contrast stays constant throughout selection', (t) async {
    await mount(t);
    await tap(t, 'Save to');
    await t.tap(find.text('Weekly planning'));
    await t.pump();
    for (final elapsed in [0, 60, 120]) {
      await t.pump(Duration(milliseconds: elapsed));
      for (final (label, foreground, background) in [
        ('Weekly planning', InkTone.text, InkTone.teal),
        ('Design studio', InkTone.text, InkTone.surface),
      ]) {
        final title = find.text(label);
        expect(t.widget<Text>(title).style!.color, foreground);
        final card = find.ancestor(
          of: title,
          matching: find.byType(SobranoCard),
        );
        expect(
          t.widget<SobranoCard>(card).selected,
          label == 'Weekly planning',
        );
        final material = find
            .descendant(of: card, matching: find.byType(Material))
            .first;
        expect(t.widget<Material>(material).color, background);
      }
    }
    await t.pumpAndSettle();
  });

  testWidgets('Real notifier enforces mixed and explicit language choices', (
    t,
  ) async {
    await mount(t);
    UploadLanguageControls controls() =>
        t.widget(find.byType(UploadLanguageControls));
    await tap(t, 'Russian');
    expect(controls().language, UploadLanguage.ru);
    await tap(t, 'Mixed speech');
    expect(controls().mixed, isTrue);
    expect(controls().language, UploadLanguage.auto);
    expect(
      t
          .widget<TextButton>(find.widgetWithText(TextButton, 'English'))
          .onPressed,
      isNull,
    );
    await tap(t, 'Mixed speech');
    await tap(t, 'English');
    expect(controls().mixed, isFalse);
    expect(controls().language, UploadLanguage.en);
  });

  testWidgets(
    'Cancel leaves the destination intact, confirm and reset are explicit',
    (t) async {
      await mount(t);
      await tap(t, 'Save to');
      await tap(t, 'Weekly planning');
      await t.tap(find.byIcon(Icons.close_rounded));
      await t.pumpAndSettle();
      expect(find.text('Personal'), findsOneWidget);
      await tap(t, 'Save to');
      await tap(t, 'Weekly planning');
      await tap(t, 'Use workspace');
      expect(find.text('Weekly planning'), findsOneWidget);
      await t.fling(find.byType(SobranoNotice), const Offset(0, -150), 800);
      await t.pumpAndSettle();
      expect(find.byType(SobranoNotice), findsNothing);
      await tap(t, 'Save to');
      await tap(t, 'Use personal space');
      expect(find.text('Personal'), findsOneWidget);
    },
  );

  testWidgets('Narrow view with large text, keyboard, search and no matches', (
    t,
  ) async {
    await mount(t, width: 320, scale: 1.75);
    await tap(t, 'Russian');
    await tap(t, 'Save to');
    await t.enterText(find.byType(TextField), 'zzz');
    t.view.viewInsets = const FakeViewPadding(bottom: 295);
    addTearDown(t.view.resetViewInsets);
    await t.pumpAndSettle();
    expect(find.textContaining('No matches'), findsOneWidget);
    await t.scrollUntilVisible(
      find.text('Use workspace'),
      130,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(
      t
          .widget<SobranoButton>(
            find.widgetWithText(SobranoButton, 'Use workspace'),
          )
          .onPressed,
      isNull,
    );
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'Locked controls ignore taps and reduced motion stops the loader',
    (t) async {
      await t.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: Column(
                children: [
                  const SobranoMark(loading: true),
                  const UploadLanguageControls(
                    pilot: true,
                    language: UploadLanguage.en,
                    mixed: false,
                    onLanguage: null,
                    onMixed: null,
                  ),
                  SobranoButton(
                    'Continue',
                    loading: true,
                    onPressed: () => fail('busy tap'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      for (final label in ['Mixed speech', 'Russian', 'English', 'Auto']) {
        expect(
          t
              .widget<TextButton>(find.widgetWithText(TextButton, label))
              .onPressed,
          isNull,
        );
      }
      await t.tap(find.byType(SobranoButton));
      await t.pumpAndSettle();
      expect(t.binding.transientCallbackCount, 0);
    },
  );

  testWidgets('Calendar opens and cancels without changing dates', (t) async {
    await mount(t);
    await tap(t, 'Save to');
    await tap(t, 'All dates');
    expect(find.byType(DateRangePickerDialog), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('All dates'), findsOneWidget);
  });

  testWidgets('Workspaces stays centred after filtering, outside tap cancels', (
    t,
  ) async {
    await mount(t);
    await tap(t, 'Save to');
    final dialog = find.byKey(const ValueKey('focus-dialog'));
    expect(t.getCenter(dialog), const Offset(196.5, 426));
    await t.enterText(find.byType(TextField), 'team');
    await t.pumpAndSettle();
    expect(t.getCenter(dialog), const Offset(196.5, 426));
    await tap(t, 'Product team');
    await t.tapAt(const Offset(15, 100));
    await t.pumpAndSettle();
    expect(find.text('Personal'), findsOneWidget);
    expect(dialog, findsNothing);
  });
  testWidgets('Microphone preview toggles and respects reduced motion', (
    t,
  ) async {
    await mount(t);
    await t.tap(find.byType(FocusMicrophone));
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
    await t.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: FocusMicrophone(active: false, onPressed: _noop),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(t.binding.transientCallbackCount, 0);
  });

  testWidgets('Search persists when applying and clearing dates', (t) async {
    await mount(t);
    await tap(t, 'Save to');
    await t.enterText(find.byType(TextField), 'team');
    await t.pumpAndSettle();
    for (final range in [
      DateTimeRange(start: DateTime(2026, 12, 6), end: DateTime(2026, 12, 6)),
      null,
    ]) {
      t
          .widget<DateFilterButton>(find.byType(DateFilterButton))
          .onChanged(range);
      await t.pumpAndSettle();
      expect(
        t.widget<TextField>(find.byType(TextField)).controller!.text,
        'team',
      );
      expect(find.text('Product team'), findsOneWidget);
      expect(find.text('Design studio'), findsNothing);
    }
  });
  testWidgets('Vertical language marker follows each row', (t) async {
    await mount(t, width: 320, scale: 1.75);
    for (final name in ['Auto', 'Russian', 'English']) {
      await tap(t, name);
      expect(
        t
            .widget<TextButton>(find.widgetWithText(TextButton, name))
            .style!
            .backgroundColor!
            .resolve({}),
        InkTone.mint,
      );
    }
  });
  test('Semantic foregrounds meet contrast on supported surfaces', () {
    double ratio(Color light, Color dark) =>
        (light.computeLuminance() + .05) / (dark.computeLuminance() + .05);
    for (final color in [
      InkTone.primary,
      InkTone.text,
      InkTone.muted,
      InkTone.success,
      InkTone.warning,
      InkTone.error,
    ]) {
      for (final background in [
        InkTone.background,
        InkTone.surface,
        InkTone.elevated,
      ]) {
        expect(ratio(color, background), greaterThanOrEqualTo(4.5));
      }
    }
    expect(ratio(InkTone.mint, InkTone.deep), greaterThanOrEqualTo(4.5));
  });
}

void _noop() {}
