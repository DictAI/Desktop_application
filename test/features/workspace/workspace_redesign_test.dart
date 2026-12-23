import 'package:dict_ai/features/workspace/presentation/membership.dart';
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
import 'package:dict_ai/features/workspace/presentation/workspaces_screen.dart';
import 'package:dict_ai/shared/providers/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';

const _owner = '11111111-1111-4111-8111-111111111111';
const _other = '99999999-9999-4999-8999-999999999999';
String _id(int i) =>
    '22222222-2222-4222-8222-${(i + 1).toString().padLeft(12, '0')}';
const _names = [
  'Product & Design',
  'Sobrano Studio',
  'Research',
  'Engineering',
  'Customer Success',
  'Strategy',
  'Operations',
  'Shared workspace',
];

class _PreviewRecord extends RecordNotifier {
  _PreviewRecord()
    : super(
        captureFactory: (_) => throw StateError('No hardware'),
        session: () async => throw StateError('No uploads'),
      );
}

class _Adapter extends ScriptedAdapter {
  final spaces = [
    for (final (i, name) in _names.indexed)
      <String, Object>{
        'workspace_id': _id(i),
        'owner_user_id': i == _names.length - 1 ? _other : _owner,
        'name': name, 'created_at': '2026-12-01T10:00:00Z',
        // These are meeting contacts and must never be shown as membership.
        'contact_count': 99, 'contact_initials': ['Z'],
      },
  ];
  bool failMemberships = false;
  String? memberAvatar;
  bool failAction = false;
  Completer<void>? actionGate;
  final incoming = <Map<String, Object>>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (options.method == 'DELETE') {
      spaces.removeWhere(
        (w) => options.path == '/workspaces/${w['workspace_id']}',
      );
      return ScriptedAdapter.reply(200, {
        'message': 'workspace deleted successfully',
      });
    }
    if (options.method == 'PUT') {
      final w = spaces.firstWhere(
        (w) => options.path == '/workspaces/${w['workspace_id']}',
      );
      w['name'] = (options.data as Map)['name'] as String;
      return ScriptedAdapter.reply(200, w);
    }
    if (options.method == 'POST' && options.path.contains('/membership/')) {
      if (failAction) {
        return ScriptedAdapter.reply(503, {'error': 'unavailable'});
      }
      if (actionGate != null) await actionGate!.future;
      final item = incoming.firstWhere(
        (m) => m['id'] == (options.data as Map)['id'],
      );
      if (options.path.endsWith('/accept')) {
        item['role'] = 'accepted';
        item['member_count'] = 2;
      } else {
        incoming.remove(item);
      }
      return ScriptedAdapter.reply(204, null);
    }
    if (options.method != 'GET') {
      throw StateError('Unexpected ${options.method}');
    }
    if (options.path == '/workspaces/membership/inbox' && failMemberships) {
      return ScriptedAdapter.reply(503, {'error': 'unavailable'});
    }
    return ScriptedAdapter.reply(200, switch (options.path) {
      '/auth/me' => {
        'user_id': _owner,
        'email': 'owner@example.invalid',
        'display_name': 'Alex',
      },
      '/workspaces/' => {
        'data': spaces,
        'pagination': {
          'page': 1,
          'limit': 20,
          'total': spaces.length,
          'total_pages': 1,
        },
      },
      '/workspaces/membership/inbox' => [
        ...incoming,
        for (final (i, count) in [5, 2, 0, 3, 1, 0, 2].indexed)
          for (var member = count - 1; member >= 0; member--)
            {
              'id': '$i-$member',
              'workspace_id': _id(i),
              'workspace_name': _names[i],
              'display_name': [
                'Daria',
                'Mila',
                'Nikita',
                'Vera',
                'Yana',
              ][member],
              'role': 'member',
              if (member == 0 && memberAvatar != null)
                'avatar_png': memberAvatar!,
            },
      ],
      '/meetings/results' => {
        'data': [],
        'pagination': {'page': 1, 'limit': 20, 'total': 0, 'total_pages': 0},
      },
      final path when path.endsWith('/participants') => [],
      final path when path.startsWith('/workspaces/') => spaces.firstWhere(
        (w) => path == '/workspaces/${w['workspace_id']}',
      ),
      _ => throw StateError('Unexpected ${options.path}'),
    });
  }
}

