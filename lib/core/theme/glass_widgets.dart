import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';

const glassError = Color(0xFFFF8D9A);
const _fieldTextMuted = Color(0xFFC6C1D8);
const _fieldFocus = AppColors.accent;
const _fieldFocusLabel = Color(0xFFA69AFF);
const _glassTransition = Duration(milliseconds: 320);
const _glassCurve = Curves.easeInOutCubic;

class GlassFieldMetrics {
  GlassFieldMetrics(BuildContext context)
    : scale = MediaQuery.textScalerOf(context);

  final TextScaler scale;

  double get labelHeight => scale.scale(12) * 1.3;
  static const inputPadding = (58 - 15 * 1.35) / 2 - 1.4;
  double get inputHeight => 58 + (scale.scale(15) - 15) * 1.35;
  double get messageHeight => scale.scale(12) * 1.35;
  double get slotHeight => labelHeight + 4 + inputHeight + 4 + messageHeight;
}

class GlassTextField extends StatefulWidget {
  final Key? inputKey;
  final Iterable<String>? autofillHints;
  final List<TextInputFormatter>? inputFormatters;
  final bool enabled;
  final GlobalKey<FormFieldState<String>>? formFieldKey;
  final VoidCallback? onChanged;
  final TextEditingController controller;
  final String label;
  final IconData leadingIcon;
  final bool obscureText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final String? Function(String?)? validator;
  final Widget? suffixIcon;
  final ValueChanged<String>? onFieldSubmitted;

  const GlassTextField({
    super.key,
    this.inputKey,
    this.autofillHints,
    this.inputFormatters,
    this.enabled = true,
    required this.controller,
    required this.label,
    required this.leadingIcon,
    this.formFieldKey,
    this.onChanged,
    this.obscureText = false,
    this.keyboardType,
    this.textInputAction,
    this.validator,
    this.suffixIcon,
    this.onFieldSubmitted,
  });

  @override
  State<GlassTextField> createState() => GlassTextFieldState();
}

