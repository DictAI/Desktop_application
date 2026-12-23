import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../shell/main_shell.dart';
import '../shell/tab_transition.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/email_activation_screen.dart';
import '../../features/auth/presentation/profile_screen.dart';
import '../../features/record/presentation/record_exit_guard.dart';
import '../../features/record/presentation/record_screen.dart';
import '../../features/workspace/presentation/workspaces_screen.dart';
import '../../features/workspace/presentation/workspace_detail_screen.dart';
import '../../features/workspace/presentation/workspace_notifier.dart';
import '../../features/results/presentation/results_screen.dart';
import '../../features/results/presentation/result_detail_screen.dart';
import '../../features/auth/presentation/auth_notifier.dart';
import 'auth_listenable.dart';
import '../../features/workspace/data/dto/workspace_dto.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final recordNavigatorKey = GlobalKey<NavigatorState>();
  return GoRouter(
    initialLocation: '/record',
    refreshListenable: AuthListenable(ref),
    redirect: (context, state) async {
      final hasToken = await ref
          .read(authNotifierProvider.notifier)
          .hasValidSession();
      final onLogin = state.matchedLocation == '/login';

      final onVerification = state.matchedLocation == '/verify-email';
      final pending = ref.read(authNotifierProvider).pending;
      if (!hasToken && onVerification && pending == null) return '/login';
      if (!hasToken && !onLogin && !onVerification) return '/login';
      if (hasToken &&
          ref.read(authNotifierProvider).deletingAccount &&
          state.matchedLocation != '/profile') {
        return '/profile';
      }
      if (hasToken && (onLogin || onVerification)) return '/record';
      final workspaceId = state.pathParameters['workspaceId'];
      if (hasToken &&
          workspaceId != null &&
          ref.read(deletedWorkspaceIdsProvider).contains(workspaceId)) {
        return '/workspaces';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (_, __) => const LoginScreen(),
        onExit: (_) {
          final auth = ref.read(authNotifierProvider.notifier);
          if (ref.read(authNotifierProvider).pending == null &&
              ref.read(authNotifierProvider).status == AuthStatus.loading) {
            auth.cancelActivation();
          }
          return true;
        },
      ),
      GoRoute(
        path: '/verify-email',
        builder: (_, __) => const EmailActivationScreen(),
      ),
      StatefulShellRoute(
        builder: (_, __, shell) => MainShell(child: shell),
        navigatorContainerBuilder: (_, shell, children) => TabTransition(
          index: shell.currentIndex,
          loaded: [
            for (var i = 0; i < shell.route.branches.length; i++)
              i == shell.currentIndex ||
                  shell.route.branches[i].navigatorKey.currentState != null,
          ],
          children: children,
        ),
        branches: [
          StatefulShellBranch(
            navigatorKey: recordNavigatorKey,
            routes: [
              GoRoute(
                path: '/record',
                onExit: (context) => ref
                    .read(recordExitGuardProvider)
                    .canLeave(recordNavigatorKey.currentContext ?? context),
                pageBuilder: (_, state) => NoTransitionPage(
                  child: RecordScreen(
                    workspaceId: state.uri.queryParameters['workspaceId'],
                    workspace: state.extra is WorkspaceDto
                        ? state.extra as WorkspaceDto
                        : null,
                  ),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/workspaces',
                pageBuilder: (_, __) =>
                    const NoTransitionPage(child: WorkspacesScreen()),
                routes: [
                  GoRoute(
                    path: ':workspaceId',
                    pageBuilder: (_, state) => NoTransitionPage(
                      child: WorkspaceDetailScreen(
                        workspaceId: state.pathParameters['workspaceId']!,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/results',
                pageBuilder: (context, _) => NoTransitionPage(
                  child: ResultsScreen(
                    onOpen: (audioId, jobId) =>
                        context.go(resultDetailLocation(audioId, jobId: jobId)),
                  ),
                ),
                routes: [
                  GoRoute(
                    path: ':audioId',
                    pageBuilder: (_, state) => CupertinoPage(
                      key: state.pageKey,
                      child: ResultDetailScreen(
                        audioId: state.pathParameters['audioId']!,
                        jobId: state.uri.queryParameters['job_id'],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                pageBuilder: (_, __) =>
                    const NoTransitionPage(child: ProfileScreen()),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});
