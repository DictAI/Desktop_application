import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_colors.dart';
import '../error/app_exception.dart';
import 'system_notice.dart';
import '../../shared/providers/providers.dart';
import '../../features/auth/presentation/auth_notifier.dart';
import '../../features/record/presentation/record_exit_guard.dart';
import '../../features/record/presentation/record_notifier.dart';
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
      accent: Color(0xFFBEAAFF),
    ),
    _NavItem(
      icon: Icons.folder_open_rounded,
      label: 'Workspaces',
      path: '/workspaces',
      accent: Color(0xFF9D9AFF),
    ),
    _NavItem(
      icon: Icons.description_rounded,
      label: 'Results',
      path: '/results',
      accent: Color(0xFFB7A4FF),
    ),
    _NavItem(
      icon: Icons.person_outline_rounded,
      label: 'Profile',
      path: '/profile',
      accent: Color(0xFFBEAAFF),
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
              shell = Scaffold(
                backgroundColor: Colors.transparent,
                appBar: AppBar(
                  automaticallyImplyLeading: false,
                  leading: index >= 0 && location != _items[index].path
                      ? BackButton(onPressed: () => context.pop())
                      : null,
                  title: const Text('Sobrano'),
                  centerTitle: false,
                  backgroundColor: Colors.transparent,
                  surfaceTintColor: Colors.transparent,
                  actions: [_LogoutButton(ref: ref, compact: true)],
                ),
                body: SafeArea(top: false, bottom: false, child: child),
                bottomNavigationBar: _BottomNavigation(
                  items: _items,
                  selectedIndex: selectedIndex,
                  onSelected: (index) {
                    if (deleting) return;
                    // Повторное нажатие сохраняет detail route и workspace query.
                    if (index != selectedIndex) context.go(_items[index].path);
                  },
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
              decoration: const BoxDecoration(
                gradient: AppColors.atmosphereGradient,
              ),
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
    ref.listen(recordNotifierProvider, (previous, next) {
      if (next.errorMessage case final error?
          when error != previous?.errorMessage) {
        notices?.show(error);
      } else if (next.status == RecordStatus.accepted &&
          previous?.status != RecordStatus.accepted) {
        notices?.show(
          'The server accepted the WAV file. The result will appear after processing.',
          positive: true,
        );
      }
    });
    return ResultReadyNoticeHost(child: child);
  }
}

const _navLavender = Color(0xFFC9C3FF);
const _navLabelMuted = Color(0xFFADA6D3);
const _navMotion = Duration(milliseconds: 360);
final _navInteractionOverlay = WidgetStateProperty.resolveWith<Color>((states) {
  if (states.contains(WidgetState.focused) &&
      !states.contains(WidgetState.pressed)) {
    return AppColors.accentSubtle;
  }
  return Colors.transparent;
});

class _BottomNavigation extends StatelessWidget {
  const _BottomNavigation({
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<_NavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(36),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                child: DecoratedBox(
                  key: const ValueKey('bottom-navigation-surface'),
                  decoration: const ShapeDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x419D90C9), Color(0x30585A83)],
                    ),
                    shape: StadiumBorder(
                      side: BorderSide(color: Color(0x56CEC1F7), width: 0.8),
                    ),
                  ),
                  child: Stack(
                    children: [
                      NavigationBar(
                        elevation: 0,
                        height: SystemNoticeHost.mobileNavigationHeight - 14,
                        backgroundColor: Colors.transparent,
                        indicatorColor: Colors.transparent,
                        overlayColor: _navInteractionOverlay,
                        selectedIndex: selectedIndex,
                        labelBehavior:
                            NavigationDestinationLabelBehavior.alwaysHide,
                        onDestinationSelected: onSelected,
                        destinations: [
                          for (final (index, item) in items.indexed)
                            NavigationDestination(
                              icon: _NavGlyph(
                                item: item,
                                isActive: index == selectedIndex,
                              ),
                              label: item.label,
                              tooltip: item.label,
                            ),
                        ],
                      ),
                      PositionedDirectional(
                        start: 0,
                        end: 0,
                        bottom: 9,
                        child: IgnorePointer(
                          child: AnimatedAlign(
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : _navMotion,
                            curve: Curves.easeInOutCubic,
                            alignment: AlignmentDirectional(
                              2 * selectedIndex / (items.length - 1) - 1,
                              0,
                            ),
                            child: FractionallySizedBox(
                              widthFactor: 1 / items.length,
                              child: const Center(
                                child: DecoratedBox(
                                  key: ValueKey('bottom-navigation-indicator'),
                                  decoration: BoxDecoration(
                                    color: Color(0xFF918AB8),
                                    shape: BoxShape.circle,
                                  ),
                                  child: SizedBox.square(dimension: 5),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavGlyph extends StatelessWidget {
  const _NavGlyph({required this.item, required this.isActive});

  final _NavItem item;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: isActive ? 1.0 : 0.0),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : _navMotion,
      curve: const Interval(0.18, 0.92, curve: Curves.easeInOutCubic),
      builder: (context, progress, _) => SizedBox(
        width: 46,
        height: 48,
        child: Center(
          child: Transform.translate(
            offset: Offset(0, -6 * progress),
            child: Stack(
              alignment: Alignment.center,
              children: [
                const SizedBox.square(dimension: 46),
                if (progress > 0)
                  DecoratedBox(
                    key: ValueKey((item.icon, 'glow')),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          item.accent.withValues(alpha: progress * 0.40),
                          AppColors.accent.withValues(alpha: progress * 0.21),
                          AppColors.accent.withValues(alpha: 0),
                        ],
                        stops: const [0, 0.46, 1],
                      ),
                    ),
                    child: const SizedBox.square(dimension: 46),
                  ),
                Icon(
                  item.icon,
                  size: 32 + 4 * progress,
                  color: Color.lerp(_navLabelMuted, item.accent, progress),
                  shadows: progress == 0
                      ? null
                      : [
                          Shadow(
                            color: AppColors.accent.withValues(alpha: progress),
                            blurRadius: 19,
                          ),
                          Shadow(
                            color: item.accent.withValues(
                              alpha: progress * 0.85,
                            ),
                            blurRadius: 8,
                          ),
                        ],
                ),
              ],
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
        color: const Color(0xFF211E34),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0x33C9C3FF)),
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
  final bool compact;

  const _LogoutButton({required this.ref, this.compact = false});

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

    if (compact) {
      return IconButton(
        tooltip: 'Log out',
        onPressed: logout,
        icon: const Icon(Icons.logout_rounded),
      );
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
