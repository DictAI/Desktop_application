// Widget-level motion and optional PNG capture using actual App/record UI.
// No microphone, server or real account is accessed by this fixture.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dict_ai/app.dart';
import 'package:dict_ai/core/config/app_config.dart';
import 'package:dict_ai/core/router/app_router.dart';
import 'package:dict_ai/core/storage/secure_storage.dart';
import 'package:dict_ai/features/record/data/dto/upload_options.dart';
import 'package:dict_ai/features/record/presentation/record_notifier.dart';
import 'package:dict_ai/shared/providers/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';

const _workspaceId = '22222222-2222-4222-8222-222222222222';
const _ownerId = '11111111-1111-4111-8111-111111111111';
const _capturePath = String.fromEnvironment('RECORD_PREVIEW_PATH');

class _PreviewRecord extends RecordNotifier {
  _PreviewRecord()
    : super(
        captureFactory: (_) =>
            throw StateError('No hardware in motion fixture'),
        session: () async => throw StateError('No upload in motion fixture'),
      );

  void snapshot(RecordStatus status, {bool recordingUpload = false}) {
    state = state.copyWith(status: status, recordingUpload: recordingUpload);
  }

  @override
  bool get supportsPause => true;

  @override
  Future<void> startRecording() async {
    snapshot(RecordStatus.starting);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    snapshot(RecordStatus.recording);
  }

  @override
  Future<void> togglePause() async {
    snapshot(
      state.status == RecordStatus.paused
          ? RecordStatus.recording
          : RecordStatus.paused,
    );
  }
}

class _NavigationAdapter extends ScriptedAdapter {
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
        'display_name': 'Veronika',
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

