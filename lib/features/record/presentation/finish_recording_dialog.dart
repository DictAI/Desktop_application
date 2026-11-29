import 'package:flutter/material.dart';

class FinishRecordingDialog extends StatelessWidget {
  const FinishRecordingDialog({super.key});

  void _close(BuildContext context, bool confirmed) {
    if (ModalRoute.of(context)?.isCurrent == true) {
      Navigator.pop(context, confirmed);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      title: const Text('Finish recording?'),
      content: const Text('The WAV file will be uploaded for processing.'),
      actions: [
        TextButton(
          onPressed: () => _close(context, false),
          child: const Text('Resume recording'),
        ),
        FilledButton(
          onPressed: () => _close(context, true),
          child: const Text('Finish and upload'),
        ),
      ],
    );
  }
}
