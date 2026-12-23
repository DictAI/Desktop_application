import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

abstract final class AuthPalette {
  static const mint = Color(0xFFA7F2E4);
  static const ink = Colors.black;
  static const paper = Colors.white;
  static const muted = Color(0xFF737373);
  static const field = Color(0xFFF3F3F3);
  static const line = Color(0xFFD8D8D8);
  static const error = Color(0xFFD12F38);
  static const apple = Color(0xFF303030);
}

Duration authMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 320);

class AuthButton extends StatelessWidget {
  const AuthButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.background = Colors.black,
    this.foreground = Colors.white,
    this.loading = false,
    this.icon,
    this.border,
    this.noPressEffect = false,
    this.labelStyle,
  });
  final String label;
  final VoidCallback? onPressed;
  final Color background, foreground;
  final bool loading;
  final IconData? icon;
  final BorderSide? border;
  final bool noPressEffect;
  final TextStyle? labelStyle;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: ElevatedButton(
      onPressed: loading ? null : onPressed,
      style:
          ElevatedButton.styleFrom(
            elevation: 0,
            overlayColor: noPressEffect ? Colors.transparent : null,
            splashFactory: noPressEffect ? NoSplash.splashFactory : null,
            shadowColor: Colors.transparent,
            backgroundColor: background,
            foregroundColor: foreground,
            disabledBackgroundColor: background == Colors.black
                ? const Color(0xFFB8B8B8)
                : AuthPalette.field,
            disabledForegroundColor: AuthPalette.muted,
            minimumSize: const Size.fromHeight(56),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
            textStyle:
                labelStyle ??
                const TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
            shape: StadiumBorder(side: border ?? BorderSide.none),
          ).copyWith(
            elevation: noPressEffect ? const WidgetStatePropertyAll(0) : null,
            surfaceTintColor: noPressEffect
                ? const WidgetStatePropertyAll(Colors.transparent)
                : null,
          ),
      child: loading
          ? SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: foreground,
              ),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 23),
                  const SizedBox(width: 8),
                ],
                Flexible(child: Text(label, textAlign: TextAlign.center)),
              ],
            ),
    ),
  );
}

class AuthField extends StatefulWidget {
  const AuthField({
    super.key,
    required this.label,
    required this.controller,
    this.validator,
    this.errorText,
    this.password = false,
    this.enabled = true,
    this.keyboardType,
    this.autofillHints,
    this.onChanged,
    this.action = TextInputAction.next,
    this.onSubmitted,
  });
  final String label;
  final TextEditingController controller;
  final FormFieldValidator<String>? validator;
  final String? errorText;
  final bool password, enabled;
  final TextInputType? keyboardType;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onChanged, onSubmitted;
  final TextInputAction action;
  @override
  State<AuthField> createState() => _AuthFieldState();
}

class _AuthFieldState extends State<AuthField> {
  bool _visible = false;
  @override
  Widget build(BuildContext context) => TextFormField(
    key: ValueKey('auth-field-${widget.label}'),
    controller: widget.controller,
    validator: widget.validator,
    forceErrorText: widget.errorText,
    enabled: widget.enabled,
    obscureText: widget.password && !_visible,
    enableSuggestions: !widget.password,
    autocorrect: !widget.password,
    keyboardType: widget.keyboardType,
    autofillHints: widget.autofillHints,
    textInputAction: widget.action,
    onFieldSubmitted: widget.onSubmitted,
    onChanged: widget.onChanged,
    cursorColor: AuthPalette.ink,
    style: const TextStyle(color: AuthPalette.ink, fontSize: 16),
    decoration: InputDecoration(
      hintText: widget.label,
      hintStyle: const TextStyle(color: AuthPalette.muted, fontSize: 15),
      filled: true,
      fillColor: AuthPalette.field,
      contentPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
      border: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(32)),
        borderSide: BorderSide.none,
      ),
      enabledBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(32)),
        borderSide: BorderSide.none,
      ),
      focusedBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(32)),
        borderSide: BorderSide(color: AuthPalette.ink, width: 1),
      ),
      errorBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(32)),
        borderSide: BorderSide(color: AuthPalette.error),
      ),
      focusedErrorBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(32)),
        borderSide: BorderSide(color: AuthPalette.error),
      ),
      errorStyle: const TextStyle(color: AuthPalette.error, fontSize: 12),
      errorMaxLines: 3,
      suffixIcon: widget.password
          ? Padding(
              padding: const EdgeInsets.only(right: 6),
              child: IconButton(
                tooltip: widget.label == 'Confirm Password'
                    ? (_visible
                          ? 'Hide confirmation password'
                          : 'Show confirmation password')
                    : (_visible ? 'Hide password' : 'Show password'),
                color: AuthPalette.muted,
                icon: Icon(
                  _visible
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 20,
                ),
                onPressed: widget.enabled
                    ? () => setState(() => _visible = !_visible)
                    : null,
              ),
            )
          : null,
    ),
  );
}

