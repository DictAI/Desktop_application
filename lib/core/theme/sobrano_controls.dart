import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

import 'sobrano.dart';
import 'sobrano_graphics.dart';

enum ActionTone { primary, quiet, destructive }

class SobranoButton extends StatelessWidget {
  const SobranoButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.tone = ActionTone.primary,
    this.loading = false,
    this.outlined = false,
    this.monochrome = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final ActionTone tone;
  final bool loading, outlined, monochrome;
  @override
  Widget build(BuildContext context) {
    final quiet = tone == ActionTone.quiet;
    final fill = switch (tone) {
      ActionTone.primary => InkTone.primary,
      ActionTone.quiet => InkTone.elevated,
      ActionTone.destructive => InkTone.destructive,
    };
    return TextButton(
      onPressed: loading ? null : onPressed,
      style: TextButton.styleFrom(
        enableFeedback: false,
        minimumSize: const Size(Rhythm.tap, Rhythm.action),
        padding: const EdgeInsets.symmetric(
          vertical: Rhythm.m,
          horizontal: Rhythm.l,
        ),
        backgroundColor: outlined
            ? Colors.black
            : monochrome
            ? Colors.white
            : fill,
        foregroundColor: monochrome
            ? (outlined ? Colors.white : Colors.black)
            : outlined || quiet
            ? InkTone.text
            : InkTone.background,
        side: outlined ? const BorderSide(color: Colors.white) : null,
        disabledBackgroundColor: InkTone.elevated,
        disabledForegroundColor: InkTone.disabled,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Rhythm.action / 2),
        ),
        textStyle: monochrome
            ? SobranoType.label.copyWith(fontFamily: 'Manrope')
            : SobranoType.label,
        animationDuration: Pulse.time(context, Pulse.press),
      ),
      child: loading
          ? const SobranoMark(size: 26, loading: true)
          : Text(label, textAlign: TextAlign.center),
    );
  }
}

class SobranoField extends StatelessWidget {
  const SobranoField({
    super.key,
    required this.hint,
    this.controller,
    this.icon,
    this.error,
    this.onChanged,
    this.enabled = true,
    this.pill = false,
    this.onTap,
    this.keyboardType,
    this.onSubmitted,
    this.maxLength,
  });
  final String hint;
  final int? maxLength;
  final TextEditingController? controller;
  final IconData? icon;
  final String? error;
  final ValueChanged<String>? onChanged;
  final bool enabled, pill;
  final VoidCallback? onTap;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onSubmitted;

  static double pillHeight(BuildContext context) =>
      (MediaQuery.textScalerOf(context).scale(16) * 1.5 + 20).clamp(
        52.0,
        double.infinity,
      );
  @override
  Widget build(BuildContext context) {
    OutlineInputBorder edge(Color color) => OutlineInputBorder(
      borderSide: BorderSide(color: color),
      borderRadius: BorderRadius.circular(pill ? 100 : Rhythm.fieldRadius),
    );
    final style = pill
        ? const TextStyle(
            fontFamily: 'Manrope',
            fontSize: 16,
            height: 1.3,
            color: Colors.white,
          )
        : SobranoType.body;
    return TextField(
      onTap: onTap,
      keyboardType: keyboardType,
      autocorrect: keyboardType != TextInputType.emailAddress,
      onSubmitted: onSubmitted,
      controller: controller,
      maxLength: maxLength,
      enabled: enabled,
      onChanged: onChanged,
      style: style.copyWith(
        color: enabled
            ? (pill ? Colors.white : InkTone.text)
            : InkTone.disabled,
      ),
      cursorColor: InkTone.primary,
      decoration: InputDecoration(
        hintText: hint,
        counterText: maxLength == null ? null : '',
        hintStyle: style.copyWith(color: pill ? Colors.white : InkTone.muted),
        prefixIcon: icon == null
            ? null
            : Icon(
                icon,
                color: pill ? Colors.white : InkTone.muted,
                size: Rhythm.icon,
              ),
        prefixIconConstraints: pill
            ? BoxConstraints(minWidth: 48, minHeight: pillHeight(context))
            : null,
        contentPadding: pill
            ? const EdgeInsets.symmetric(horizontal: 17, vertical: 10)
            : const EdgeInsets.all(Rhythm.l),
        filled: true,
        fillColor: pill ? Colors.black : InkTone.elevated,
        enabledBorder: edge(pill ? Colors.white : Colors.transparent),
        focusedBorder: edge(pill ? Colors.white : InkTone.mint),
        disabledBorder: edge(InkTone.border),
        errorBorder: edge(InkTone.error),
        focusedErrorBorder: edge(InkTone.error),
        errorText: error,
        errorMaxLines: 4,
        errorStyle: SobranoType.caption.copyWith(color: InkTone.error),
      ),
    );
  }
}

