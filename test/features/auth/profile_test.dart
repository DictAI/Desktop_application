import 'dart:async';
import 'dart:convert';
import 'package:dict_ai/app.dart';
import 'package:dict_ai/core/router/app_router.dart';
import 'dart:io';
import 'package:dict_ai/core/config/app_config.dart';
import 'package:dict_ai/core/error/app_exception.dart';
import 'package:dict_ai/core/network/api_client.dart';
import 'package:dict_ai/core/storage/secure_storage.dart';
import 'package:dict_ai/core/theme/app_theme.dart';
import 'package:dict_ai/features/auth/data/auth_api.dart';
import 'package:dict_ai/features/auth/presentation/auth_notifier.dart';
import 'package:dict_ai/features/auth/presentation/profile_notifier.dart';
import 'package:dict_ai/features/auth/presentation/profile_screen.dart';
import 'package:dict_ai/features/record/data/pending_upload_store.dart';
import 'package:dict_ai/shared/providers/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../support/fakes.dart';

const owner = '11111111-1111-4111-8111-111111111111';
const profile = {'user_id': owner, 'email': 'owner@example.invalid'};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ScriptedAdapter adapter;
  late DioHarness harness;
  setUp(() {
    resetStorageFakes();
    adapter = ScriptedAdapter();
    harness = DioHarness(adapter);
  });
  tearDown(() => harness.close());

  test(
    'profile and deletion use shared JWT, exact methods and no body identity',
    () async {
      await harness.storage.saveToken('synthetic-token');
      adapter.enqueue(200, profile);
      expect((await harness.api.profile()).email, profile['email']);
      adapter.enqueue(200, {'status': 'deleted'});
      await harness.api.deleteAccount();
      expect(adapter.requests.map((r) => r.method), ['GET', 'DELETE']);
      expect(
        adapter.requests.every((r) => r.path == '/auth/me' && r.data == null),
        isTrue,
      );
      expect(
        adapter.requests.every(
          (r) => r.headers['Authorization'] == 'Bearer synthetic-token',
        ),
        isTrue,
      );
    },
  );

  for (final response in [
    null,
    {},
    {'status': 'pending'},
    {'message': 'deleted'},
  ]) {
    test(
      'malformed deletion acknowledgement never means success: $response',
      () async {
        adapter.enqueue(200, response);
        await expectLater(
          harness.api.deleteAccount(),
          throwsA(isA<ApiFailure>()),
        );
      },
    );
  }

  test(
    'wrong current password maps safe message without losing session',
    () async {
      await harness.storage.saveToken('synthetic-token');
      adapter.enqueue(400, {
        'code': 'invalid_current_password',
        'error': 'sensitive raw body',
      });
      await expectLater(
        harness.api.changePassword('newpassword', currentPassword: 'wrong'),
        throwsA(
          isA<ValidationException>().having(
            (e) => e.message,
            'message',
            'The current password is incorrect.',
          ),
        ),
      );
      expect(await harness.storage.getToken(), 'synthetic-token');
    },
  );

  Future<ProfileNotifier> controller({
    Future<void> Function(String, bool Function())? clear,
  }) async {
    adapter.enqueue(200, profile);
    final notifier = ProfileNotifier(
      harness.api,
      harness.storage,
      harness.auth,
      clearLocalData: clear ?? (_, __) async {},
    );
    addTearDown(notifier.dispose);
    await notifier.load();
    return notifier;
  }

  test(
    '503 retains credential and drafts; explicit retry clears only after deleted',
    () async {
      await harness.storage.saveToken('synthetic-token');
      await harness.storage.saveEmail('owner@example.invalid');
      await harness.storage.saveAnthropicKey('synthetic-key');
      var cleanup = 0;
      final notifier = await controller(clear: (_, __) async => cleanup++);
      adapter.enqueue(503, {'code': 'service_unavailable'});
      await notifier.deleteAccount();
      expect(cleanup, 0);
      expect(notifier.state.deletionPending, isTrue);
      expect(notifier.state.error, contains('not confirmed'));
      expect(await harness.storage.getToken(), 'synthetic-token');
      adapter.enqueue(200, {'status': 'deleted'});
      await notifier.deleteAccount();
      expect(cleanup, 1);
      expect(await harness.storage.getToken(), isNull);
      expect(await harness.storage.getEmail(), isNull);
      expect(await harness.storage.getAnthropicKey(), isNull);
    },
  );

  test(
    'ordinary late 401 during deletion preserves retry JWT; DELETE 401 revokes it',
    () async {
      await harness.storage.saveToken('synthetic-token');
      await harness.auth.beginAccountDeletion();
      adapter.enqueue(401, {});
      await expectLater(harness.api.profile(), throwsA(isA<ApiFailure>()));
      expect(await harness.storage.getToken(), 'synthetic-token');
      adapter.enqueue(401, {});
      await expectLater(
        harness.api.deleteAccount(),
        throwsA(isA<ApiFailure>()),
      );
      expect(await harness.storage.getToken(), isNull);
    },
  );

  test(
    'busy guard sends one DELETE and late response after session close has no effect',
    () async {
      await harness.storage.saveToken('synthetic-token');
      var cleanup = 0;
      final notifier = await controller(clear: (_, __) async => cleanup++);
      final response = adapter.defer();
      final first = notifier.deleteAccount();
      for (
        var i = 0;
        i < 100 && !adapter.requests.any((r) => r.method == 'DELETE');
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      await notifier.deleteAccount();
      expect(adapter.requests.where((r) => r.method == 'DELETE'), hasLength(1));
      notifier.closeSession();
      response.complete(ScriptedAdapter.reply(200, {'status': 'deleted'}));
      await first;
      expect(cleanup, 0);
      expect(await harness.storage.getToken(), 'synthetic-token');
    },
  );

  test(
    'confirmed deletion with failed cleanup can retry without another DELETE',
    () async {
      await harness.storage.saveToken('synthetic-token');
      var count = 0;
      final notifier = await controller(
        clear: (_, __) async {
          if (++count == 1) throw const ServerException('cleanup failed');
        },
      );
      adapter.enqueue(200, {'status': 'deleted'});
      await notifier.deleteAccount();
      expect(notifier.state.error, contains('Retry cleanup'));
      await notifier.deleteAccount();
      expect(count, 2);
      expect(adapter.requests.where((r) => r.method == 'DELETE'), hasLength(1));
      expect(await harness.storage.getToken(), isNull);
    },
  );

  test(
    'owner cleanup removes only that journal, including drafts, without following links',
    () async {
      final root = await Directory.systemTemp.createTemp('profile-cleanup-');
      addTearDown(() => root.delete(recursive: true));
      final own = Directory('${root.path}/dictai-pending-v1/$owner');
      final other = Directory(
        '${root.path}/dictai-pending-v1/22222222-2222-4222-8222-222222222222',
      );
      await own.create(recursive: true);
      await other.create(recursive: true);
      await File('${own.path}/source.wav').writeAsString('owned draft');
      await File('${other.path}/keep.wav').writeAsString('other draft');
      await Link('${own.path}/external-link').create(other.path);
      final store = PendingUploadStore(
        ownerId: owner,
        isCurrentSession: () => true,
        applicationSupportDirectory: () async => root,
      );
      await store.deleteAccountData();
      expect(await File('${own.path}/source.wav').exists(), isFalse);
      expect(
        await File('${other.path}/keep.wav').readAsString(),
        'other draft',
      );
    },
  );

  Future<void> mount(
    WidgetTester tester, {
    double width = 375,
    double scale = 1,
    double keyboard = 0,
    Map<String, Object?> account = profile,
  }) async {
    reduceDecorativeMotion(tester);
    await tester.binding.setSurfaceSize(Size(width, 812));
    adapter.enqueue(200, account);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(harness.dio),
          secureStorageProvider.overrideWithValue(harness.storage),
          authNotifierProvider.overrideWith((ref) => harness.auth),
          appConfigProvider.overrideWithValue(
            AppConfig.parse(apiBaseUrl: 'https://fixture.invalid'),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 812),
                textScaler: TextScaler.linear(scale),
                disableAnimations: true,
                viewInsets: EdgeInsets.only(bottom: keyboard),
              ),
              child: const ProfileScreen(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.binding.setSurfaceSize(null);
    });
  }

  testWidgets('profile load is GET only; Cancel makes no deletion request', (
    tester,
  ) async {
    await mount(tester);
    expect(find.text('owner@example.invalid'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Change email'), findsNothing);
    await tester.ensureVisible(find.text('Delete account').last);
    await tester.tap(find.text('Delete account').last);
    await tester.pumpAndSettle();
    expect(find.text('Delete account?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(adapter.requests.map((r) => r.method), ['GET']);
  });

  testWidgets(
    'password mismatch and UTF8 limit block POST; success clears secrets without logout',
    (tester) async {
      await harness.storage.saveToken('synthetic-token');
      await mount(tester);
      Future<void> input(String label, String value) async {
        await tester.enterText(find.byKey(ValueKey(label)), value);
      }

      await tester.tap(find.text('Change password'));
      await tester.pumpAndSettle();
      await input('Current password', 'old-password');
      await input('New password', 'new-password');
      await input('Confirm password', 'mismatch');
      await tester.ensureVisible(find.text('Save password'));
      await tester.tap(find.text('Save password'));
      await tester.pumpAndSettle();
      expect(find.text('Passwords do not match'), findsOneWidget);
      expect(adapter.requests, hasLength(1));
      await input('New password', '😀' * 19);
      await tester.ensureVisible(find.text('Save password'));
      await tester.tap(find.text('Save password'));
      await tester.pumpAndSettle();
      expect(
        find.text('Password is too long. Use fewer characters'),
        findsOneWidget,
      );
      await input('New password', '  new password  ');
      await input('Confirm password', '  new password  ');
      adapter.enqueue(201, {'message': 'password changed successfully'});
      await tester.ensureVisible(find.text('Save password'));
      await tester.tap(find.text('Save password'));
      await tester.pumpAndSettle();
      expect(adapter.requests.last.data, {
        'current_password': 'old-password',
        'new_password': '  new password  ',
      });
      expect(find.text('Password changed successfully.'), findsOneWidget);
      expect(find.text('Save password'), findsNothing);
      expect(await harness.storage.getToken(), 'synthetic-token');
    },
  );

  testWidgets(
    'name editing uses PATCH, handles errors and reloads server name',
    (tester) async {
      await mount(tester);
      await tester.tap(find.byTooltip('Edit name'));
      await tester.pumpAndSettle();
      final field = find.descendant(
        of: find.byKey(const ValueKey('profile-name-input')),
        matching: find.byType(TextField),
      );
      expect(find.text('Edit name'), findsOneWidget);
      await tester.enterText(field, '  ');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a name.'), findsOneWidget);
      expect(adapter.requests, hasLength(1));
      await tester.enterText(field, ' New Name ');
      adapter.enqueue(503, {});
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Edit name'), findsOneWidget);
      adapter.enqueue(200, {'display_name': 'New Name'});
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Edit name'), findsNothing);
      expect(find.text('New Name'), findsOneWidget);
      expect(adapter.requests.last.method, 'PATCH');
      expect(adapter.requests.last.path, '/auth/me');
      expect(adapter.requests.last.data, {'display_name': 'New Name'});
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ProfileScreen)),
      );
      adapter.enqueue(200, {...profile, 'display_name': 'New Name'});
      unawaited(container.read(profileNotifierProvider.notifier).load());
      await tester.pumpAndSettle();
      expect(find.text('New Name'), findsOneWidget);
      expect(adapter.requests.last.method, 'GET');
    },
  );

  testWidgets(
    'long email wraps on small screens and account actions remain reachable',
    (tester) async {
      final email =
          '${'longlocal' * 8}@${'verylongdomain' * 9}.example.invalid';
      await mount(tester, width: 320, account: {...profile, 'email': email});
      expect(find.text(email), findsOneWidget);
      final emailWidget = find.widgetWithText(SelectableText, email);
      expect(tester.getSize(emailWidget).width, lessThan(320));
      expect(tester.getSize(emailWidget).height, greaterThan(20));
      await tester.ensureVisible(find.text('Delete account'));
      await tester.pumpAndSettle();
      expect(tester.getCenter(find.text('Delete account')).dy, lessThan(812));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Apple account without password keeps the existing access rules',
    (tester) async {
      await mount(tester, account: {...profile, 'has_password': false});
      expect(find.text('Change password'), findsNothing);
      expect(find.text('Email'), findsOneWidget);
      expect(find.text('Log out'), findsOneWidget);
      expect(find.text('Delete account'), findsOneWidget);
    },
  );

  testWidgets(
    'photo picker confirms a cropped PNG, updates portrait and removes it',
    (tester) async {
      await mount(tester);
      final directory = Directory.systemTemp.createTempSync(
        'profile-photo-test-',
      );
      final photo = File('${directory.path}/photo.png');
      photo.writeAsBytesSync(
        base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAYAAADED76LAAAAEklEQVR4nGOIqljwHx9mGBkKAFPYnEGPqigqAAAAAElFTkSuQmCC',
        ),
      );
      addTearDown(() => directory.deleteSync(recursive: true));
      FilePickerIO.registerWith();
      final channel = MethodChannel(
        'miguelruivo.flutter.plugins.filepicker',
        Platform.isMacOS || Platform.isLinux || Platform.isWindows
            ? const JSONMethodCodec()
            : const StandardMethodCodec(),
      );
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return [
          {'path': photo.path, 'name': 'photo.png', 'size': photo.lengthSync()},
        ];
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.tap(find.byTooltip('Edit photo'));
      for (
        var i = 0;
        i < 100 && find.text('Use photo').evaluate().isEmpty;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 20));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
      }
      expect(find.text('Use photo'), findsOneWidget);
      expect(calls.single.arguments['allowedExtensions'], [
        'jpg',
        'jpeg',
        'png',
      ]);
      adapter.enqueue(204, '');
      await tester.tap(find.text('Use photo'));
      await tester.pumpAndSettle();
      final avatar = find.byKey(const ValueKey('profile-avatar'));
      expect(
        tester.widget<CircleAvatar>(avatar).foregroundImage,
        isA<MemoryImage>(),
      );
      expect(adapter.requests.last.method, 'PUT');
      final bytes =
          (tester.widget<CircleAvatar>(avatar).foregroundImage as MemoryImage)
              .bytes;
      final header = ByteData.sublistView(bytes);
      expect(header.getUint32(16), 256);
      expect(header.getUint32(20), 256);
      await tester.tap(find.byTooltip('Edit photo'));
      await tester.pumpAndSettle();
      expect(find.text('Change photo'), findsOneWidget);
      adapter.enqueue(204, '');
      await tester.tap(find.text('Remove photo'));
      await tester.pumpAndSettle();
      expect(adapter.requests.last.method, 'DELETE');
      expect(tester.widget<CircleAvatar>(avatar).foregroundImage, isNull);
    },
  );

  test(
    'avatar PUT and DELETE persist through the profile API and fresh GET',
    () async {
      final notifier = await controller();
      final png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAACklEQVR42mNgAAAAAgABSK+kcQAAAABJRU5ErkJggg==',
      );
      adapter.enqueue(204, '');
      await notifier.saveAvatar(owner, png);
      expect(notifier.state.profile!.avatar, png);
      expect(adapter.requests.last.method, 'PUT');
      expect(adapter.requests.last.path, '/auth/me/avatar');
      adapter.enqueue(200, {...profile, 'avatar_png': base64Encode(png)});
      await notifier.load();
      expect(notifier.state.profile!.avatar, png);
      adapter.enqueue(204, '');
      await notifier.saveAvatar(owner, null);
      expect(adapter.requests.last.method, 'DELETE');
      expect(notifier.state.profile!.avatar, isNull);
    },
  );

  testWidgets('320px with large text and keyboard scrolls without overflow', (
    tester,
  ) async {
    await mount(tester, width: 320, scale: 2, keyboard: 280);
    await tester.ensureVisible(find.text('Delete account').last);
    await tester.tap(find.text('Delete account').last);
    await tester.pumpAndSettle();
    expect(find.text('Delete permanently'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });
  testWidgets(
    'confirmed deletion through real router clears local owner and shows login',
    (tester) async {
      reduceDecorativeMotion(tester);
      final root = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('profile-router-'),
      ))!;
      await tester.binding.setSurfaceSize(const Size(375, 812));
      String encode(Object value) =>
          base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
      await harness.storage.saveEmail('owner@example.invalid');
      await harness.storage.saveToken(
        '${encode({'alg': 'HS256'})}.${encode({'iss': 'dictai-auth-v2', 'aud': 'dictai-user', 'user_id': owner, 'exp': DateTime.now().add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000})}.fixture',
      );
      final draft = File('${root.path}/dictai-pending-v1/$owner/source.wav');
      await tester.runAsync(() async {
        await draft.parent.create(recursive: true);
        await draft.writeAsString('draft');
      });
      final container = ProviderContainer(
        overrides: [
          secureStorageProvider.overrideWithValue(harness.storage),
          appConfigProvider.overrideWithValue(
            AppConfig.parse(apiBaseUrl: 'https://fixture.invalid'),
          ),
          batchApplicationSupportDirectoryProvider.overrideWithValue(
            () async => root,
          ),
        ],
      );
      final appDio = container.read(dioProvider)..httpClientAdapter = adapter;
      final router = container.read(routerProvider)..go('/profile');
      adapter.enqueue(200, profile);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        router.dispose();
        container.dispose();
        appDio.close(force: true);
        await tester.runAsync(() => root.delete(recursive: true));
        await tester.binding.setSurfaceSize(null);
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const App()),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Delete account').last);
      await tester.tap(find.text('Delete account').last);
      await tester.pumpAndSettle();
      adapter.enqueue(503, {'code': 'service_unavailable'});
      await tester.tap(find.text('Delete permanently'));
      for (
        var i = 0;
        i < 100 && container.read(profileNotifierProvider).busy;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 10));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 2)),
        );
      }
      await tester.pumpAndSettle();
      expect(find.text('Session expired. Please log in again.'), findsNothing);
      expect(container.read(profileNotifierProvider).deletionPending, isTrue);
      expect(await tester.runAsync(draft.exists), isTrue);
      expect(await harness.storage.getToken(), isNotNull);
      await tester.tap(find.byKey(const ValueKey('shell-tab-2')));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/profile');
      adapter.enqueue(200, {'status': 'deleted'});
      await tester.ensureVisible(find.text('Check deletion again'));
      await tester.tap(find.text('Check deletion again'));
      for (
        var i = 0;
        i < 100 && router.routeInformationProvider.value.uri.path != '/login';
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 10));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
      }
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/login');
      expect(find.text('Welcome'), findsOneWidget);
      expect(await harness.storage.getToken(), isNull);
      expect(await tester.runAsync(draft.exists), isFalse);
      expect(tester.takeException(), isNull);
    },
  );
  test(
    'disposed deletion preparation cannot put a live login into deletion mode',
    () async {
      final secrets = _BlockingSecrets();
      final storage = SecureStorage(
        secrets: secrets,
        preferences: _EmptyPreferences(),
        namespace: 'disposed-profile',
      );
      await storage.saveToken('synthetic-token');
      final adapter = ScriptedAdapter();
      final dio = createDio(
        baseUrl: 'https://fixture.invalid',
        storage: storage,
      )..httpClientAdapter = adapter;
      final api = AuthApi(dio);
      final auth = AuthNotifier(api, storage);
      final notifier = ProfileNotifier(
        api,
        storage,
        auth,
        clearLocalData: (_, __) async {},
      );
      adapter.enqueue(200, profile);
      await notifier.load();
      secrets.block = true;
      final deletion = notifier.deleteAccount();
      await secrets.started.future;
      notifier.dispose();
      secrets.release.complete();
      await deletion;
      expect(auth.state.deletingAccount, isFalse);
      expect(adapter.requests.where((r) => r.method == 'DELETE'), isEmpty);
      expect(await storage.getToken(), 'synthetic-token');
      auth.dispose();
      dio.close(force: true);
    },
  );

  test(
    'production provider retains deletion caller while keychain read is pending',
    () async {
      final secrets = _BlockingSecrets();
      final storage = SecureStorage(
        secrets: secrets,
        preferences: _EmptyPreferences(),
        namespace: 'profile-provider-lease',
      );
      await storage.saveToken('synthetic-token');
      final adapter = ScriptedAdapter()..enqueue(200, profile);
      final container = ProviderContainer(
        overrides: [
          secureStorageProvider.overrideWithValue(storage),
          appConfigProvider.overrideWithValue(
            AppConfig.parse(apiBaseUrl: 'https://fixture.invalid'),
          ),
        ],
      );
      final dio = container.read(dioProvider)..httpClientAdapter = adapter;
      addTearDown(() {
        container.dispose();
        dio.close(force: true);
      });
      final ready = Completer<void>();
      final subscription = container.listen(profileNotifierProvider, (_, next) {
        if (next.profile != null && !ready.isCompleted) ready.complete();
      }, fireImmediately: true);
      await ready.future;
      final notifier = container.read(profileNotifierProvider.notifier);
      adapter.enqueue(503, {'code': 'service_unavailable'});
      secrets.block = true;
      final deletion = notifier.deleteAccount();
      await secrets.started.future;
      subscription.close();
      await container.pump();
      expect(notifier.mounted, isTrue);
      secrets.release.complete();
      await deletion;
      expect(adapter.requests.where((r) => r.method == 'DELETE'), hasLength(1));
      expect(container.read(profileNotifierProvider).deletionPending, isTrue);
      await container.read(authNotifierProvider.notifier).logout();
      await container.pump();
    },
  );

  testWidgets(
    'failed deletion preparation allows renewal after keychain recovery',
    (tester) async {
      final secrets = _BlockingSecrets();
      final storage = SecureStorage(
        secrets: secrets,
        preferences: _EmptyPreferences(),
        namespace: 'profile-renewal-recovery',
      );
      var now = DateTime.utc(2026, 11, 30);
      String token(DateTime expiration) {
        String encode(Object value) => base64Url
            .encode(utf8.encode(jsonEncode(value)))
            .replaceAll('=', '');
        return '${encode({'alg': 'HS256'})}.${encode({'iss': 'dictai-auth-v2', 'aud': 'dictai-user', 'user_id': owner, 'exp': expiration.millisecondsSinceEpoch ~/ 1000})}.fixture';
      }

      await storage.saveToken(token(now.add(const Duration(minutes: 10))));
      final adapter = ScriptedAdapter();
      final dio = createDio(
        baseUrl: 'https://fixture.invalid',
        storage: storage,
      )..httpClientAdapter = adapter;
      final auth = AuthNotifier(AuthApi(dio), storage, now: () => now);
      addTearDown(() {
        auth.dispose();
        dio.close(force: true);
      });
      await auth.hasValidSession();
      secrets.failRead = true;
      await expectLater(
        auth.beginAccountDeletion(),
        throwsA(isA<AppException>()),
      );
      secrets.failRead = false;
      await auth.hasValidSession();
      adapter.enqueue(200, {'token': token(now.add(const Duration(days: 7)))});
      now = now.add(const Duration(minutes: 6));
      await tester.pump(const Duration(minutes: 6));
      expect(
        adapter.requests.where((r) => r.path == '/auth/refresh'),
        hasLength(1),
      );
      expect(auth.state.deletingAccount, isFalse);
    },
  );

  for (final queuedCas in [false, true]) {
    test(
      'deletion fences refresh and drains queued credential CAS=$queuedCas',
      () async {
        final secrets = _BlockingSecrets();
        final storage = SecureStorage(
          secrets: secrets,
          preferences: _EmptyPreferences(),
          namespace: 'profile-race-$queuedCas',
        );
        final now = DateTime.utc(2026, 11, 30);
        String token(DateTime expiration) {
          String encode(Object value) => base64Url
              .encode(utf8.encode(jsonEncode(value)))
              .replaceAll('=', '');
          return '${encode({'alg': 'HS256'})}.${encode({'iss': 'dictai-auth-v2', 'aud': 'dictai-user', 'user_id': owner, 'exp': expiration.millisecondsSinceEpoch ~/ 1000})}.fixture';
        }

        final old = token(now.add(const Duration(hours: 1)));
        final replacement = token(now.add(const Duration(days: 7)));
        await storage.saveToken(old);
        final adapter = ScriptedAdapter();
        late AuthNotifier auth;
        final dio = createDio(
          baseUrl: 'https://fixture.invalid',
          storage: storage,
          isDeletingCredential: (credential) =>
              auth.isDeletingCredential(credential),
        )..httpClientAdapter = adapter;
        final api = AuthApi(dio);
        auth = AuthNotifier(api, storage, now: () => now);
        final notifier = ProfileNotifier(
          api,
          storage,
          auth,
          clearLocalData: (_, __) async {},
        );
        addTearDown(() {
          notifier.dispose();
          auth.dispose();
          dio.close(force: true);
        });
        adapter.enqueue(200, profile);
        await notifier.load();
        final reply = adapter.defer();
        final refresh = auth.refreshSession();
        for (
          var i = 0;
          i < 100 && !adapter.requests.any((r) => r.path == '/auth/refresh');
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }
        secrets.block = true;
        late Future<void> deletion;
        if (queuedCas) {
          reply.complete(ScriptedAdapter.reply(200, {'token': replacement}));
          await secrets.started.future;
          deletion = notifier.deleteAccount();
        } else {
          deletion = notifier.deleteAccount();
          await secrets.started.future;
          reply.complete(ScriptedAdapter.reply(200, {'token': replacement}));
        }
        adapter.enqueue(200, {'status': 'deleted'});
        secrets.release.complete();
        await Future.wait([deletion, refresh]);
        expect(await storage.getToken(), isNull);
        expect(auth.state.deletingAccount, isFalse);
        expect(auth.state.status, AuthStatus.idle);
        expect(
          adapter.requests.last.headers['Authorization'],
          'Bearer ${queuedCas ? replacement : old}',
        );
      },
    );
  }
}

class DioHarness {
  DioHarness(ScriptedAdapter adapter) {
    dio = createDio(
      baseUrl: 'https://fixture.invalid',
      storage: storage,
      isDeletingCredential: (credential) =>
          auth.isDeletingCredential(credential),
    )..httpClientAdapter = adapter;
    api = AuthApi(dio);
    auth = AuthNotifier(api, storage);
  }
  final storage = const SecureStorage();
  late final Dio dio;
  late final AuthApi api;
  late final AuthNotifier auth;
  void close() {
    dio.close(force: true);
    if (auth.mounted) auth.dispose();
  }
}

class _BlockingSecrets implements SecretStore {
  final values = <String, String>{};
  bool block = false;
  bool failRead = false;
  final started = Completer<void>(), release = Completer<void>();
  @override
  Future<String?> read(String key) async {
    if (failRead) throw StateError('temporarily locked keychain');
    final value = values[key];
    if (block && key.endsWith('jwt_token')) {
      block = false;
      started.complete();
      await release.future;
    }
    return value;
  }

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

class _EmptyPreferences implements LegacyPreferences {
  @override
  Future<String?> read(String key) async => null;
  @override
  Future<void> write(String key, String value) async {}
  @override
  Future<void> delete(String key) async {}
}
