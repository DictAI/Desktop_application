import 'package:dict_ai/features/results/presentation/result_detail_notifier.dart';
import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:dict_ai/app.dart';
import 'package:dict_ai/core/config/app_config.dart';
import 'package:dict_ai/core/router/app_router.dart';
import 'package:dict_ai/core/storage/ios_file_policy.dart';
import 'package:dict_ai/core/storage/secure_storage.dart';
import 'package:dict_ai/features/record/presentation/record_notifier.dart';
import 'package:dict_ai/features/results/data/ios_document_export.dart';
import 'package:dict_ai/features/results/presentation/audio_player.dart';
import 'package:dict_ai/features/results/presentation/result_detail_screen.dart';
import 'package:dict_ai/shared/providers/providers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';
import '../../support/result_redesign_fixture.dart';

class _ProbePlayer implements AudioPlayer {
  final positions = StreamController<Duration>.broadcast(sync: true);
  final events = StreamController<AudioEvent>.broadcast(sync: true);
  final seeks = <Duration>[];
  bool disposed = false;
  @override
  PlayerState get state =>
      disposed ? PlayerState.disposed : PlayerState.stopped;
  @override
  Stream<Duration> get onDurationChanged => const Stream.empty();
  @override
  Stream<Duration> get onPositionChanged => positions.stream;
  @override
  Stream<void> get onPlayerComplete => const Stream.empty();
  @override
  Stream<AudioEvent> get eventStream => events.stream;
  @override
  Future<void> setAudioContext(AudioContext context) async {}
  @override
  Future<void> setReleaseMode(ReleaseMode mode) async {}
  @override
  Future<void> setSourceDeviceFile(String path, {String? mimeType}) async {
    expect(File(path).existsSync(), isTrue);
  }