void main() {
  setUp(resetStorageFakes);
  testWidgets(
    'Workspaces gestures, search, member data, fixed header, retained position and tab arena',
    (tester) async {
      reduceDecorativeMotion(tester);
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await tester.binding.setSurfaceSize(const Size(390, 844));
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
      tester.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
      final output = Platform.environment['WORKSPACES_CAPTURE_PATH'];
      if (output != null) {
        await tester.runAsync(() async {
          final fonts = <String, List<String>>{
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
          };
          for (final entry in fonts.entries) {
            final loader = FontLoader(entry.key);
            for (final path in entry.value) {
              loader.addFont(
                Future.value(
                  ByteData.sublistView(File(path).readAsBytesSync()),
                ),
              );
            }
            await loader.load();
          }
        });
      }
      String encode(Object data) =>
          base64Url.encode(utf8.encode(jsonEncode(data))).replaceAll('=', '');
      await const SecureStorage().saveToken(
        '${encode({'alg': 'HS256'})}.${encode({'iss': 'dictai-auth-v2', 'aud': 'dictai-user', 'user_id': _owner, 'exp': DateTime.now().add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000})}.fixture',
      );
      final directory = await tester.runAsync(
        () => Directory.systemTemp.createTemp('sobrano-workspaces-'),
      );
      final adapter = _Adapter();
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWithValue(
            AppConfig.parse(apiBaseUrl: 'https://fixture.invalid'),
          ),
          batchApplicationSupportDirectoryProvider.overrideWithValue(
            () async => directory!,
          ),
          recordNotifierProvider.overrideWith((_) => _PreviewRecord()),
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
        await tester.runAsync(() => directory!.delete(recursive: true));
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
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
      Finder card(String name) => find.widgetWithText(SobranoCard, name);
      final first = card(_names.first);
      final second = card(_names[1]);
      final header = find.descendant(
        of: find.byType(WorkspacesScreen),
        matching: find.text('Workspaces'),
      );
      final search = find.descendant(
        of: find.byType(WorkspacesScreen),
        matching: find.byType(TextField),
      );
      final plus = find.byTooltip('Create workspace');
      final bar = find.byKey(const ValueKey('bottom-navigation-capsule'));
      final list = find.byKey(const PageStorageKey('workspaces-list'));
      final headerPosition = tester.getRect(header);
      final searchPosition = tester.getRect(search);
      expect(searchPosition.height, tester.getRect(plus).height);
      final barPosition = tester.getRect(bar);
      final cardPosition = tester.getRect(first);
      expect(find.text('6 members'), findsOneWidget);
      expect(find.text('3 members'), findsWidgets);
      expect(find.text('1 member'), findsWidgets);
      expect(find.textContaining('99'), findsNothing);
      final faces = tester.widget<ContactFaces>(
        find.descendant(of: first, matching: find.byType(ContactFaces)),
      );
      expect(faces.labels, ['A', 'D', 'M', 'N']);
      expect(
        tester
            .widget<ContactFaces>(
              find.descendant(
                of: card(_names[2]),
                matching: find.byType(ContactFaces),
              ),
            )
            .labels,
        ['A'],
      );
      expect(faces.overlap, isTrue);
      expect(find.byTooltip('Retry invitations'), findsNothing);
      var frame = 0;
      Future<void> save(String name) async {
        if (output == null) return;
        await tester.runAsync(() async {
          final image =
              await (boundary.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final bytes = (await image.toByteData(
            format: ui.ImageByteFormat.png,
          ))!;
          File(
            '$output/$name.png',
          ).writeAsBytesSync(bytes.buffer.asUint8List());
          image.dispose();
        });
      }

      Future<void> step([int frames = 1]) async {
        for (var i = 0; i < frames; i++) {
          await tester.pump(const Duration(milliseconds: 33));
          if (Platform.environment['WORKSPACES_CAPTURE_STILLS_ONLY'] != '1') {
            await save('frame-${(frame++).toString().padLeft(4, '0')}');
          }
        }
      }

      Future<void> drag(Finder finder, double dx, {int steps = 10}) async {
        final gesture = await tester.startGesture(tester.getCenter(finder));
        for (var i = 0; i < steps; i++) {
          await gesture.moveBy(Offset(dx / steps, 0));
          await step();
        }
        await gesture.up();
        await step(10);
      }

      await save('workspaces');
      await step(10);
      // A small swipe should not trigger a destructive action.
      await drag(first, -20);
      expect(find.byTooltip('Delete workspace'), findsNothing);
      expect(adapter.requests.where((r) => r.method == 'DELETE'), isEmpty);
      // Follow the finger and remain open after releasing.
      await drag(first, -62);
      expect(tester.getRect(first).left, closeTo(cardPosition.left - 76, 1));
      expect(find.byTooltip('Delete workspace'), findsOneWidget);
      expect(
        router.routerDelegate.currentConfiguration.uri.path,
        '/workspaces',
      );
      await step(10);
      await drag(first, 60);
      expect(find.byTooltip('Delete workspace'), findsNothing);
      expect(tester.getRect(first), cardPosition);
      await drag(first, -62);
      await tester.tap(header);
      await step(10);
      expect(find.byTooltip('Delete workspace'), findsNothing);
      await drag(first, -62);
      await drag(second, 64);
      expect(find.byTooltip('Delete workspace'), findsNothing);
      expect(find.byTooltip('Rename workspace'), findsOneWidget);
      await step(10);
      await tester.tap(find.byTooltip('Rename workspace'));
      await step(10);
      expect(find.text('Rename Workspace'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('workspace-name-input')),
        'Studio team',
      );
      await tester.tap(find.text('Save'));
      await step(14);
      expect(card('Studio team'), findsOneWidget);
      expect(adapter.requests.where((r) => r.method == 'PUT'), hasLength(1));
      await drag(card('Studio team'), 225);
      expect(find.text('Rename Workspace'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await step(12);
      expect(adapter.requests.where((r) => r.method == 'PUT'), hasLength(1));
      expect(find.byTooltip('Rename workspace'), findsNothing);
      // Full delete still requires confirmation. Cancel preserves the card.
      await drag(first, -225);
      expect(find.text('Delete Product & Design?'), findsOneWidget);
      expect(adapter.requests.where((r) => r.method == 'DELETE'), isEmpty);
      await tester.tap(find.text('Cancel'));
      await step(12);
      expect(first, findsOneWidget);
      await drag(first, -62);
      await tester.tap(find.byTooltip('Delete workspace'));
      await step(10);
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await step(16);
      expect(first, findsNothing);
      expect(adapter.requests.where((r) => r.method == 'DELETE'), hasLength(1));
      await save('after-delete');
      // Search remains in place and closes an open card.
      await drag(card('Studio team'), 60);
      await tester.tap(search);
      await tester.enterText(search, 'shared');
      await tester.pumpAndSettle();
      expect(find.byTooltip('Rename workspace'), findsNothing);
      final shared = card('Shared workspace');
      expect(shared, findsOneWidget);
      // A foreign workspace is intentionally returned by the fixture to verify the UI guard.
      await drag(shared, -65);
      expect(find.byTooltip('Delete workspace'), findsNothing);
      expect(find.text('Delete Shared workspace?'), findsNothing);
      await tester.enterText(search, '');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(tester.getRect(header), headerPosition);
      expect(tester.getRect(search), searchPosition);
      await drag(card('Studio team'), 62);
      await tester.tap(find.byKey(const ValueKey('shell-tab-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('shell-tab-1')));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Rename workspace'), findsNothing);
      // Keep vertical scrolling confined to the list and save its position across tabs.
      await tester.drag(list, const Offset(0, -1000));
      await tester.pumpAndSettle();
      expect(tester.getRect(header), headerPosition);
      expect(tester.getRect(search), searchPosition);
      expect(tester.getRect(bar), barPosition);
      final last = card('Shared workspace');
      expect(tester.getRect(last).bottom, lessThan(tester.getRect(bar).top));
      final lastPosition = tester.getRect(last);
      // A swipe on the fixed header still navigates across the shell.
      await tester.dragFrom(headerPosition.center, const Offset(-240, 0));
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/results');
      await tester.tap(find.byKey(const ValueKey('shell-tab-1')));
      await tester.pumpAndSettle();
      expect(tester.getRect(last), lastPosition);
      expect(tester.getRect(header), headerPosition);
      expect(plus, findsOneWidget);
      // Invitation retry appears only on a real inbox failure and retries GET, never POST.
      tester.widget<CustomScrollView>(list).controller!.jumpTo(0);
      adapter.failMemberships = true;
      container.invalidate(membershipsProvider);
      await tester.pumpAndSettle();
      expect(find.text('Retry invitations'), findsNothing);
      expect(find.text('Members unavailable'), findsWidgets);
      final invitationsLink = find.text(
        'See who invited you to join their workspace',
      );
      final linkPosition = tester.getRect(invitationsLink);
      await tester.tap(invitationsLink);
      await tester.pumpAndSettle();
      expect(find.text('Retry invitations'), findsOneWidget);
      adapter.failMemberships = false;
      // A test asset proves that supplied bytes flow through the inbox into MemoryImage.
      // The visual capture above uses initials and never presents the asset as a person's photo.
      adapter.memberAvatar =
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGPQCc/4DwADiQHrJoLxBQAAAABJRU5ErkJggg==';
      final requestsBefore = adapter.requests.length;
      await tester.tap(find.text('Retry invitations'));
      await tester.pumpAndSettle();
      expect(find.text('Retry invitations'), findsNothing);
      expect(find.text('No invitations yet'), findsOneWidget);
      final dialog = find.byKey(const ValueKey('invitations-dialog'));
      final fixedRect = tester.getRect(dialog);
      await tester.tap(find.byTooltip('Close invitations'));
      await tester.pumpAndSettle();
      expect(
        adapter.requests
            .skip(requestsBefore)
            .map((r) => '${r.method} ${r.path}'),
        ['GET /workspaces/membership/inbox'],
      );
      final rendered = tester.widget<ContactFaces>(
        find.descendant(
          of: card('Studio team'),
          matching: find.byType(ContactFaces),
        ),
      );
      expect(rendered.images[1], isA<MemoryImage>());
      expect(rendered.labels, ['A', 'D', 'M']);
      for (var i = 0; i < 5; i++) {
        adapter.incoming.add({
          'id': 'invite-$i',
          'workspace_id': _id(20 + i),
          'workspace_name': 'Invited team $i',
          'display_name': 'Sender $i',
          'email': 'sender$i@example.invalid',
          'role': i == 4 ? 'accepted' : 'pending',
          'member_count': 2,
          'server_time': '2026-12-22T00:00:00Z',
          'expires_at': i == 3
              ? '2026-12-22T00:00:03Z'
              : '2026-12-29T00:00:00Z',
        });
      }
      await tester.tap(invitationsLink);
      await tester.pumpAndSettle();
      expect(tester.getRect(dialog), fixedRect);
      final modalTitle = find.descendant(
        of: dialog,
        matching: find.text('Invitations'),
      );
      final titleRect = tester.getRect(modalTitle);
      expect(find.text('sender0@example.invalid'), findsOneWidget);
      await save('invitations-modal');
      expect(
        find.descendant(of: dialog, matching: find.text('Invited team 4')),
        findsNothing,
      );
      final scroll = find.descendant(
        of: dialog,
        matching: find.byType(AnimatedList),
      );
      await tester.drag(scroll, const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(tester.getRect(modalTitle), titleRect);
      expect(tester.getRect(dialog), fixedRect);
      await tester.drag(scroll, const Offset(0, 400));
      await tester.pumpAndSettle();
      adapter.failAction = true;
      await tester.tap(
        find.descendant(of: dialog, matching: find.text('Accept')).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Invited team 0'), findsOneWidget);
      adapter.failAction = false;
      await tester.tap(
        find.descendant(of: dialog, matching: find.text('Accept')).first,
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: dialog, matching: find.text('Invited team 0')),
        findsNothing,
      );
      expect(tester.getRect(dialog), fixedRect);
      await tester.tap(
        find.descendant(of: dialog, matching: find.text('Decline')).first,
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: dialog, matching: find.text('Invited team 1')),
        findsNothing,
      );
      adapter.incoming.removeWhere((m) => m['id'] == 'invite-3');
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: dialog, matching: find.text('Invited team 3')),
        findsNothing,
      );
      expect(tester.getRect(dialog), fixedRect);
      // Closing and reopening during an in-flight POST must not allow a duplicate.
      adapter.actionGate = Completer<void>();
      final actionCount = adapter.requests
          .where((r) => r.path.endsWith('/membership/decline'))
          .length;
      await tester.tap(
        find.descendant(of: dialog, matching: find.text('Decline')).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Close invitations'));
      await tester.pumpAndSettle();
      await tester.tap(invitationsLink);
      await tester.pumpAndSettle();
      final declineButton = find
          .descendant(
            of: dialog,
            matching: find.widgetWithText(OutlinedButton, 'Decline'),
          )
          .first;
      expect(tester.widget<OutlinedButton>(declineButton).onPressed, isNull);
      expect(
        adapter.requests
            .where((r) => r.path.endsWith('/membership/decline'))
            .length,
        actionCount + 1,
      );
      adapter.actionGate!.complete();
      adapter.actionGate = null;
      await tester.pumpAndSettle();
      expect(find.text('No invitations yet'), findsOneWidget);
      await save('invitations-empty');
      expect(tester.getRect(dialog), fixedRect);
      await tester.tapAt(const Offset(2, 2));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(tester.getRect(invitationsLink), linkPosition);
      await tester.enterText(search, 'Invited team 0');
      await tester.pumpAndSettle();
      expect(card('Invited team 0'), findsOneWidget);
      expect(find.text('2 members'), findsOneWidget);
      await tester.longPress(card('Invited team 0'));
      await tester.pumpAndSettle();
      expect(find.text('Leave workspace'), findsOneWidget);
      await tester.tap(find.text('Leave workspace'));
      await tester.pumpAndSettle();
      expect(card('Invited team 0'), findsNothing);
      expect(
        adapter.requests.where((r) => r.path.endsWith('/membership/leave')),
        hasLength(1),
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.enterText(search, '');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.binding.setSurfaceSize(const Size(320, 568));
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      adapter.incoming.add({
        'id': 'long-invitation',
        'workspace_id': _id(40),
        'workspace_name':
            'A very long workspace name that should remain readable on a smaller iPhone',
        'display_name': 'A very long sender name that may be truncated',
        'email': 'very.long.email.address@example.invalid',
        'role': 'pending',
      });
      await tester.pumpAndSettle();
      await tester.tap(invitationsLink);
      await tester.pumpAndSettle();
      expect(dialog, findsOneWidget);
      expect(tester.getRect(dialog).bottom, lessThanOrEqualTo(568));
      expect(
        find.descendant(of: dialog, matching: find.text('Accept')),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Close invitations'));
      await tester.pumpAndSettle();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      expect(tester.takeException(), isNull);
      if (output != null) {
        File('$output/frame-count.txt').writeAsStringSync('$frame');
      }
    },
  );
}