class GlassTextFieldState extends State<GlassTextField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final metrics = GlassFieldMetrics(context);
    return FormField<String>(
      key: widget.formFieldKey,
      initialValue: widget.controller.text,
      validator: (_) => widget.validator?.call(widget.controller.text),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      builder: (field) => ListenableBuilder(
        listenable: Listenable.merge([_focus, widget.controller]),
        builder: (context, _) {
          final focused = _focus.hasFocus;
          final floating = focused || widget.controller.text.isNotEmpty;
          final error = field.errorText;
          final suffixIcon = widget.suffixIcon;
          final highlight = error != null
              ? glassError
              : (focused ? _fieldFocus : null);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 17, bottom: 4),
                child: SizedBox(
                  height: metrics.labelHeight,
                  child: AnimatedOpacity(
                    opacity: floating ? 1 : 0,
                    duration: const Duration(milliseconds: 160),
                    child: ExcludeSemantics(
                      child: Text(
                        widget.label,
                        style: TextStyle(
                          color: error != null
                              ? glassError
                              : (focused ? _fieldFocusLabel : _fieldTextMuted),
                          fontSize: 12,
                          height: 1.3,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              GlassSurface(
                height: metrics.inputHeight,
                highlight: highlight,
                child: Semantics(
                  label: floating ? widget.label : null,
                  child: TextField(
                    key: widget.inputKey,
                    enabled: widget.enabled,
                    controller: widget.controller,
                    focusNode: _focus,
                    obscureText: widget.obscureText,
                    keyboardType: widget.keyboardType,
                    autofillHints: widget.autofillHints,
                    inputFormatters: widget.inputFormatters,
                    textInputAction: widget.textInputAction,
                    onChanged: (value) {
                      field.didChange(value);
                      widget.onChanged?.call();
                    },
                    onSubmitted: widget.onFieldSubmitted,
                    cursorColor: highlight ?? _fieldFocus,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 15,
                      height: 1.35,
                    ),
                    textAlignVertical: TextAlignVertical.center,
                    decoration: InputDecoration(
                      filled: false,
                      isDense: true,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      hintText: floating ? null : widget.label,
                      hintStyle: const TextStyle(color: _fieldTextMuted),
                      prefixIcon: floating
                          ? null
                          : Icon(
                              widget.leadingIcon,
                              color: _fieldTextMuted,
                              size: 20,
                            ),
                      suffixIcon: suffixIcon == null
                          ? null
                          : Padding(
                              padding: const EdgeInsetsDirectional.only(end: 6),
                              child: suffixIcon,
                            ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 17,
                        vertical: GlassFieldMetrics.inputPadding,
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 17, right: 12, top: 4),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: metrics.messageHeight),
                  child: error == null
                      ? const SizedBox.shrink()
                      : Semantics(
                          liveRegion: true,
                          child: Text(
                            error,
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                              color: glassError,
                              fontSize: 12,
                              height: 1.35,
                            ),
                          ),
                        ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    this.height,
    this.highlight,
    this.radius = 36,
    required this.child,
  });

  final double? height;
  final double radius;
  final Color? highlight;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);
    final light = highlight ?? const Color(0xFFABA5C7);
    return AnimatedContainer(
      height: height,
      padding: const EdgeInsets.all(1.4),
      duration: _glassTransition,
      curve: _glassCurve,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, 0.22, 0.56, 1],
          colors: [
            light.withValues(alpha: highlight == null ? 0.66 : 0.95),
            light.withValues(alpha: 0.31),
            light.withValues(alpha: 0.18),
            light.withValues(alpha: highlight == null ? 0.53 : 0.9),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: light.withValues(alpha: highlight == null ? 0 : 0.34),
            blurRadius: 18,
            spreadRadius: 1,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: AnimatedContainer(
        duration: _glassTransition,
        curve: _glassCurve,
        decoration: BoxDecoration(
          borderRadius: borderRadius.subtract(
            const BorderRadius.all(Radius.circular(1.4)),
          ),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.alphaBlend(
                light.withValues(alpha: highlight == null ? 0.10 : 0.25),
                const Color(0xFF302C45),
              ),
              Color.alphaBlend(
                light.withValues(alpha: highlight == null ? 0.02 : 0.13),
                const Color(0xFF262338),
              ),
            ],
          ),
        ),
        child: child,
      ),
    );
  }
}

class GlassAction extends StatelessWidget {
  const GlassAction({
    super.key,
    required this.onPressed,
    required this.child,
    this.highlight,
    this.semanticLabel,
    this.selected,
    this.compact = false,
  });

  factory GlassAction.icon({
    Key? key,
    required VoidCallback? onPressed,
    IconData? icon,
    required String label,
    Color? highlight,
  }) => GlassAction(
    key: key,
    onPressed: onPressed,
    highlight: highlight,
    compact: icon == null,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, color: AppColors.accent, size: 24),
          const SizedBox(width: 8),
        ],
        Flexible(child: Text(label, textAlign: TextAlign.center)),
      ],
    ),
  );

  final VoidCallback? onPressed;
  final Widget child;
  final Color? highlight;
  final String? semanticLabel;
  final bool? selected;
  final bool compact;

  @override
  Widget build(BuildContext context) => Semantics(
    label: semanticLabel,
    selected: selected,
    child: Opacity(
      opacity: onPressed == null ? 0.52 : 1,
      child: GlassSurface(
        highlight: highlight,
        child: TextButton(
          onPressed: onPressed,
          style:
              TextButton.styleFrom(
                shape: const StadiumBorder(),
                minimumSize: const Size(48, 48),
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 10 : 18,
                  vertical: 10,
                ),
                foregroundColor: AppColors.textPrimary,
                disabledForegroundColor: AppColors.textPrimary,
                overlayColor: AppColors.accent,
                splashFactory: NoSplash.splashFactory,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ).copyWith(
                overlayColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.pressed)) {
                    return AppColors.accent.withValues(alpha: 0.23);
                  }
                  if (states.contains(WidgetState.focused) ||
                      states.contains(WidgetState.hovered)) {
                    return AppColors.accent.withValues(alpha: 0.14);
                  }
                  return Colors.transparent;
                }),
              ),
          child: child,
        ),
      ),
    ),
  );
}

class GlassDisclosure extends StatefulWidget {
  const GlassDisclosure({
    super.key,
    required this.label,
    required this.options,
    this.enabled = true,
    this.semanticLabel,
  });

  final String label;
  final List<Widget> Function(VoidCallback close) options;
  final bool enabled;
  final String? semanticLabel;

  @override
  State<GlassDisclosure> createState() => _GlassDisclosureState();
}

class _GlassDisclosureState extends State<GlassDisclosure> {
  bool _open = false;

  @override
  void didUpdateWidget(GlassDisclosure oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) _open = false;
  }

  @override
  Widget build(BuildContext context) {
    final options = _open
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final option in widget.options(
                () => setState(() => _open = false),
              ))
                Padding(padding: const EdgeInsets.only(top: 8), child: option),
            ],
          )
        : const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          expanded: _open,
          child: GlassAction(
            semanticLabel: widget.semanticLabel,
            highlight: _open ? AppColors.accent : null,
            onPressed: widget.enabled
                ? () => setState(() => _open = !_open)
                : null,
            child: Row(
              children: [
                Expanded(child: Text(widget.label)),
                AnimatedRotation(
                  turns: _open ? 0.5 : 0,
                  duration: _glassTransition,
                  child: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 22,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (MediaQuery.disableAnimationsOf(context))
          options
        else
          AnimatedSize(
            alignment: Alignment.topCenter,
            duration: _glassTransition,
            curve: _glassCurve,
            child: options,
          ),
      ],
    );
  }
}

