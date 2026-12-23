import '../../features/auth/presentation/profile_notifier.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_colors.dart';
import '../error/app_exception.dart';
import 'system_notice.dart';
import 'tab_transition.dart';
import '../../shared/providers/providers.dart';
import '../../features/auth/presentation/auth_notifier.dart';
import '../../features/record/presentation/record_exit_guard.dart';
import '../../features/record/presentation/record_notifier.dart';
import '../../features/record/presentation/recording_notices.dart';
import '../../features/results/presentation/result_ready_notice.dart';

/// На iOS и узких окнах разделы доступны через нижнюю панель.
class MainShell extends ConsumerWidget {
  final Widget child;
  const MainShell({super.key, required this.child});

  static const _items = [
    _NavItem(
      icon: Icons.mic_rounded,
      label: 'Record',
      path: '/record',
      accent: Color(0xFFA6F2E3),
    ),
    _NavItem(
      icon: Icons.folder_open_rounded,
      label: 'Workspaces',
      path: '/workspaces',
      accent: Color(0xFFA6F2E3),
    ),
    _NavItem(
      icon: Icons.description_rounded,
      label: 'Results',
      path: '/results',
      accent: Color(0xFFA6F2E3),
    ),
    _NavItem(
      icon: Icons.person_outline_rounded,
      label: 'Profile',
      path: '/profile',
      accent: Color(0xFFA6F2E3),
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = GoRouter.of(context);
    final deleting = ref.watch(authNotifierProvider).deletingAccount;

    final noticeHost = SystemNoticeHost.of(context);
    final layout = ListenableBuilder(
      listenable: router.routerDelegate,
      builder: (context, _) {
        final location = router.routerDelegate.currentConfiguration.uri.path;
        return LayoutBuilder(
          builder: (context, constraints) {
            final mobile =
                Theme.of(context).platform == TargetPlatform.iOS ||
                constraints.maxWidth < 600;
            final Widget shell;
            if (mobile) {
              final index = _items.indexWhere((item) => item.matches(location));
              final selectedIndex = index < 0 ? 0 : index;
              void navigate(int target) {
                if (deleting || target == selectedIndex) return;
                final navigation = child;
                if (navigation is StatefulNavigationShell) {
                  navigation.goBranch(target);
                } else {
                  context.go(_items[target].path);
                }
              }

              shell = TabMotionHost(
                index: selectedIndex,
                count: _items.length,
                canSwipe:
                    !deleting &&
                    child is StatefulNavigationShell &&
                    MediaQuery.viewInsetsOf(context).bottom == 0,
                onNavigate: navigate,
                builder: (context, motion) => Scaffold(
                  backgroundColor: Colors.transparent,
                  appBar: AppBar(
                    titleSpacing: 16,
                    automaticallyImplyLeading: false,
                    leading: index >= 0 && location != _items[index].path
                        ? BackButton(onPressed: () => context.pop())
                        : null,
                    title: Consumer(
                      builder: (context, ref, _) {
                        final user = ref.watch(
                          profileNotifierProvider.select((s) => s.profile),
                        );
                        return LayoutBuilder(
                          builder: (context, constraints) => Row(
                            children: [
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: constraints.maxWidth * 0.52,
                                ),
                                child: const Text(
                                  'Sobrano',
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontFamily: 'Manrope',
                                    fontSize: 19,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: AnimatedBuilder(
                                    animation: motion,
                                    builder: (context, child) {
                                      final opacity = (3 - motion.position)
                                          .clamp(0.0, 1.0);
                                      final hidden = opacity == 0;
                                      return IgnorePointer(
                                        ignoring: hidden,
                                        child: ExcludeSemantics(
                                          excluding: hidden,
                                          child: ExcludeFocus(
                                            excluding: hidden,
                                            child: Opacity(
                                              key: const ValueKey(
                                                'shell-profile-opacity',
                                              ),
                                              opacity: opacity,
                                              child: child,
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                    child: Tooltip(
                                      message: 'Open profile',
                                      child: TextButton(
                                        onPressed:
                                            deleting || selectedIndex == 3
                                            ? null
                                            : () {
                                                final navigation = child;
                                                if (navigation
                                                    is StatefulNavigationShell) {
                                                  navigation.goBranch(3);
                                                } else {
                                                  context.go('/profile');
                                                }
                                              },
                                        style: TextButton.styleFrom(
                                          foregroundColor:
                                              AppColors.textPrimary,
                                          disabledForegroundColor:
                                              AppColors.textPrimary,
                                          padding: EdgeInsets.zero,
                                          alignment: Alignment.centerRight,
                                          minimumSize: const Size(44, 48),
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                          splashFactory: NoSplash.splashFactory,
                                          overlayColor: Colors.transparent,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Flexible(
                                              child: Text(
                                                user?.label ?? '',
                                                key: const ValueKey(
                                                  'shell-profile-name',
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontFamily: 'Manrope',
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            CircleAvatar(
                                              key: const ValueKey(
                                                'shell-profile-avatar',
                                              ),
                                              foregroundImage:
                                                  user?.avatar == null
                                                  ? null
                                                  : MemoryImage(user!.avatar!),
                                              radius: 17,
                                              backgroundColor:
                                                  AppColors.surfaceElevated,
                                              child: const Icon(
                                                Icons.person_rounded,
                                                color: AppColors.accent,
                                                size: 21,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    centerTitle: false,
                    backgroundColor: Colors.black,
                    surfaceTintColor: Colors.transparent,
                    scrolledUnderElevation: 0,
                  ),
                  body: SafeArea(
                    top: false,
                    bottom: false,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        child,
                        const _NavigationEdge(top: true),
                        const _NavigationEdge(top: false),
                      ],
                    ),
                  ),
                  bottomNavigationBar: ColoredBox(
                    color: Colors.black,
                    child: _SobranoTabBar(
                      items: _items,
                      selectedIndex: selectedIndex,
                      motion: motion,
                      onSelected: (index) {
                        motion.cancelDrag(
                          animate: !MediaQuery.disableAnimationsOf(context),
                        );
                        navigate(index);
                      },
                    ),
                  ),
                ),
              );
            } else {
              shell = Scaffold(
                backgroundColor: Colors.transparent,
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      _Sidebar(items: _items, currentPath: location, ref: ref),
                      const SizedBox(width: 16),
                      Expanded(child: child),
                    ],
                  ),
                ),
              );
            }
            return DecoratedBox(
              key: const ValueKey('app-shell-background'),
              decoration: location == '/record'
                  ? const BoxDecoration(color: Colors.black)
                  : const BoxDecoration(gradient: AppColors.atmosphereGradient),
              child: shell,
            );
          },
        );
      },
    );
    final content = _ShellNotices(child: layout);
    return noticeHost == null ? SystemNoticeHost(child: content) : content;
  }
}

/// Blend the reserved navigation surfaces into the body without moving
/// the header, tab bar, scrolling viewport or their hit targets.
class _NavigationEdge extends StatelessWidget {
  const _NavigationEdge({required this.top});
  final bool top;

  @override
  Widget build(BuildContext context) => Positioned(
    top: top ? 0 : null,
    bottom: top ? null : 0,
    left: 0,
    right: 0,
    height: 18,
    child: IgnorePointer(
      key: top ? null : const ValueKey('shell-bottom-navigation-edge'),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: top ? Alignment.topCenter : Alignment.bottomCenter,
            end: top ? Alignment.bottomCenter : Alignment.topCenter,
            colors: const [Colors.black, Color(0x00000000)],
          ),
        ),
      ),
    ),
  );
}

class _ShellNotices extends ConsumerWidget {
  const _ShellNotices({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notices = SystemNoticeHost.of(context);
    ref.listen(batchSessionProvider, (previous, next) {
      // Account deletion deliberately closes the ordinary batch session while
      // preserving its signed DELETE retry identity. This is not auth expiry.
      if (ref.read(authNotifierProvider).deletingAccount) {
        notices?.clear();
        return;
      }
      final oldSession = previous?.asData?.value;
      if (oldSession != null && oldSession != next.asData?.value) {
        notices?.clear();
      }
      if (next.hasError && !identical(previous?.error, next.error)) {
        final error = next.error;
        notices?.show(
          error is AppException
              ? error.message
              : 'Could not load session data.',
        );
      }
    });
    ref.listen(authNotifierProvider, (_, next) {
      if (next.deletingAccount ||
          next.status == AuthStatus.idle ||
          next.status == AuthStatus.expired) {
        notices?.clear();
      }
    });
    return RecordingNotices(child: ResultReadyNoticeHost(child: child));
  }
}

const _navLavender = Color(0xFFA6F2E3);
const _navLabelMuted = Color(0xFFB0B1B8);

final _navInteractionOverlay = WidgetStateProperty.resolveWith<Color>((states) {
  if (states.contains(WidgetState.focused) &&
      !states.contains(WidgetState.pressed)) {
    return AppColors.accentSubtle;
  }
  return Colors.transparent;
});

/// A single capsule moves behind the four fixed hit targets.
class _SobranoTabBar extends StatelessWidget {
  const _SobranoTabBar({
    required this.items,
    required this.selectedIndex,
    required this.motion,
    required this.onSelected,
  });

  final List<_NavItem> items;
  final int selectedIndex;
  final TabMotionController motion;
  final ValueChanged<int> onSelected;

  static const _track = Color(0xFF1C1C1E);
  static const _selectedPill = Color(0xFF000000);
  static const _selectedInk = Color(0xFFA7F2E4);
  static const _inactiveIcon = Color(0xFFFFFFFF);
  static const _inactiveLabel = Color(0xFFE5E5E5);
  static const _tabHeight = 60.0;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      minimum: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
        child: Align(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: DecoratedBox(
              key: const ValueKey('bottom-navigation-capsule'),
              decoration: BoxDecoration(
                color: _track,
                borderRadius: BorderRadius.circular(33),
              ),
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    const labelStyle = TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    );
                    final width = constraints.maxWidth / items.length;
                    return AnimatedBuilder(
                      animation: motion,
                      builder: (context, _) {
                        final pill = Rect.fromLTWH(
                          motion.position * width,
                          0,
                          width,
                          _tabHeight,
                        );
                        return SizedBox(
                          height: _tabHeight,
                          child: Stack(
                            children: [
                              Positioned.fromRect(
                                key: const ValueKey(
                                  'bottom-navigation-indicator',
                                ),
                                rect: pill,
                                child: const DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: _selectedPill,
                                    borderRadius: BorderRadius.all(
                                      Radius.circular(_tabHeight / 2),
                                    ),
                                  ),
                                ),
                              ),
                              Row(
                                children: [
                                  for (var i = 0; i < items.length; i++)
                                    SizedBox(
                                      width: width,
                                      height: _tabHeight,
                                      child: Semantics(
                                        selected: i == selectedIndex,
                                        button: true,
                                        child: TextButton(
                                          key: ValueKey('shell-tab-$i'),
                                          onPressed: () => onSelected(i),
                                          style: TextButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 3,
                                            ),
                                            minimumSize: Size.zero,
                                            tapTargetSize: MaterialTapTargetSize
                                                .shrinkWrap,
                                            splashFactory:
                                                NoSplash.splashFactory,
                                            overlayColor: Colors.transparent,
                                          ),
                                          child: Builder(
                                            builder: (context) {
                                              // The same traveling rectangle drives the ink.
                                              // During a fast retarget, the colors follow its
                                              // actual overlap, not a second animation.
                                              final overlap =
                                                  (pill
                                                              .intersect(
                                                                Rect.fromLTWH(
                                                                  i * width,
                                                                  0,
                                                                  width,
                                                                  _tabHeight,
                                                                ),
                                                              )
                                                              .width /
                                                          width)
                                                      .clamp(0.0, 1.0);
                                              return Column(
                                                mainAxisSize: MainAxisSize.min,
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Icon(
                                                    switch (items[i].path) {
                                                      '/workspaces' =>
                                                        Icons.folder_rounded,
                                                      '/profile' =>
                                                        Icons.person_rounded,
                                                      _ => items[i].icon,
                                                    },
                                                    size: 26,
                                                    color: Color.lerp(
                                                      _inactiveIcon,
                                                      _selectedInk,
                                                      overlap,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 3),
                                                  SizedBox(
                                                    height: 18,
                                                    width: double.infinity,
                                                    child: FittedBox(
                                                      fit: BoxFit.scaleDown,
                                                      child: Text(
                                                        items[i].label,
                                                        maxLines: 1,
                                                        style: labelStyle
                                                            .copyWith(
                                                              color: Color.lerp(
                                                                _inactiveLabel,
                                                                _selectedInk,
                                                                overlap,
                                                              ),
                                                            ),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              );
                                            },
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  final List<_NavItem> items;
  final String currentPath;
  final WidgetRef ref;

  const _Sidebar({
    required this.items,
    required this.currentPath,
    required this.ref,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 220,
      decoration: BoxDecoration(
        color: const Color(0xFF19191B),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0x0029292C)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.accentSubtle,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.mic_rounded,
                    color: AppColors.accent,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  'Sobrano',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Column(
              children: items.map((item) {
                final isActive = item.matches(currentPath);
                return _NavButton(item: item, isActive: isActive);
              }).toList(),
            ),
          ),

          const Spacer(),

          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 16),
            child: _LogoutButton(ref: ref),
          ),
        ],
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  final _NavItem item;
  final bool isActive;

  const _NavButton({required this.item, required this.isActive});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          overlayColor: _navInteractionOverlay,
          borderRadius: BorderRadius.circular(14),
          onTap: () => context.go(item.path),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              children: [
                Icon(
                  item.icon,
                  size: 18,
                  color: isActive ? _navLavender : _navLabelMuted,
                  shadows: isActive
                      ? const [Shadow(color: AppColors.accent, blurRadius: 13)]
                      : null,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isActive ? _navLavender : _navLabelMuted,
                      fontWeight: isActive
                          ? FontWeight.w600
                          : FontWeight.normal,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LogoutButton extends StatelessWidget {
  final WidgetRef ref;
  const _LogoutButton({required this.ref});

  @override
  Widget build(BuildContext context) {
    Future<void> logout() async {
      final recording = ref.exists(recordNotifierProvider)
          ? ref.read(recordNotifierProvider.notifier)
          : null;
      final revision = recording?.recordingRevision;
      if (Theme.of(context).platform == TargetPlatform.iOS &&
          !await ref.read(recordExitGuardProvider).canLeave(context)) {
        return;
      }
      if (!context.mounted) return;
      if (recording != null &&
          (!recording.mounted || revision != recording.recordingRevision)) {
        return;
      }
      await ref.read(authNotifierProvider.notifier).logout();
      if (context.mounted) context.go('/login');
    }

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: logout,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              Icon(
                Icons.logout_rounded,
                size: 18,
                color: AppColors.textSecondary,
              ),
              SizedBox(width: 10),
              Text(
                'Log out',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem {
  final IconData icon;
  final String label;
  final String path;
  final Color accent;
  const _NavItem({
    required this.icon,
    required this.label,
    required this.path,
    required this.accent,
  });

  bool matches(String location) =>
      location == path || location.startsWith('$path/');
}