class SobranoAvatar extends StatelessWidget {
  const SobranoAvatar({
    super.key,
    this.image,
    this.label,
    this.radius = Rhythm.tap / 2,
  });
  final ImageProvider? image;
  final String? label;
  final double radius;
  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    child: CircleAvatar(
      radius: radius,
      foregroundImage: image,
      backgroundColor: InkTone.elevated,
      child: Icon(
        Icons.person_rounded,
        size: radius * 1.08,
        color: InkTone.text,
      ),
    ),
  );
}

class SobranoCard extends StatelessWidget {
  const SobranoCard({
    super.key,
    required this.leading,
    required this.title,
    required this.metadata,
    this.metadataMaxLines,
    this.onOpen,
    this.trailing,
    this.selected,
    this.workspaceLayout = false,
  });
  final Widget leading;
  final String title, metadata;
  final int? metadataMaxLines;
  final VoidCallback? onOpen;
  final Widget? trailing;
  final bool? selected;
  final bool workspaceLayout;
  @override
  Widget build(BuildContext context) {
    final active = selected == true;
    final radius = BorderRadius.circular(Rhythm.cardRadius);
    return Material(
      borderRadius: radius,
      animationDuration: Pulse.time(context, Pulse.select),
      color: active ? InkTone.teal : InkTone.surface,
      child: Semantics(
        selected: selected,
        button: onOpen != null,
        child: InkWell(
          onTap: onOpen,
          borderRadius: radius,
          enableFeedback: false,
          child: Padding(
            padding: selected == null
                ? const EdgeInsets.all(Rhythm.l)
                : const EdgeInsets.all(Rhythm.m),
            child: workspaceLayout
                ? _workspaceContent()
                : Row(
                    children: [
                      if (selected == null) ...[
                        IconTheme(
                          data: const IconThemeData(
                            size: Rhythm.icon,
                            color: InkTone.muted,
                          ),
                          child: leading,
                        ),
                        const SizedBox(width: Rhythm.m),
                      ],
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: active || selected == null
                                  ? SobranoType.label
                                  : SobranoType.body,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: Rhythm.xs),
                            Text(
                              metadata,
                              style: SobranoType.caption.copyWith(
                                color: selected == null
                                    ? InkTone.muted
                                    : InkTone.ice,
                              ),
                              maxLines: metadataMaxLines,
                              overflow: metadataMaxLines == null
                                  ? null
                                  : TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      if (trailing != null) ...[
                        const SizedBox(width: Rhythm.s),
                        trailing!,
                      ],
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _workspaceContent() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: SobranoType.label,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      const SizedBox(height: Rhythm.xs),
      Text(
        metadata,
        style: SobranoType.caption,
        maxLines: metadataMaxLines,
        overflow: TextOverflow.ellipsis,
      ),
      if (trailing != null) ...[
        const SizedBox(height: Rhythm.s),
        Align(alignment: Alignment.bottomRight, child: trailing!),
      ],
    ],
  );
}

enum NoticeKind {
  info(Icons.info_outline_rounded, InkTone.mint),
  success(Icons.check_circle_outline_rounded, InkTone.success),
  warning(Icons.warning_amber_rounded, InkTone.warning),
  error(Icons.error_outline_rounded, InkTone.error);

  const NoticeKind(this.icon, this.color);
  final IconData icon;
  final Color color;
}

class SobranoNotice extends StatelessWidget {
  const SobranoNotice(
    this.message, {
    super.key,
    required this.kind,
    required this.onClose,
  });
  final String message;
  final NoticeKind kind;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Dismissible(
      key: ValueKey((kind, message)),
      direction: DismissDirection.up,
      movementDuration: Pulse.time(context, Pulse.select),
      resizeDuration: null,
      onDismissed: (_) => onClose(),
      child: Semantics(
        liveRegion: true,
        child: Container(
          margin: const EdgeInsets.symmetric(
            horizontal: Rhythm.l,
            vertical: Rhythm.s,
          ),
          padding: const EdgeInsets.only(
            left: Rhythm.l,
            top: Rhythm.s,
            bottom: Rhythm.s,
          ),
          decoration: BoxDecoration(
            color: InkTone.elevated,
            borderRadius: BorderRadius.circular(Rhythm.cardRadius),
          ),
          child: Row(
            children: [
              Icon(kind.icon, color: kind.color, semanticLabel: kind.name),
              const SizedBox(width: Rhythm.m),
              Expanded(child: Text(message, style: SobranoType.body)),
              IconButton(
                enableFeedback: false,
                onPressed: onClose,
                icon: const Icon(Icons.close_rounded, semanticLabel: 'Dismiss'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A draft is committed only by an explicit confirmation.
Future<T?> showSobranoDialog<T>(
  BuildContext context,
  WidgetBuilder content, {
  Color? background,
  bool barrierDismissible = true,
}) {
  final motion = Pulse.time(context, Pulse.select);
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: InkTone.scrim,
    transitionDuration: motion,
    pageBuilder: (context, animation, _) {
      final bottom = MediaQuery.viewInsetsOf(context).bottom;
      final safe = MediaQuery.paddingOf(context);
      final edge = bottom > 0
          ? Rhythm.l
          : math.max(Rhythm.l, math.max(safe.top, safe.bottom));
      return Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: SafeArea(
          minimum: EdgeInsets.symmetric(horizontal: Rhythm.l, vertical: edge),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Material(
                key: const ValueKey('focus-dialog'),
                color: background ?? InkTone.surface,
                borderRadius: BorderRadius.circular(Rhythm.sheetRadius),
                clipBehavior: Clip.antiAlias,
                child: Builder(builder: content),
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (context, animation, _, child) {
      final progress = Pulse.curve.transform(animation.value);
      return BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 7 * progress, sigmaY: 7 * progress),
        child: Opacity(
          opacity: progress,
          child: Transform.scale(scale: .96 + .04 * progress, child: child),
        ),
      );
    },
  );
}

class DateFilterButton extends StatelessWidget {
  const DateFilterButton({
    super.key,
    required this.value,
    required this.onChanged,
    required this.firstDate,
    required this.lastDate,
    this.label,
    this.showIcon = true,
    this.showClear = true,
    this.onPressed,
    this.pickerWrapper,
  });
  final DateTimeRange? value;
  final ValueChanged<DateTimeRange?> onChanged;
  final DateTime firstDate, lastDate;
  final String? label;
  final bool showIcon, showClear;
  final VoidCallback? onPressed;
  final Widget Function(BuildContext, Widget)? pickerWrapper;

  @override
  Widget build(BuildContext context) {
    final format = MaterialLocalizations.of(context).formatShortDate;
    final dates = value;
    final text =
        label ??
        (dates == null
            ? 'All dates'
            : dates.start == dates.end
            ? format(dates.start)
            : '${format(dates.start)} – ${format(dates.end)}');
    final button = TextButton(
      style: TextButton.styleFrom(
        enableFeedback: false,
        minimumSize: const Size(Rhythm.tap, Rhythm.tap),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        side: const BorderSide(color: Colors.white),
        shape: const StadiumBorder(),
        textStyle: SobranoType.smallLabel.copyWith(fontFamily: 'Manrope'),
      ),
      onPressed:
          onPressed ??
          () async {
            final result = await showDateRangePicker(
              context: context,
              firstDate: firstDate,
              lastDate: lastDate,
              initialDateRange: dates,
              helpText: 'Select dates',
              builder: (context, child) {
                final themed = Theme(data: SobranoTheme.data, child: child!);
                return pickerWrapper?.call(context, themed) ?? themed;
              },
            );
            if (result != null && context.mounted) onChanged(result);
          },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (showIcon) ...[
            const Icon(
              Icons.calendar_today_rounded,
              size: Rhythm.smallIcon,
              color: Colors.white,
            ),
            const SizedBox(width: 8),
          ],
          Flexible(child: Text(text, textAlign: TextAlign.center)),
        ],
      ),
    );
    if (!showClear || dates == null) return button;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        button,
        IconButton(
          enableFeedback: false,
          tooltip: 'Clear dates',
          onPressed: () => onChanged(null),
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    );
  }
}

class ContactFaces extends StatelessWidget {
  const ContactFaces(
    this.labels, {
    super.key,
    required this.active,
    this.overlap = false,
    this.images = const [],
  });
  final List<String> labels;
  final bool active, overlap;
  final List<ImageProvider?> images;

  Widget _face(int i, String label, double t) {
    final fill = Color.lerp(
      const Color(0xffbebec2),
      const [InkTone.mint, Color(0xfff0ccac), Color(0xffbccfff)][i % 3],
      t,
    )!;
    final text = Text(
      label,
      maxLines: 1,
      textScaler: TextScaler.noScaling,
      style: SobranoType.smallLabel.copyWith(
        fontSize: overlap ? 12 : 10,
        color: InkTone.background,
      ),
    );
    if (!overlap) {
      return Container(
        width: 26,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: fill),
        child: text,
      );
    }
    return Container(
      width: 32,
      height: 32,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: InkTone.surface,
      ),
      padding: const EdgeInsets.all(2),
      child: CircleAvatar(
        backgroundColor: fill,
        foregroundImage: i < images.length ? images[i] : null,
        child: text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    duration: Pulse.time(context, Pulse.select),
    curve: Pulse.curve,
    tween: Tween(end: active ? 1 : 0),
    builder: (_, t, _) => ExcludeSemantics(
      child: overlap && labels.isNotEmpty
          ? SizedBox(
              width: 32 + 22.0 * (math.min(labels.length, 4) - 1),
              height: 32,
              child: Stack(
                children: [
                  for (final (i, label) in labels.take(4).indexed)
                    Positioned(left: i * 22.0, child: _face(i, label, t)),
                ],
              ),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (i, label) in labels.take(3).indexed)
                  _face(i, label, t),
              ],
            ),
    ),
  );
}
