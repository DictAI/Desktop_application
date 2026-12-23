import 'package:dict_ai/features/auth/presentation/auth_notifier.dart';
import 'package:dict_ai/features/workspace/presentation/membership.dart';
import 'package:dict_ai/features/auth/presentation/profile_notifier.dart';
import 'package:dict_ai/features/auth/data/auth_api.dart';
import 'dart:typed_data';
import 'dart:convert';

import 'package:dict_ai/app.dart';
import 'package:dict_ai/core/network/deletion_wait.dart';
import 'package:dict_ai/core/network/api_client.dart';
import 'package:dict_ai/core/router/app_router.dart';
import 'package:dict_ai/core/storage/secure_storage.dart';
import 'package:dict_ai/core/theme/app_theme.dart';
import 'package:dict_ai/features/record/data/microphone_capture.dart';
import 'package:dict_ai/features/record/presentation/record_notifier.dart';
import 'package:dict_ai/features/workspace/data/workspace_api.dart';
import 'package:dict_ai/features/workspace/presentation/workspace_notifier.dart';
import 'package:dict_ai/features/workspace/presentation/workspaces_screen.dart';
import 'package:dict_ai/shared/providers/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';
import '../../support/deletion_fixtures.dart'
    show flush, MemorySecrets, EmptyPreferences;