  testWidgets(
    'record screen transitions in the retained shell, including quick retarget',
    (tester) async {
      reduceDecorativeMotion(tester);
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await tester.binding.setSurfaceSize(const Size(390, 844));
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
      tester.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      if (_capturePath.isNotEmpty) {
        await tester.runAsync(() async {
          final manrope = FontLoader('Manrope');
          for (final weight in ['Regular', 'SemiBold', 'Bold']) {
            manrope.addFont(
              Future.value(
                ByteData.sublistView(
                  File('assets/fonts/Manrope-$weight.ttf').readAsBytesSync(),
                ),
              ),
            );
          }
          await manrope.load();
        });
      }
      const storage = SecureStorage();
      final directory = await tester.runAsync(
        () => Directory.systemTemp.createTemp('sobrano-record-preview-'),
      );
      String encode(Object value) =>
          base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
      await storage.saveToken(
        '${encode({'alg': 'HS256'})}.${encode({'iss': 'dictai-auth-v2', 'aud': 'dictai-user', 'user_id': _ownerId, 'exp': DateTime.now().add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000})}.fixture',
      );
      final record = _PreviewRecord();
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWithValue(
            AppConfig.parse(apiBaseUrl: 'https://fixture.invalid'),
          ),
          batchApplicationSupportDirectoryProvider.overrideWithValue(
            () async => directory!,
          ),
          recordNotifierProvider.overrideWith((_) => record),
        ],
      );
      final dio = container.read(dioProvider)
        ..httpClientAdapter = _NavigationAdapter();
      final router = container.read(routerProvider)..go('/record');
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        router.dispose();
        container.dispose();
        dio.close(force: true);
        await tester.runAsync(() => directory!.delete(recursive: true));
        debugDefaultTargetPlatformOverride = null;
        await tester.binding.setSurfaceSize(null);
      });
      final boundaryKey = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: UncontrolledProviderScope(
            container: container,
            child: const App(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      router.go('/profile');
      await tester.pumpAndSettle();
      router.go('/record');
      await tester.pumpAndSettle();
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
      final surface = find.byKey(const ValueKey('record-button-surface'));
      final tab = find.byKey(const ValueKey('bottom-navigation-capsule'));
      final header = find.byKey(const ValueKey('shell-profile-avatar'));
      final tabRect = tester.getRect(tab);
      final headerRect = tester.getRect(header);
      final idleCenter = tester.getCenter(surface);
      final upload = find.widgetWithText(TextButton, 'Upload Audio');
      final idleUpload = tester.getRect(upload);
      final idleSpeech = tester.getRect(find.text('Speech language'));
      final idleSave = tester.getRect(find.text('Save to'));
      final idleMixed = tester.getRect(
        find.widgetWithText(TextButton, 'Mixed'),
      );
      final idlePersonal = tester.getRect(
        find.widgetWithText(OutlinedButton, 'Personal'),
      );
      // The settings form a compact lower group, with room above navigation.
      expect(idleCenter.dy, closeTo(298.6, .5));
      expect(idleUpload.top - idleCenter.dy, closeTo(121, 2));
      expect(idleSpeech.top - idleUpload.bottom, greaterThan(60));
      expect(idleSave.top - idleMixed.bottom, closeTo(10, 1));
      expect(tabRect.top - idlePersonal.bottom, closeTo(40, 1));
      final navigationEdge = tester.getRect(
        find.byKey(const ValueKey('shell-bottom-navigation-edge')),
      );
      expect(idlePersonal.bottom, lessThanOrEqualTo(navigationEdge.top));
      // Real phone sizes have different available body heights. The lower
      // group stays anchored to navigation wherever it has room to fit.
      for (final size in [
        const Size(375, 812),
        const Size(393, 852),
        const Size(430, 932),
      ]) {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpAndSettle();
        final actualGap =
            tester.getRect(tab).top -
            tester
                .getRect(find.widgetWithText(OutlinedButton, 'Personal'))
                .bottom;
        expect(actualGap, closeTo(40, 1), reason: 'Viewport $size');
        expect(tester.takeException(), isNull);
      }
      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpAndSettle();
      expect(tester.getCenter(surface), idleCenter);
      final boundary =
          boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      var frame = 0;
      Future<void> save(String name) async {
        if (_capturePath.isEmpty) return;
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 2);
          final data = (await image.toByteData(
            format: ui.ImageByteFormat.png,
          ))!;
          File(
            '$_capturePath/$name.png',
          ).writeAsBytesSync(data.buffer.asUint8List());
          image.dispose();
        });
      }

      Future<void> advance(int count) async {
        for (var i = 0; i < count; i++) {
          await tester.pump(const Duration(milliseconds: 33));
          await save('frame-${(frame++).toString().padLeft(3, '0')}');
        }
      }

      await tester.tap(find.text('Mixed'));
      await advance(10);
      expect(record.state.mixed, isTrue);
      await save('New_recording');
      await advance(12);
      await tester.tap(find.bySemanticsLabel('Start recording'));
      await advance(6);
      final moving = tester.getCenter(surface);
      expect(moving.dy, greaterThan(idleCenter.dy));
      await advance(22);
      expect(find.text('Recording...'), findsOneWidget);
      expect(find.text('Speech language'), findsNothing);
      expect(upload, findsNothing);
      final recordingCenter = tester.getCenter(surface);
      expect(recordingCenter.dy, greaterThan(moving.dy));
      expect(tester.getRect(tab), tabRect);
      expect(tester.getRect(header), headerRect);
      await advance(12);
      await save('Recording');
      await tester.tap(find.bySemanticsLabel('Pause recording'));
      await advance(22);
      expect(find.text('Paused'), findsOneWidget);
      expect(tester.getCenter(surface), recordingCenter);
      await save('Paused');
      await advance(12);
      await tester.tap(find.bySemanticsLabel('Resume recording'));
      await advance(22);
      expect(find.text('Recording...'), findsOneWidget);
      expect(tester.getCenter(surface), recordingCenter);
      // Simulate the confirmation result; real capture/finish/discard behaviors
      // are verified separately against fake native capture and upload boundaries.
      record.snapshot(RecordStatus.preparing, recordingUpload: true);
      await advance(15);
      record.snapshot(RecordStatus.uploading, recordingUpload: true);
      await advance(12);
      expect(find.text('Sending…'), findsOneWidget);
      expect(find.bySemanticsLabel('Start recording'), findsNothing);
      expect(find.text('Speech language'), findsNothing);
      record.snapshot(RecordStatus.accepted);
      await advance(22);
      expect(find.text('New recording'), findsOneWidget);
      expect(tester.getCenter(surface), idleCenter);
      expect(tester.getRect(upload), idleUpload);
      expect(tester.getRect(find.text('Speech language')), idleSpeech);
      expect(tester.getRect(find.text('Save to')), idleSave);
      expect(record.state.language, UploadLanguage.auto);
      expect(record.state.mixed, isTrue);

      // Workspace and language survive a subsequent cycle.
      record.selectWorkspace(_workspaceId, 'Mobile workspace');
      record.selectSpeechMode(UploadLanguage.ru, false);
      await tester.pumpAndSettle();
      final selectedCenter = tester.getCenter(surface);
      // Interrupted animation retargets from its actual position.
      record.snapshot(RecordStatus.recording);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      record.snapshot(RecordStatus.idle);
      await tester.pump();
      await advance(12);
      expect(tester.getCenter(surface), selectedCenter);
      expect(record.state.selectedWorkspaceId, _workspaceId);
      expect(record.state.language, UploadLanguage.ru);
      expect(find.text('Mobile workspace'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
