import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'finish_recording_dialog.dart';
import 'discard_recording_dialog.dart';
import 'discard_recording_screen.dart';
import 'record_notifier.dart';
import 'recording_notices.dart';

final recordExitGuardProvider = Provider<RecordExitGuard>(RecordExitGuard.new);

class RecordExitGuard {
  RecordExitGuard(this._ref);

  final Ref _ref;
  Object? _confirmingRecording;

  FutureOr<bool> canLeave(BuildContext context) {
    if (!_ref.exists(recordNotifierProvider)) return true;
    final state = _ref.read(recordNotifierProvider);
    if (state.status == RecordStatus.starting) return false;
    if (Theme.of(context).platform == TargetPlatform.iOS) {
      if (state.status == RecordStatus.preparing) return false;
      if (state.discardPending || state.isActive) {
        return confirmDiscard(context, leaving: true);
      }
      return true;
    }
    if (!state.isActive) return true;

    // The same Stop dialog handles guarded navigation and explicit completion.
    scheduleMicrotask(() {
      if (context.mounted) unawaited(confirmFinish(context));
    });
    return false;
  }

  /// Returns true only for the first, still-current intention after cleanup.
  /// GoRouter keeps that caller's original route/query/extra while awaiting it.
  Future<bool> confirmDiscard(
    BuildContext context, {
    bool leaving = false,
  }) async {
    if (!context.mounted || !_ref.exists(recordNotifierProvider)) return false;
    final notifier = _ref.read(recordNotifierProvider.notifier);
    final identity = notifier.recordingIdentity;
    final revision = notifier.recordingRevision;
    if (!notifier.canDiscard ||
        identity == null ||
        _confirmingRecording != null) {
      return false;
    }
    final notices = RecordingNotices.of(context);
    _confirmingRecording = identity;
    try {
      final confirmed = await _showDiscardConfirmation(
        context,
        identity,
        leaving,
      );
      if (confirmed != true ||
          !context.mounted ||
          !notifier.mounted ||
          !identical(identity, notifier.recordingIdentity)) {
        return false;
      }
      final discarded = await notifier.discardRecording(confirmed: true);
      final current =
          discarded &&
          notifier.mounted &&
          revision == notifier.recordingRevision;
      if (current) notices?.show('Recording deleted');
      return current;
    } finally {
      if (identical(_confirmingRecording, identity)) {
        _confirmingRecording = null;
      }
    }
  }

  Future<bool?> _showDiscardConfirmation(
    BuildContext context,
    Object identity,
    bool leaving,
  ) async {
    final navigator = Navigator.of(context, rootNavigator: true);
    final Route<bool> route = leaving
        ? MaterialPageRoute<bool>(
            fullscreenDialog: true,
            builder: (_) => const DiscardRecordingScreen(),
          )
        : DialogRoute<bool>(
            context: context,
            builder: (_) => const DiscardRecordingDialog(),
          );
    final subscription = _ref.listen(recordNotifierProvider, (_, __) {
      final notifier = _ref.read(recordNotifierProvider.notifier);
      if (!identical(identity, notifier.recordingIdentity) ||
          !notifier.canDiscard) {
        scheduleMicrotask(() {
          if (navigator.mounted && route.isActive) {
            navigator.removeRoute(route, false);
          }
        });
      }
    });
    try {
      return await navigator.push(route);
    } finally {
      subscription.close();
    }
  }

  Future<void> confirmFinish(BuildContext context) async {
    if (!context.mounted || !_ref.exists(recordNotifierProvider)) return;
    final state = _ref.read(recordNotifierProvider);
    final notifier = _ref.read(recordNotifierProvider.notifier);
    final identity = notifier.recordingIdentity;
    final canRetry =
        state.recordingUpload && state.canRetryUpload && !state.discardPending;
    if (_confirmingRecording != null ||
        (!notifier.canDiscard || identity == null) && !canRetry) {
      return;
    }

    final dialog = Object();
    final notices = RecordingNotices.of(context);
    final navigator = Navigator.of(context, rootNavigator: true);
    var revision = notifier.recordingRevision;
    var submitted = false;

    final route = FinishRecordingDialog.route(
      context,
      canSend: state.isActive && !state.discardPending || canRetry,
      canDelete: notifier.canDiscard,
      onAction: (action) async {
        submitted = true;
        notices?.finishDialogHandlesErrors = true;
        var completed = false;
        switch (action) {
          case FinishRecordingAction.send:
            final previous = _ref.read(recordNotifierProvider);
            final work = previous.canRetryUpload
                ? notifier.retryUpload()
                : notifier.finishRecording(confirmed: true);
            revision = notifier.recordingRevision;
            await work;
            completed =
                notifier.mounted &&
                notifier.recordingRevision == revision &&
                _ref.read(recordNotifierProvider).status ==
                    RecordStatus.accepted;
          case FinishRecordingAction.delete:
            completed = await notifier.discardRecording(confirmed: true);
            if (completed &&
                notifier.mounted &&
                notifier.recordingRevision == revision) {
              notices?.show('Recording deleted');
            }
        }
        if (completed ||
            !notifier.mounted ||
            notifier.recordingRevision != revision) {
          return (
            completed: true,
            error: null,
            canSend: false,
            canDelete: false,
          );
        }
        final state = _ref.read(recordNotifierProvider);
        final error = state.errorMessage;
        return (
          completed: false,
          error: error ?? 'Could not complete the recording action. Try again.',
          canSend:
              !state.discardPending && (state.isActive || state.canRetryUpload),
          canDelete: notifier.canDiscard,
        );
      },
    );

    _confirmingRecording = dialog;
    final subscription = _ref.listen(recordNotifierProvider, (_, __) {
      // A retry reserves its revision synchronously before this check runs.
      scheduleMicrotask(() {
        if (!navigator.mounted || !route.isActive) return;
        if (!notifier.mounted ||
            notifier.recordingRevision != revision ||
            !submitted &&
                (identity == null
                    ? !_ref.read(recordNotifierProvider).canRetryUpload
                    : !identical(identity, notifier.recordingIdentity) ||
                          !notifier.canDiscard)) {
          navigator.removeRoute(route);
        }
      });
    });
    try {
      await navigator.push(route);
    } finally {
      notices?.finishDialogHandlesErrors = false;
      subscription.close();
      if (identical(_confirmingRecording, dialog)) {
        _confirmingRecording = null;
      }
    }
  }
}
