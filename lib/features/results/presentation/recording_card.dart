import 'package:flutter/material.dart';

import '../../../core/theme/sobrano.dart';
import 'recording_status_pill.dart';

/// The same recording tile is used inside a Workspace and in Results.
class RecordingCard extends StatelessWidget {
  const RecordingCard({
    super.key,
    this.tapKey,
    required this.createdAt,
    required this.status,
    this.workspaceName,
    this.onTap,
    this.deleting = false,
  });
  final Key? tapKey;
  final DateTime? createdAt;
  final String status;
  final String? workspaceName;
  final VoidCallback? onTap;
  final bool deleting;

  @override
  Widget build(BuildContext context) => Material(
    color: InkTone.surface,
    borderRadius: BorderRadius.circular(Rhythm.cardRadius),
    child: InkWell(
      key: tapKey,
      borderRadius: BorderRadius.circular(Rhythm.cardRadius),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const Icon(Icons.graphic_eq_rounded, size: 30, color: Colors.white),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    createdAt == null
                        ? 'Date unavailable'
                        : formatRecordingDate(createdAt!),
                    style: SobranoType.body.copyWith(
                      fontFamily: 'Manrope',
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (workspaceName == null)
                    RecordingStatusPill(status: status)
                  else
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final labelStyle = SobranoType.caption.copyWith(
                          fontFamily: 'Manrope',
                        );
                        final pill = RecordingStatusPill(status: status);
                        final name = Text(
                          workspaceName!,
                          style: labelStyle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        );
                        if (constraints.maxWidth <
                            150 * MediaQuery.textScalerOf(context).scale(1)) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [pill, const SizedBox(height: 4), name],
                          );
                        }
                        return Row(
                          children: [
                            pill,
                            const SizedBox(width: 6),
                            Text('·', style: labelStyle),
                            const SizedBox(width: 6),
                            Flexible(child: name),
                          ],
                        );
                      },
                    ),
                  if (deleting)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: LinearProgressIndicator(),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

String formatRecordingDate(DateTime date) {
  final local = date.toLocal();
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${months[local.month - 1]} ${local.day}, ${local.year}';
}
