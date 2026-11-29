import 'package:flutter/material.dart';

import '../../../core/theme/glass_widgets.dart';

class DiscardRecordingDialog extends StatelessWidget {
  const DiscardRecordingDialog({super.key});

  void _close(BuildContext context, bool confirmed) {
    if (ModalRoute.of(context)?.isCurrent == true) {
      Navigator.pop(context, confirmed);
    }
  }

  @override
  Widget build(BuildContext context) => GlassDialog(
    title: 'Delete recording?',
    content: const Text(
      'This recording will be permanently deleted without being uploaded.',
    ),
    actions: [
      GlassAction(
        onPressed: () => _close(context, false),
        child: const Text('Keep recording'),
      ),
      GlassAction(
        highlight: glassError,
        onPressed: () => _close(context, true),
        child: const Text('Delete'),
      ),
    ],
  );
}