/// One accessible native editing surface preserves paste, selection, deletion,
/// keyboard and iOS one-time-code autofill. The six capsules render that value.
class CodeCapsules extends StatelessWidget {
  const CodeCapsules({
    super.key,
    required this.controller,
    required this.focus,
    required this.error,
    required this.enabled,
    required this.onChanged,
  });
  final TextEditingController controller;
  final FocusNode focus;
  final bool error, enabled;
  final VoidCallback onChanged;
  static const length = 6;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([controller, focus]),
    builder: (context, _) {
      final code = controller.text;
      final cursor = controller.selection.isValid
          ? controller.selection.extentOffset.clamp(0, length - 1)
          : code.length.clamp(0, length - 1);
      return SizedBox(
        height: 76,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ExcludeSemantics(
              child: Row(
                children: [
                  for (var i = 0; i < length; i++) ...[
                    if (i > 0) const SizedBox(width: 5),
                    Expanded(
                      child: AnimatedContainer(
                        duration: authMotion(context),
                        curve: Curves.easeOutCubic,
                        decoration: BoxDecoration(
                          color: i < code.length && !error
                              ? AuthPalette.mint
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(100),
                          border: Border.all(
                            color: error
                                ? AuthPalette.error
                                : i < code.length
                                ? AuthPalette.mint
                                : focus.hasFocus && cursor == i
                                ? Colors.white
                                : const Color(0xFF666666),
                            width: 1.4,
                          ),
                        ),
                        child: Center(
                          child: i < code.length
                              ? FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    code[i],
                                    style: const TextStyle(
                                      fontSize: 28,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.black,
                                    ),
                                  ),
                                )
                              : focus.hasFocus && cursor == i && !error
                              ? Container(
                                  width: 1.2,
                                  height: 28,
                                  color: Colors.white,
                                )
                              : const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            // The real TextField is transparent but receives taps, paste and autofill.
            Theme(
              data: Theme.of(context).copyWith(
                textSelectionTheme: const TextSelectionThemeData(
                  cursorColor: Colors.transparent,
                  selectionColor: Colors.transparent,
                  selectionHandleColor: Colors.transparent,
                ),
              ),
              child: Semantics(
                label: 'Verification code',
                child: TextField(
                  key: const ValueKey('verification-code'),
                  controller: controller,
                  focusNode: focus,
                  enabled: enabled,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(length),
                  ],
                  textInputAction: TextInputAction.done,
                  autocorrect: false,
                  enableSuggestions: false,
                  showCursor: false,
                  style: const TextStyle(
                    color: Colors.transparent,
                    fontSize: 24,
                  ),
                  decoration: const InputDecoration(
                    hintText: '',
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                  ),
                  onChanged: (_) => onChanged(),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class AuthNotice extends StatelessWidget {
  const AuthNotice({super.key, required this.message, this.error = true});
  final String message;
  final bool error;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      key: const ValueKey('auth-notice'),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: error ? AuthPalette.error : AuthPalette.line),
      ),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: error ? AuthPalette.error : AuthPalette.ink,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}