  @override
  Future<Duration?> getDuration() async => const Duration(seconds: 95);
  @override
  Future<void> resume() async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> seek(Duration position) async {
    seeks.add(position);
    positions.add(position);
  }

  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {
    disposed = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ProbeSheet implements IosShareSheet {
  final files = <String, List<int>>{};
  @override
  Future<IosShareOutcome> present({
    required String id,
    required File file,
    required String contentType,
    VoidCallback? onPresented,
  }) async {
    files[file.uri.pathSegments.last] = file.readAsBytesSync();
    onPresented?.call();
    return IosShareOutcome.completed;
  }

  @override
  Future<void> cancel(String id) async {}
}

void main() {
  setUp(resetStorageFakes);
  testWidgets(
    'result playback, interactive panes, scopes, genuine members, reload and text/audio export',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await tester.binding.setSurfaceSize(const Size(390, 844));
      reduceDecorativeMotion(tester);
      final directory = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('sobrano-result-widget-'),
      ))!;
      final store = const SecureStorage();
      await store.saveToken(resultFixtureToken());
      final transport = ResultRedesignTransport();
      final native = _ProbePlayer();
      final sheet = _ProbeSheet();
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWithValue(
            AppConfig.parse(apiBaseUrl: 'https://fixture.invalid'),
          ),
          secureStorageProvider.overrideWithValue(store),
          iosFilePolicyProvider.overrideWithValue(
            const IosFilePolicy(enabled: false),
          ),
          batchApplicationSupportDirectoryProvider.overrideWithValue(
            () async => directory,
          ),
          resultTemporaryDirectoryProvider.overrideWithValue(
            () async => directory,
          ),
          iosPlaybackCoordinatorProvider.overrideWithValue(null),
          iosShareSheetProvider.overrideWithValue(sheet),
          recordNotifierProvider.overrideWith(
            (_) => RecordNotifier(
              captureFactory: (_) => throw StateError('No capture'),
              session: () async => throw StateError('No uploads'),
            ),
          ),
          resultAudioControllerProvider.overrideWith(
            (ref, key) => ResultAudioController(
              cache: ref.watch(originalAudioCacheProvider(key.session)),
              audioId: key.audioId,
              jobId: key.jobId,
              isCurrentSession: () => key.session.isCurrent,
              playerFactory: () => native,
            ),
          ),
        ],
      );
      final dio = container.read(dioProvider)..httpClientAdapter = transport;
      final router = container.read(routerProvider)
        ..go(resultDetailLocation(resultAudio, jobId: resultJob));
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        router.dispose();
        container.dispose();
        dio.close(force: true);
        await tester.runAsync(() async {
          await native.positions.close();
          await native.events.close();
          if (directory.existsSync()) await directory.delete(recursive: true);
        });
        debugDefaultTargetPlatformOverride = null;
        await tester.binding.setSurfaceSize(null);
      });
      Future<void> settleIo() async {
        for (var i = 0; i < 8; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();
      }

      final preloaded = await tester.runAsync(() async {
        final session = await container.read(batchSessionProvider.future);
        final audioKey = (
          session: session,
          audioId: resultAudio,
          jobId: resultJob,
        );
        final audioSubscription = container.listen(
          resultAudioControllerProvider(audioKey),
          (_, _) {},
        );
        final shareSubscription = container.listen(
          iosDocumentExporterProvider(audioKey),
          (_, _) {},
        );
        final provider = resultDetailNotifierProvider((
          session: session,
          audioId: resultAudio,
          jobId: resultJob,
        ));
        final loaded = Completer<void>();
        final subscription = container.listen(provider, (_, state) {
          if (state.summary.asData?.value != null &&
              state.progress?.canonical != null &&
              !loaded.isCompleted)
            loaded.complete();
        }, fireImmediately: true);
        await loaded.future.timeout(const Duration(seconds: 5));
        return (subscription, audioSubscription, shareSubscription);
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const App()),
      );
      await settleIo();
      preloaded?.$1.close();
      preloaded?.$2.close();
      preloaded?.$3.close();
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
      final session = container.read(batchSessionProvider).asData!.value;
      final key = (session: session, audioId: resultAudio, jobId: resultJob);
      final player = container.read(resultAudioControllerProvider(key));
      expect(find.text('Recording result'), findsOneWidget);
      expect(find.text('Ready'), findsOneWidget);
      expect(find.textContaining('Meeting overview'), findsOneWidget);
      final capsule = find.byKey(const ValueKey('result-active-section-pill'));
      final initial = tester.getRect(capsule);
      final header = tester.getRect(
        find.byKey(const ValueKey('result-audio-card')),
      );
      // File downloads and the WAV validator use real filesystem async work.
      // Keep that work outside WidgetTester's fake-clock zone.
      await tester.runAsync(() async {
        await tester.tap(find.byTooltip('Play recording'));
        for (var i = 0; i < 100 && player.loading; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      expect(player.loading, isFalse, reason: 'Audio preparation must finish');

      await settleIo();
      expect(player.playing, isTrue);
      native.positions.add(const Duration(seconds: 10));
      await tester.pump();
      await tester.tap(find.byTooltip('Forward 15 seconds'));
      await settleIo();
      expect(native.seeks.last, const Duration(seconds: 25));
      await tester.tap(find.byTooltip('Back 15 seconds'));
      await settleIo();
      expect(native.seeks.last, const Duration(seconds: 10));
      await tester.tap(find.byTooltip('Back 15 seconds'));
      await settleIo();
      expect(native.seeks.last, Duration.zero);
      native.positions.add(const Duration(seconds: 90));
      await tester.pump();
      await tester.tap(find.byTooltip('Forward 15 seconds'));
      await settleIo();
      expect(native.seeks.last, const Duration(seconds: 95));
      final slider = find.byType(Slider);
      await tester.tapAt(tester.getCenter(slider));
      await settleIo();
      expect(native.seeks.last.inSeconds, inInclusiveRange(40, 55));
      final summary = find.byKey(const Key('result-summary-scroll'));
      final gesture = await tester.startGesture(tester.getCenter(summary));
      await gesture.moveBy(const Offset(-65, 0));
      await tester.pump(const Duration(milliseconds: 30));
      expect(tester.getRect(capsule).left, greaterThan(initial.left));
      expect(
        tester.getRect(capsule).left,
        lessThan(initial.left + initial.width),
      );
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.getRect(capsule), initial);
      await tester.drag(summary, const Offset(-235, 0));
      await settleIo();
      expect(find.text('Speaker 1'), findsWidgets);
      expect(player.playing, isTrue);
      expect(
        tester.getRect(find.byKey(const ValueKey('result-audio-card'))),
        header,
      );
      final row = find.byKey(const ValueKey('transcript-row-0-0'));
      final color =
          (tester.widget<Container>(row).decoration as BoxDecoration).color;
      await tester.tap(find.text('Rename').first);
      await settleIo();
      expect(find.text('Rename speaker'), findsOneWidget);
      expect(find.text('Maya Chen'), findsOneWidget);
      final name = find.descendant(
        of: find.byKey(const ValueKey('focus-dialog')),
        matching: find.byType(TextField),
      );
      expect(tester.widget<TextField>(name).controller!.text, 'Speaker 1');
      await tester.enterText(name, 'Riley');
      transport.failNextRename = true;
      await tester.tap(find.text('This segment only'));
      await settleIo();
      expect(find.text('Could not save this name. Try again.'), findsOneWidget);
      expect(tester.widget<TextField>(name).controller!.text, 'Riley');
      await tester.tap(find.text('This segment only'));
      await settleIo();
      expect(find.text('Rename speaker'), findsNothing);
      expect(transport.segments.keys, ['0', '1']);
      expect(find.text('Riley'), findsOneWidget);
      expect(
        (tester.widget<Container>(row).decoration as BoxDecoration).color,
        color,
      );
      expect(player.playing, isTrue);
      // The next utterance of Speaker 1 is offscreen in the lazy list.
      final transcriptScroll = find
          .descendant(
            of: find.byKey(const Key('result-transcript-scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Speaker 1'),
        120,
        scrollable: transcriptScroll,
      );
      expect(find.text('Speaker 1'), findsWidgets);
      tester.state<ScrollableState>(transcriptScroll).position.jumpTo(0);
      await settleIo();
      await tester.tap(find.text('Rename').first);
      await settleIo();
      await tester.tap(find.text('Maya Chen'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(name).controller!.text, 'Maya Chen');
      await tester.enterText(name, 'Riley updated');
      await tester.tap(find.text('This segment only'));
      await settleIo();
      expect(transport.segments['0']!['membership_id'], isNull);
      expect(transport.segments['0']!['display_name'], 'Riley updated');
      Future<void> share(String tooltip, String filename) async {
        sheet.files.remove(filename);
        await tester.runAsync(() async {
          await tester.tap(find.byTooltip(tooltip));
          for (var i = 0; i < 100 && !sheet.files.containsKey(filename); i++) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
        });
        expect(sheet.files.containsKey(filename), isTrue);
        await settleIo();
      }

      await share('Share transcript', 'transcript.txt');
      final individualExport = String.fromCharCodes(
        sheet.files['transcript.txt']!,
      );
      expect(individualExport, contains('Riley updated\n'));
      expect(individualExport, contains('Speaker 1\n'));

      await tester.tap(find.text('Rename').first);
      await settleIo();
      await tester.tap(find.text('Maya Chen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Entire recording'));
      await settleIo();
      expect(transport.segments, isEmpty);
      expect(transport.speakers['speaker_1']!['membership_id'], resultMember);
      expect(find.text('Maya Chen'), findsWidgets);
      expect(player.playing, isTrue);
      await share('Share transcript', 'transcript.txt');
      expect(sheet.files.containsKey('transcript.txt'), isTrue);
      expect(
        String.fromCharCodes(sheet.files['transcript.txt']!),
        contains('Maya Chen'),
      );
      await tester.tap(find.text('Summary'));
      await settleIo();
      expect(player.playing, isTrue);
      await share('Share summary', 'summary.txt');
      expect(sheet.files.containsKey('summary.txt'), isTrue);
      await share('Share audio', 'original.wav');
      expect(sheet.files['original.wav']!.length, transport.wav.length);
      await tester.tap(find.byTooltip('Pause'));
      await settleIo();
      expect(player.playing, isFalse);
      int nameReads() => transport.requests
          .where((r) => r.method == 'GET' && r.path.endsWith('/speakers'))
          .length;
      final beforeGlobalReopen = nameReads();
      router.go('/results');
      await settleIo();
      router.go(resultDetailLocation(resultAudio, jobId: resultJob));
      await settleIo();
      await tester.tap(find.text('Transcript'));
      await settleIo();
      expect(nameReads(), greaterThan(beforeGlobalReopen));
      expect(find.text('Maya Chen'), findsWidgets);
      await tester.tap(find.text('Rename').first);
      await settleIo();
      await tester.enterText(name, 'After reopening');
      await tester.tap(find.text('This segment only'));
      await settleIo();
      expect(find.text('After reopening'), findsOneWidget);
      final beforeSegmentReopen = nameReads();
      router.go('/results');
      await settleIo();
      router.go(resultDetailLocation(resultAudio, jobId: resultJob));
      await settleIo();
      await tester.tap(find.text('Transcript'));
      await settleIo();
      expect(nameReads(), greaterThan(beforeSegmentReopen));
      expect(find.text('After reopening'), findsOneWidget);
      expect(transport.speakers['speaker_1']!['membership_id'], resultMember);

      expect(tester.takeException(), isNull);
    },
  );
}