const id = '11111111-1111-4111-8111-111111111111';
const otherId = '22222222-2222-4222-8222-222222222222';
Map<String, dynamic> workspace(String value) => {
  'workspace_id': value,
  'owner_user_id': id,
  'name': value == id ? 'Remove me' : 'Keep me',
  'created_at': '2026-12-01T10:00:00Z',
};
Map<String, dynamic> page() => {
  'data': [workspace(id), workspace(otherId)],
  'pagination': {'page': 1, 'limit': 20, 'total': 2, 'total_pages': 1},
};
void pending(ScriptedAdapter adapter, {String retry = '5'}) {
  adapter.defer().complete(
    ResponseBody.fromString(
      jsonEncode({'error': 'workspace_cleanup_pending'}),
      503,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
        'retry-after': [retry],
      },
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ScriptedAdapter adapter;
  late Dio dio;
  late SecureStorage storage;
  late WorkspaceApi api;
  setUp(() async {
    resetStorageFakes();
    storage = SecureStorage(
      secrets: MemorySecrets(),
      preferences: EmptyPreferences(),
    );
    await storage.saveToken('original');
    adapter = ScriptedAdapter();
    dio = Dio(
      BaseOptions(
        baseUrl: 'https://fixture.invalid',
        headers: {'Authorization': 'Bearer original'},
      ),
    )..httpClientAdapter = adapter;
    api = WorkspaceApi(dio);
  });
  tearDown(() => dio.close(force: true));
  Future<WorkspacesNotifier> controller(
    WidgetTester tester, {
    void Function(String)? deleted,
  }) async {
    dio.close(force: true);
    adapter = ScriptedAdapter();
    dio = createDio(baseUrl: 'https://fixture.invalid', storage: storage)
      ..httpClientAdapter = adapter;
    api = WorkspaceApi(dio);
    adapter.enqueue(200, page());
    final notifier = WorkspacesNotifier(
      api,
      storage: storage,
      onDeleted: deleted,
      deletionWait: () => DeletionWait(now: tester.binding.clock.now),
    );
    addTearDown(() {
      if (notifier.mounted) notifier.dispose();
    });
    await flush(tester);
    expect(notifier.state.workspaces, hasLength(2));
    return notifier;
  }

  test(
    'deletion clears active selection while preserving the recording operation',
    () {
      final record = _Record()..selected(RecordStatus.recording);
      addTearDown(record.dispose);
      record.workspaceDeleted(otherId);
      expect(record.state.selectedWorkspaceId, id);
      record.workspaceDeleted(id);
      expect(record.state.selectedWorkspaceId, isNull);
      expect(record.state.status, RecordStatus.recording);
    },
  );

  for (final (retry, expected) in [
    ('7', 7),
    ('invalid', 5),
    ('-1', 5),
    ('999999999999999999999999', 5),
  ]) {
    test('pending parser uses safe Retry-After: $retry', () async {
      pending(adapter, retry: retry);
      expect(
        (await api.deleteWorkspace(id)).retryAfter,
        Duration(seconds: expected),
      );
    });
  }
  test('HTTP-date Retry-After uses injected clock', () async {
    final datedApi = WorkspaceApi(dio, now: () => DateTime.utc(2026, 12, 7));
    pending(adapter, retry: 'Mon, 07 Dec 2026 00:00:09 GMT');
    expect(
      (await datedApi.deleteWorkspace(id)).retryAfter,
      const Duration(seconds: 9),
    );
  });

  for (final (status, body) in <(int, Object?)>[
    (503, {'code': 'workspace_cleanup_pending'}),
    (503, {'error': 'unavailable'}),
    (400, {'error': 'workspace_cleanup_pending'}),
    (401, null),
    (404, null),
    (202, {'message': 'workspace deleted successfully'}),
    (204, null),
    (200, {'message': 'deleted'}),
    (200, null),
  ]) {
    testWidgets(
      '$status $body never removes workspace or emits deleted callback',
      (tester) async {
        final removed = <String>[];
        final notifier = await controller(tester, deleted: removed.add);
        adapter.enqueue(status, body);
        final result = notifier.delete(id);
        await flush(tester);
        expect(await result, isFalse);
        expect(removed, isEmpty);
        expect(notifier.state.workspaces, hasLength(2));
        await tester.pump(const Duration(minutes: 3));
        expect(
          adapter.requests.where((r) => r.method == 'DELETE'),
          hasLength(1),
        );
      },
    );
  }

  testWidgets(
    'pending → pending → confirmed updates only target; no parallel DELETE',
    (tester) async {
      final removed = <String>[];
      final notifier = await controller(tester, deleted: removed.add);
      pending(adapter);
      pending(adapter, retry: '2');
      adapter.enqueue(200, {'message': 'workspace deleted successfully'});
      final result = notifier.delete(id);
      await flush(tester);
      expect(await notifier.delete(id), isFalse);
      expect(await notifier.delete(otherId), isFalse);
      expect(notifier.state.errorMessage, isNull);
      expect(notifier.state.workspaces, hasLength(2));
      await tester.pump(const Duration(seconds: 4));
      expect(adapter.requests.where((r) => r.method == 'DELETE'), hasLength(1));
      await tester.pump(const Duration(seconds: 1));
      await flush(tester);
      expect(notifier.state.workspaces, hasLength(2));
      await tester.pump(const Duration(seconds: 2));
      await flush(tester);
      expect(await result, isTrue);
      expect(removed, [id]);
      expect(notifier.state.workspaces.single.workspaceId, otherId);
      expect(notifier.state.deletingWorkspaceId, isNull);
      expect(
        adapter.requests
            .where((r) => r.method == 'DELETE')
            .every(
              (r) =>
                  r.path == '/workspaces/$id' &&
                  r.headers['Authorization'] == 'Bearer original',
            ),
        isTrue,
      );
    },
  );

  testWidgets('late rename callback cannot unlock a pending deletion', (
    tester,
  ) async {
    final notifier = await controller(tester);
    pending(adapter);
    final result = notifier.delete(id);
    await flush(tester);
    final other = notifier.state.workspaces.last;
    notifier.acceptWorkspace(other);
    expect(notifier.state.isMutating, isTrue);
    expect(await notifier.delete(id), isFalse);
    expect(adapter.requests.where((r) => r.method == 'DELETE'), hasLength(1));
    notifier.closeSession();
    await flush(tester);
    expect(await result, isFalse);
  });

  testWidgets(
    'closing failed deletion check restores unrelated workspace actions',
    (tester) async {
      final notifier = await controller(tester);
      adapter.enqueue(503, {'error': 'unavailable'});
      final result = notifier.delete(id);
      await flush(tester);
      expect(await result, isFalse);
      notifier.closeDeletionCheck();
      expect(notifier.state.deletingWorkspaceId, isNull);
      adapter.enqueue(200, {...workspace(otherId), 'name': 'Renamed safely'});
      final rename = notifier.rename(otherId, 'Renamed safely');
      await flush(tester);
      expect((await rename)!.name, 'Renamed safely');
      expect(notifier.state.workspaces, hasLength(2));
    },
  );

  testWidgets(
    'closing and reopening the same target preserves a long Retry-After',
    (tester) async {
      final notifier = await controller(tester);
      pending(adapter, retry: '150');
      final first = notifier.delete(id);
      await flush(tester);
      await tester.pump(const Duration(minutes: 2));
      await flush(tester);
      expect(await first, isFalse);
      notifier.closeDeletionCheck();
      adapter.enqueue(200, {'message': 'workspace deleted successfully'});
      final reopened = notifier.delete(id);
      await flush(tester);
      expect(adapter.requests.where((r) => r.method == 'DELETE'), hasLength(1));
      await tester.pump(const Duration(seconds: 29));
      expect(adapter.requests.where((r) => r.method == 'DELETE'), hasLength(1));
      await tester.pump(const Duration(seconds: 1));
      await flush(tester);
      expect(await reopened, isTrue);
      expect(notifier.state.workspaces.single.workspaceId, otherId);
    },
  );

  testWidgets(
    'deadline/manual retry is visible and dialog does not require confirmation twice',
    (tester) async {
      final notifier = await controller(tester);
      final container = ProviderContainer(
        overrides: [
          workspacesNotifierProvider.overrideWith((_) => notifier),
          membershipsProvider.overrideWith((_) async => []),
          dioProvider.overrideWithValue(dio),
          profileNotifierProvider.overrideWith(
            (ref) => ProfileNotifier(
              AuthApi(dio),
              storage,
              ref.read(authNotifierProvider.notifier),
              clearLocalData: (_, __) async {},
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const Scaffold(body: WorkspacesScreen()),
          ),
        ),
      );
      pending(adapter, retry: '120');
      final result = notifier.delete(id);
      await flush(tester);
      expect(
        find.text('Deleting… Waiting for server cleanup.'),
        findsOneWidget,
      );
      expect(find.textContaining('service is temporarily'), findsNothing);
      await tester.pump(const Duration(minutes: 2));
      await flush(tester);
      expect(await result, isFalse);
      expect(notifier.state.deletingWorkspaceId, id);
      expect(find.text('Check deletion again'), findsOneWidget);
      adapter.enqueue(200, {'message': 'workspace deleted successfully'});
      await tester.tap(find.text('Check deletion again'));
      await flush(tester);
      expect(notifier.state.workspaces.single.workspaceId, otherId);
      await tester
          .pumpAndSettle(); // Allow the confirmed row removal to finish.
      expect(find.text('Remove me'), findsNothing);
      expect(find.text('Keep me'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'lost response permits same-target check without assuming list absence is success',
    (tester) async {
      final notifier = await controller(tester);
      final response = adapter.defer();
      final result = notifier.delete(id);
      await flush(tester);
      response.completeError(
        DioException(
          requestOptions: adapter.requests.last,
          type: DioExceptionType.connectionError,
        ),
      );
      await flush(tester);
      expect(await result, isFalse);
      adapter.enqueue(200, {
        ...page(),
        'data': [workspace(otherId)],
      });
      final load = notifier.load();
      await flush(tester);
      await load;
      expect(notifier.state.deletingWorkspaceId, id);
      adapter.enqueue(404, {});
      final retry = notifier.delete(id);
      await flush(tester);
      expect(await retry, isFalse);
      expect(notifier.state.deletingWorkspaceId, id);
    },
  );

  for (final close in ['dispose', 'session', 'credential']) {
    testWidgets(
      '$close during waiting stops retries and cannot remove workspace',
      (tester) async {
        final removed = <String>[];
        final notifier = await controller(tester, deleted: removed.add);
        pending(adapter);
        final result = notifier.delete(id);
        await flush(tester);
        switch (close) {
          case 'dispose':
            notifier.dispose();
          case 'session':
            notifier.closeSession();
          case 'credential':
            await storage.saveToken('replacement');
        }
        await tester.pump(const Duration(seconds: 5));
        await flush(tester);
        expect(await result, isFalse);
        await tester.pump(const Duration(minutes: 3));
        expect(removed, isEmpty);
        expect(
          adapter.requests.where((r) => r.method == 'DELETE'),
          hasLength(1),
        );
        if (close == 'credential') {
          expect(await storage.getToken(), 'replacement');
        }
      },
    );
  }

  testWidgets(
    'late success after session replacement cannot change list or selection',
    (tester) async {
      final removed = <String>[];
      final notifier = await controller(tester, deleted: removed.add);
      final response = adapter.defer();
      final result = notifier.delete(id);
      await flush(tester);
      await storage.saveToken('replacement');
      response.complete(
        ScriptedAdapter.reply(200, {
          'message': 'workspace deleted successfully',
        }),
      );
      await flush(tester);
      expect(await result, isFalse);
      expect(removed, isEmpty);
      expect(notifier.state.workspaces, hasLength(2));
    },
  );

  testWidgets(
    'confirmed deletion closes opened detail and clears selected workspace via providers',
    (tester) async {
      String encode(Object value) =>
          base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
      await storage.saveToken(
        '${encode({'alg': 'HS256'})}.${encode({'iss': 'dictai-auth-v2', 'aud': 'dictai-user', 'user_id': id, 'exp': DateTime.now().add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000})}.fixture',
      );
      dio.close(force: true);
      adapter = _NavigationAdapter();
      dio = createDio(baseUrl: 'https://fixture.invalid', storage: storage)
        ..httpClientAdapter = adapter;
      final record = _Record()..selected();
      final container = ProviderContainer(
        overrides: [
          dioProvider.overrideWithValue(dio),
          secureStorageProvider.overrideWithValue(storage),
          recordNotifierProvider.overrideWith((_) => record),
        ],
      );
      final router = container.read(routerProvider)..go('/workspaces/$id');

      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const App()),
      );
      await flush(tester);
      expect(router.routeInformationProvider.value.uri.path, '/workspaces/$id');
      final list = container.read(workspacesNotifierProvider.notifier);
      await flush(tester);
      adapter.enqueue(200, {'message': 'workspace deleted successfully'});
      final result = list.delete(id);
      await flush(tester);
      final completed = await result;
      expect(completed, isTrue);
      await flush(tester);
      expect(router.routeInformationProvider.value.uri.path, '/workspaces');
      expect(
        container.read(recordNotifierProvider).selectedWorkspaceId,
        isNull,
      );
      expect(
        container
            .read(workspacesNotifierProvider)
            .workspaces
            .single
            .workspaceId,
        otherId,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
      container.dispose();
    },
  );
}

class _Record extends RecordNotifier {
  _Record()
    : super(
        captureFactory: (_) => MicrophoneCapture(isMacOS: true),
        session: () async => throw StateError('No capture in deletion test'),
      );
  void selected([RecordStatus status = RecordStatus.idle]) =>
      state = RecordState(
        status: status,
        selectedWorkspaceId: id,
        selectedWorkspaceName: 'Remove me',
      );
}

class _NavigationAdapter extends ScriptedAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.method != 'GET') {
      return super.fetch(options, requestStream, cancelFuture);
    }
    requests.add(options);
    return ScriptedAdapter.reply(
      200,
      options.path == '/workspaces/'
          ? page()
          : options.path.endsWith('/participants')
          ? []
          : workspace(id),
    );
  }
}