class GlassDialog extends StatelessWidget {
  const GlassDialog({
    super.key,
    required this.title,
    required this.content,
    this.actions = const [],
    this.onClose,
  });

  final String title;
  final Widget content;
  final List<Widget> actions;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: Colors.transparent,
    insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: GlassSurface(
        radius: 32,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ),
                  ),
                  if (onClose != null)
                    Tooltip(
                      message: 'Close upload',
                      excludeFromSemantics: true,
                      child: GlassAction(
                        onPressed: onClose,
                        compact: true,
                        semanticLabel: 'Close upload',
                        child: const Icon(Icons.close_rounded),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              content,
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 20),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: actions,
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.label, {super.key});

  final String label;

  static bool compact(BuildContext context, double width) =>
      width < 700 || MediaQuery.textScalerOf(context).scale(16) > 24;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      label,
      style: const TextStyle(
        color: AppColors.textPrimary,
        fontSize: 28,
        fontWeight: FontWeight.bold,
      ),
    ),
  );
}

class CatalogCard extends StatelessWidget {
  const CatalogCard({
    super.key,
    required this.icon,
    required this.title,
    required this.metadata,
    this.metadataMaxLines,
    this.onOpen,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String metadata;
  final int? metadataMaxLines;
  final VoidCallback? onOpen;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Card(
    color: AppColors.surface,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    child: InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.topStart,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Icon(icon, color: AppColors.accent),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      metadata,
                      maxLines: metadataMaxLines,
                      overflow: metadataMaxLines == null
                          ? null
                          : TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (trailing case final action?) ...[
              const SizedBox(width: 8),
              action,
            ],
          ],
        ),
      ),
    ),
  );
}

typedef GlassMenuAction = ({
  String label,
  IconData icon,
  bool destructive,
  VoidCallback onPressed,
});

class GlassOverflowMenu extends StatelessWidget {
  const GlassOverflowMenu({
    super.key,
    required this.label,
    required this.actions,
    this.enabled = true,
  });

  final String label;
  final List<GlassMenuAction> actions;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final itemStyle = MenuItemButton.styleFrom(
      foregroundColor: AppColors.textPrimary,
      overlayColor: AppColors.accent,
      splashFactory: NoSplash.splashFactory,
      minimumSize: const Size(160, 44),
      shape: const StadiumBorder(),
    );

    return MenuAnchor(
      crossAxisUnconstrained: false,
      alignmentOffset: const Offset(0, 6),
      consumeOutsideTap: true,
      style: const MenuStyle(
        alignment: AlignmentDirectional.bottomStart,
        backgroundColor: WidgetStatePropertyAll(Colors.transparent),
        surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
        elevation: WidgetStatePropertyAll(0),
        padding: WidgetStatePropertyAll(EdgeInsets.zero),
      ),
      builder: (context, controller, _) => Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: Semantics(
          expanded: controller.isOpen,
          label: label,
          child: IconButton(
            style: IconButton.styleFrom(
              minimumSize: const Size.square(48),
              padding: EdgeInsets.zero,
              foregroundColor: AppColors.textPrimary,
              overlayColor: AppColors.accent,
              splashFactory: NoSplash.splashFactory,
            ),
            onPressed: enabled
                ? () =>
                      controller.isOpen ? controller.close() : controller.open()
                : null,
            icon: SizedBox.square(
              dimension: 32,
              child: Opacity(
                opacity: enabled ? 1 : 0.52,
                child: GlassSurface(
                  highlight: controller.isOpen ? AppColors.accent : null,
                  child: const Icon(Icons.more_horiz_rounded, size: 18),
                ),
              ),
            ),
          ),
        ),
      ),
      menuChildren: [
        GlassSurface(
          radius: 22,
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (index, action) in actions.indexed)
                  MenuItemButton(
                    autofocus: index == 0,
                    style: action.destructive
                        ? itemStyle.copyWith(
                            foregroundColor: const WidgetStatePropertyAll(
                              glassError,
                            ),
                          )
                        : itemStyle,
                    leadingIcon: Icon(action.icon),
                    onPressed: enabled ? action.onPressed : null,
                    child: Text(action.label),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
