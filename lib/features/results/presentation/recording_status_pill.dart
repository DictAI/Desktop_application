import 'package:flutter/material.dart';

/// R01 exposes pending, done and failed. Done signifies transcript readiness.
class RecordingStatusPill extends StatelessWidget {
  const RecordingStatusPill({super.key, required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      'done' => ('Ready', const Color(0xffa7f2e4)),
      'failed' => ('Failed', const Color(0xfff3b4b4)),
      'pending' => ('Processing', const Color(0xffd4d4d8)),
      _ => ('Unknown status', const Color(0xffd4d4d8)),
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontFamily: 'Manrope',
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Colors.black,
          ),
        ),
      ),
    );
  }
}
