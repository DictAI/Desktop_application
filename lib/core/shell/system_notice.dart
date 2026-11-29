import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme/app_colors.dart';
import '../theme/glass_widgets.dart';

class SystemNoticeHost extends StatefulWidget {
  const SystemNoticeHost({super.key, required this.child});

  final Widget child;
  static const mobileNavigationHeight = 76.0;

  static SystemNoticeHostState? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_NoticeScope>()?.state;

  @override
  State<SystemNoticeHost> createState() => SystemNoticeHostState();
}

class SystemNoticeHostState extends State<SystemNoticeHost> {
  _Notice? _notice;
  Timer? _timer;
  int _displayRevision = 0;
  Object? _blockedAction;
  final _active = ValueNotifier(false);
  ValueListenable<bool> get active => _active;

  void show(
    String message, {
    bool positive = false,
    Object? id,
    Key? noticeKey,
    bool actionEnabled = true,
    VoidCallback? onOpen,
    VoidCallback? onDismiss,
    VoidCallback? onReplaced,
    String? dismissLabel,
    Duration duration = const Duration(seconds: 5),
  }) {
    final notice = _Notice(
      message: message,
      positive: positive,
      id: id ?? Object(),
      key: noticeKey,
      onOpen: onOpen,
      onDismiss: onDismiss,
      onReplaced: onReplaced,
      dismissLabel: dismissLabel,
    );
    _duringIdle(() {
      _timer?.cancel();
      final previous = _notice;
      setState(() {
        _notice = notice;
        _blockedAction = actionEnabled ? null : notice.id;
      });
      _active.value = true;
      previous?.onReplaced?.call();
      _timer = Timer(duration, () => hide(id: notice.id, acknowledge: true));
    });
  }

  void hide({Object? id, bool acknowledge = false}) => _duringIdle(() {
    final notice = _notice;
    if (notice == null || id != null && notice.id != id) return;
    _timer?.cancel();
    setState(() => _notice = null);
    _active.value = false;
    if (acknowledge) notice.onDismiss?.call();
  });

  void setActionEnabled(Object id, bool enabled) => _duringIdle(() {
    if (_notice?.id != id) return;
    final blocked = enabled ? null : id;
    if (_blockedAction != blocked) setState(() => _blockedAction = blocked);
  });

  void clear() => _duringIdle(() {
    _timer?.cancel();
    setState(() {
      _notice = null;
      _displayRevision++;
    });
    _active.value = false;
  });

  void _duringIdle(VoidCallback action) {
    final scheduler = SchedulerBinding.instance;
    if (scheduler.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      scheduler.addPostFrameCallback((_) {
        if (mounted) action();
      });
    } else if (mounted) {
      action();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _active.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final mobile =
        Theme.of(context).platform == TargetPlatform.iOS ||
        media.size.width < 600;
    final navigation = mobile ? SystemNoticeHost.mobileNavigationHeight : 0.0;
    final bottom =
        12.0 +
        math.max(
          media.viewInsets.bottom,
          media.viewPadding.bottom + navigation,
        );
    final animation = media.disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 380);
    final notice = _notice;
    return _NoticeScope(
      state: this,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          widget.child,
          Positioned(
            bottom: bottom,
            left: 16,
            right: 16,
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 360,
                  maxHeight: math.max(0, media.size.height - bottom - 12),
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: AnimatedSwitcher(
                    key: ValueKey(_displayRevision),
                    duration: animation,
                    layoutBuilder: (current, previous) => Stack(
                      alignment: Alignment.bottomCenter,
                      children: [...previous, ?current],
                    ),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) {
                      return AnimatedBuilder(
                        animation: animation,
                        child: child,
                        builder: (context, child) => IgnorePointer(
                          ignoring: animation.status == AnimationStatus.reverse,
                          child: ExcludeSemantics(
                            excluding:
                                animation.status == AnimationStatus.reverse,
                            child: FadeTransition(
                              opacity: animation,
                              child: child,
                            ),
                          ),
                        ),
                      );
                    },
                    child: notice == null
                        ? const SizedBox.shrink()
                        : _NoticeCard(
                            key: ObjectKey(notice),
                            notice: notice,
                            interactive:
                                _blockedAction != notice.id &&
                                (notice.onOpen != null ||
                                    notice.dismissLabel != null),
                            dismiss: () =>
                                hide(id: notice.id, acknowledge: true),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({
    required super.key,
    required this.notice,
    required this.interactive,
    required this.dismiss,
  });

  final _Notice notice;
  final bool interactive;
  final VoidCallback dismiss;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: !interactive,
    child: SingleChildScrollView(
      primary: false,
      child: Semantics(
        liveRegion: true,
        container: true,
        child: GlassSurface(
          key: notice.key,
          highlight: notice.positive ? AppColors.success : glassError,
          child: Row(
            children: [
              Expanded(
                child: notice.onOpen == null
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          notice.message,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      )
                    : TextButton(
                        onPressed: notice.onOpen,
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.textPrimary,
                          overlayColor: AppColors.accent,
                          shape: const StadiumBorder(),
                        ),
                        child: Text(
                          notice.message,
                          textAlign: TextAlign.center,
                        ),
                      ),
              ),
              if (notice.dismissLabel case final label?)
                Semantics(
                  label: label,
                  child: IconButton(
                    color: AppColors.textPrimary,
                    style: IconButton.styleFrom(
                      highlightColor: AppColors.accentSubtle,
                    ),
                    onPressed: dismiss,
                    icon: const Icon(Icons.close_rounded),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _NoticeScope extends InheritedWidget {
  const _NoticeScope({required this.state, required super.child});

  final SystemNoticeHostState state;

  @override
  bool updateShouldNotify(_NoticeScope oldWidget) => state != oldWidget.state;
}

class _Notice {
  const _Notice({
    required this.message,
    required this.positive,
    required this.id,
    this.key,
    this.onOpen,
    this.onDismiss,
    this.onReplaced,
    this.dismissLabel,
  });

  final String message;
  final bool positive;
  final Object id;
  final Key? key;
  final VoidCallback? onOpen;
  final VoidCallback? onDismiss;
  final VoidCallback? onReplaced;
  final String? dismissLabel;
}
