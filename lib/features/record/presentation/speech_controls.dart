import 'package:flutter/material.dart';

import '../../../core/theme/sobrano.dart';
import '../data/dto/upload_options.dart';

/// The parent (RecordNotifier or UploadModal) owns the language/mixed invariant.
class SpeechControls extends StatelessWidget {
  const SpeechControls({
    super.key,
    required this.language,
    required this.mixed,
    required this.onLanguage,
    required this.onMixed,
  });
  final UploadLanguage language;
  final bool mixed;
  final ValueChanged<UploadLanguage>? onLanguage;
  final ValueChanged<bool>? onMixed;
  static const _names = {
    UploadLanguage.auto: 'Auto',
    UploadLanguage.ru: 'Russian',
    UploadLanguage.en: 'English',
  };
  @override
  Widget build(BuildContext context) {
    final duration = Pulse.time(context, Pulse.select);
    final enabled = onLanguage != null && !mixed;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Speech language',
          style: SobranoType.caption,
          textAlign: TextAlign.center,
        ),
        LayoutBuilder(
          builder: (context, box) {
            final vertical =
                MediaQuery.textScalerOf(context).scale(17) * 15 > box.maxWidth;
            final choices = [
              for (final entry in _names.entries)
                Semantics(
                  selected: language == entry.key,
                  child: TextButton(
                    onPressed: enabled ? () => onLanguage!(entry.key) : null,
                    style: TextButton.styleFrom(
                      enableFeedback: false,
                      animationDuration: duration,
                      minimumSize: const Size(Rhythm.tap, 54),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 10,
                      ),
                      textStyle: language == entry.key
                          ? SobranoType.label
                          : SobranoType.body,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                      backgroundColor: language == entry.key
                          ? InkTone.mint
                          : Colors.transparent,
                      disabledBackgroundColor: language == entry.key
                          ? InkTone.elevated
                          : Colors.transparent,
                      foregroundColor: language == entry.key
                          ? InkTone.background
                          : InkTone.muted,
                      disabledForegroundColor: InkTone.disabled,
                    ),
                    child: Text(entry.value),
                  ),
                ),
            ];
            return Padding(
              padding: const EdgeInsets.only(top: 12),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: InkTone.surface,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: vertical
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: choices,
                        )
                      : Row(
                          children: [
                            for (final c in choices) Expanded(child: c),
                          ],
                        ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: Rhythm.xl),
        const Divider(height: 1, color: InkTone.elevated),
        Semantics(
          toggled: mixed,
          hint: 'Detect language changes',
          child: TextButton(
            onPressed: onMixed == null ? null : () => onMixed!(!mixed),
            style: TextButton.styleFrom(
              enableFeedback: false,
              animationDuration: duration,
              minimumSize: const Size(0, 68),
              padding: EdgeInsets.zero,
              textStyle: SobranoType.body,
              foregroundColor: InkTone.text,
              disabledForegroundColor: InkTone.disabled,
            ),
            child: Row(
              children: [
                const Expanded(child: Text('Mixed speech')),
                const SizedBox(width: Rhythm.s),
                AnimatedContainer(
                  duration: duration,
                  curve: Pulse.curve,
                  alignment: mixed
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  width: 47,
                  height: 28,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: mixed && onMixed != null
                        ? InkTone.mint
                        : InkTone.border,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: onMixed == null
                          ? InkTone.disabled
                          : mixed
                          ? InkTone.background
                          : InkTone.text,
                    ),
                    child: const SizedBox.square(dimension: 22),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
