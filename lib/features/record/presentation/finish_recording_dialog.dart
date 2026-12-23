import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../auth/presentation/auth_ui.dart';

enum FinishRecordingAction { send, delete }

typedef FinishRecordingResult = ({
  bool completed,
  String? error,
  bool canSend,
  bool canDelete,
});

class FinishRecordingDialog extends StatefulWidget {
  const FinishRecordingDialog({
    super.key,
    this.canSend = true,
    this.canDelete = true,
    this.onAction,
  });

  final bool canSend, canDelete;
  final Future<FinishRecordingResult> Function(FinishRecordingAction)? onAction;

  @override
  State<FinishRecordingDialog> createState() => _FinishRecordingDialogState();

  static Route<FinishRecordingAction> route(
    BuildContext context, {
    required bool canSend,
    required bool canDelete,
    required Future<FinishRecordingResult> Function(FinishRecordingAction)
    onAction,
  }) {
    return RawDialogRoute<FinishRecordingAction>(
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.transparent,
      transitionDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 440),
      pageBuilder: (context, animation, _) => SafeArea(
        child: FinishRecordingDialog(
          canSend: canSend,
          canDelete: canDelete,
          onAction: onAction,
        ),
      ),
      transitionBuilder: (context, animation, _, child) {
        final progress = animation.drive(
          CurveTween(curve: Curves.easeInOutCubic),
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            AnimatedBuilder(
              animation: progress,
              builder: (context, _) => IgnorePointer(
                child: ClipRect(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(
                      sigmaX: 9 * progress.value,
                      sigmaY: 9 * progress.value,
                    ),
                    child: ColoredBox(
                      color: Colors.black.withValues(
                        alpha: .64 * progress.value,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            FadeTransition(
              opacity: progress,
              child: ScaleTransition(
                scale: progress.drive(Tween(begin: .96, end: 1.0)),
                child: child,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _FinishRecordingDialogState extends State<FinishRecordingDialog> {
  FinishRecordingAction? _pending;
  FinishRecordingResult? _result;

  final _pop = _FinishPopEntry();
  ModalRoute<FinishRecordingAction>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of<FinishRecordingAction>(context);
    if (_route == route) return;
    _route?.unregisterPopEntry(_pop);
    _route = route;
    route?.registerPopEntry(_pop);
  }

  @override
  void dispose() {
    _route?.unregisterPopEntry(_pop);
    _pop.canPopNotifier.dispose();
    super.dispose();
  }

  Future<void> _submit(FinishRecordingAction action) async {
    if (_pending != null) return;
    final submit = widget.onAction;
    if (submit == null) {
      Navigator.pop(context, action);
      return;
    }

    _pop.canPopNotifier.value = false;
    setState(() {
      _pending = action;
      _result = null;
    });
    final result = await submit(action);
    if (!mounted || ModalRoute.isCurrentOf(context) != true) return;
    if (result.completed) {
      Navigator.pop(context, action);
      return;
    }
    _pop.canPopNotifier.value = true;
    setState(() {
      _pending = null;
      _result = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    const red = Color(0xffff747d);
    const shape = StadiumBorder();
    final canSend = _result?.canSend ?? widget.canSend;
    final canDelete = _result?.canDelete ?? widget.canDelete;
    final send = FilledButton(
      onPressed: _pending == null && canSend
          ? () => _submit(FinishRecordingAction.send)
          : null,
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        foregroundColor: Colors.black,
        backgroundColor: Colors.white,
        disabledBackgroundColor: const Color(0xffdededf),
        disabledForegroundColor: const Color(0xff262627),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        shape: shape,
      ),
      child: _actionLabel('Send', FinishRecordingAction.send, Colors.black),
    );
    final delete = OutlinedButton(
      onPressed: _pending == null && canDelete
          ? () => _submit(FinishRecordingAction.delete)
          : null,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        foregroundColor: red,
        backgroundColor: Colors.transparent,
        side: BorderSide(color: canDelete ? red : red.withValues(alpha: .38)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        shape: shape,
      ),
      child: _actionLabel('Delete', FinishRecordingAction.delete, red),
    );

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
      constraints: const BoxConstraints(maxWidth: 344),
      backgroundColor: const Color(0xff171719),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(42),
        side: const BorderSide(color: Color(0xff333337)),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 38, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              namesRoute: true,
              child: const Text(
                'Done recording?',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                  height: 1.15,
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Send your recording for processing or delete it permanently.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xffb0b1b8),
                fontSize: 15,
                height: 1.4,
              ),
            ),
            if (_result?.error case final error?) ...[
              const SizedBox(height: 16),
              AuthNotice(message: error),
            ],
            const SizedBox(height: 28),
            LayoutBuilder(
              builder: (context, constraints) {
                if (MediaQuery.textScalerOf(context).scale(16) * 11 + 60 >
                    constraints.maxWidth) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [send, const SizedBox(height: 10), delete],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: send),
                    const SizedBox(width: 12),
                    Expanded(child: delete),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _actionLabel(String label, FinishRecordingAction action, Color color) {
    final text = Text(label, textAlign: TextAlign.center);
    if (_pending != action) return text;
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        ExcludeSemantics(
          child: SizedBox.square(
            dimension: 14,
            child: CircularProgressIndicator(strokeWidth: 1.5, color: color),
          ),
        ),
        text,
      ],
    );
  }
}

class _FinishPopEntry extends PopEntry<FinishRecordingAction> {
  @override
  final ValueNotifier<bool> canPopNotifier = ValueNotifier(true);
}
