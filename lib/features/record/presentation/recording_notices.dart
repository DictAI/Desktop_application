import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shell/system_notice.dart';
import '../../auth/presentation/auth_notifier.dart';
import '../../auth/presentation/auth_ui.dart';
import 'record_notifier.dart';

class RecordingNotices extends ConsumerStatefulWidget {
  const RecordingNotices({super.key, required this.child});

  final Widget child;

  static RecordingNoticesState? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_RecordingNoticeScope>()?.state;

  @override
  RecordingNoticesState createState() => RecordingNoticesState();
}

class RecordingNoticesState extends ConsumerState<RecordingNotices> {
  Timer? _timer;
  ({String message, bool error})? _notice;

  void show(String message, {bool error = false}) {
    _update((message: message, error: error));
  }

  // The finish dialog renders operation errors with AuthNotice above its blur.
  bool finishDialogHandlesErrors = false;

  void _update(({String message, bool error})? notice) {
    void apply() {
      if (!mounted) return;
      _timer?.cancel();
      if (_notice != notice) setState(() => _notice = notice);
      if (notice != null) {
        _timer = Timer(const Duration(seconds: 5), () => _update(null));
      }
    }

    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => apply());
    } else {
      apply();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authNotifierProvider, (_, next) {
      if (next.deletingAccount ||
          next.status == AuthStatus.idle ||
          next.status == AuthStatus.expired) {
        _update(null);
      }
    });
    ref.listen(recordNotifierProvider, (previous, next) {
      if (next.errorMessage case final error?
          when error != previous?.errorMessage) {
        if (!finishDialogHandlesErrors) show(error, error: true);
      } else if (next.status == RecordStatus.accepted &&
          previous?.status != RecordStatus.accepted) {
        if (next.recordingUpload) {
          show('Recording uploaded');
        } else {
          SystemNoticeHost.of(context)?.show(
            'The server accepted the WAV file. The result will appear after processing.',
            positive: true,
          );
        }
      } else if (next.status == RecordStatus.starting ||
          next.status == RecordStatus.preparing &&
              previous?.errorMessage != null ||
          next.status == RecordStatus.uploading &&
              previous?.errorMessage != null) {
        _update(null);
      }
    });

    final notice = _notice;
    return _RecordingNoticeScope(
      state: this,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          widget.child,
          Positioned(
            top: MediaQuery.viewPaddingOf(context).top + 8,
            left: 18,
            right: 18,
            child: IgnorePointer(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Material(
                    type: MaterialType.transparency,
                    child: AnimatedSwitcher(
                      duration: authMotion(context),
                      child: notice == null
                          ? const SizedBox.shrink()
                          : AuthNotice(
                              key: ValueKey(notice),
                              message: notice.message,
                              error: notice.error,
                            ),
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

class _RecordingNoticeScope extends InheritedWidget {
  const _RecordingNoticeScope({required this.state, required super.child});

  final RecordingNoticesState state;

  @override
  bool updateShouldNotify(_RecordingNoticeScope oldWidget) =>
      oldWidget.state != state;
}
