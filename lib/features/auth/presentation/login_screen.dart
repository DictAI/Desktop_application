import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import 'auth_notifier.dart';
import 'auth_ui.dart';
import 'particle_logo.dart';

export 'auth_ui.dart' show AuthNotice;

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.initialVerification = false});
  final bool initialVerification;
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen>
    with WidgetsBindingObserver {
  late final AuthNotifier _auth;
  var _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _code = TextEditingController();
  final _codeFocus = FocusNode();
  late final TapGestureRecognizer _privacyTap;
  String? _emailError;
  static const _welcomeButtonStyle = TextStyle(
    fontSize: 19,
    fontWeight: FontWeight.w600,
  );
  Timer? _timer, _noticeTimer;
  MethodChannel? _appleChannel;
  bool _sheet = false,
      _signUp = true,
      _verify = false,
      _codeError = false,
      _appleBusy = false,
      _finishing = false;
  String? _notice;
  bool _noticeError = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _auth = ref.read(authNotifierProvider.notifier);
    _privacyTap = TapGestureRecognizer()..onTap = _privacy;
    final state = ref.read(authNotifierProvider);
    _email.text = state.pending?.email ?? state.emailHint ?? '';
    _notice = state.errorMessage;
    _sheet = widget.initialVerification && state.pending != null;
    _verify = _sheet;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      _auth.checkRegistrationExpiry();
      if (_sheet || ref.read(authNotifierProvider).retryUntil != null)
        setState(() {});
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _auth.checkRegistrationExpiry();
      setState(() {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _noticeTimer?.cancel();
    _appleChannel?.setMethodCallHandler(null);
    _auth.abandonPublicPage(verification: false);
    for (final controller in [_name, _email, _password, _confirm, _code]) {
      controller.dispose();
    }
    _codeFocus.dispose();
    _privacyTap.dispose();
    super.dispose();
  }

  void _notify(String message, {bool error = true}) {
    if (!mounted) return;
    _noticeTimer?.cancel();
    setState(() {
      _notice = message;
      _noticeError = error;
    });
    _noticeTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _notice = null);
    });
  }

  void _connectApple(int id) {
    _appleChannel?.setMethodCallHandler(null);
    final channel = MethodChannel('sobrano/apple/$id');
    _appleChannel = channel;
    channel.setMethodCallHandler((call) async {
      if (!mounted || _appleChannel != channel) return null;
      if (call.method == 'prepare') {
        if (_sheet ||
            _appleBusy ||
            ref.read(authNotifierProvider).status == AuthStatus.loading ||
            ref.read(authNotifierProvider).pending != null)
          return null;
        setState(() => _appleBusy = true);
        try {
          return await _auth.prepareApple();
        } catch (_) {
          if (mounted) {
            setState(() => _appleBusy = false);
            _notify('Apple sign-in is temporarily unavailable.');
          }
          return null;
        }
      }
      if (call.method == 'cancelled') {
        setState(() => _appleBusy = false);
        return null;
      }
      if (call.method == 'authorized' || call.method == 'failed') {
        final credential = call.method == 'authorized'
            ? Map<String, String>.from(call.arguments as Map)
            : null;
        await _auth.appleLogin(credential, _goHome);
        if (mounted) setState(() => _appleBusy = false);
      }
      return null;
    });
  }

  void _goHome() {
    if (mounted) context.go('/record');
  }

  void _openSheet() {
    if (_appleBusy || _finishing) return;
    final pending = ref.read(authNotifierProvider).pending;
    setState(() {
      _sheet = true;
      if (pending != null) _email.text = pending.email;
    });
    if (pending != null) _openVerification();
  }

  void _closeSheet() {
    if (ref.read(authNotifierProvider).status == AuthStatus.loading) return;
    FocusScope.of(context).unfocus();
    _password.clear();
    _confirm.clear();
    setState(() {
      _sheet = false;
      _verify = false;
    });
  }

  void _switchForm() {
    FocusScope.of(context).unfocus();
    _password.clear();
    _confirm.clear();
    setState(() {
      _signUp = !_signUp;
      _emailError = null;
      _form = GlobalKey<FormState>();
      _notice = null;
    });
  }

  void _openVerification() {
    if (!mounted || ref.read(authNotifierProvider).pending == null) return;
    FocusScope.of(context).unfocus();
    _password.clear();
    _confirm.clear();
    _code.clear();
    setState(() {
      _sheet = true;
      _verify = true;
      _codeError = false;
      _notice = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _verify) _codeFocus.requestFocus();
    });
  }

  void _closeVerification() {
    if (ref.read(authNotifierProvider).status == AuthStatus.loading) return;
    _codeFocus.unfocus();
    _code.clear();
    setState(() {
      _verify = false;
      _codeError = false;
      _notice = null;
    });
  }

  Future<void> _submit() async {
    final current = ref.read(authNotifierProvider);
    if (current.pending != null) {
      _openVerification();
      return;
    }
    if (!(_form.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    if (_signUp) {
      await _auth.register(
        displayName: _name.text.trim(),
        email: _email.text,
        password: _password.text,
        onSuccess: _openVerification,
      );
    } else {
      await _auth.login(
        email: _email.text,
        password: _password.text,
        onSuccess: _goHome,
      );
      // A password-authenticated but unverified legacy user can obtain a fresh
      // challenge via the same protected, rate-limited registration flow.
      if (mounted && ref.read(authNotifierProvider).offerRecovery) {
        await _auth.register(
          email: _email.text,
          password: _password.text,
          onSuccess: _openVerification,
        );
      }
    }
  }

  Future<void> _abandonPending() async {
    // Revoke only this pending capability; server quotas remain authoritative.
    FocusScope.of(context).unfocus();
    _noticeTimer?.cancel();
    for (final controller in [_name, _email, _password, _confirm, _code]) {
      controller.clear();
    }
    setState(() {
      _signUp = true;
      _verify = false;
      _codeError = false;
      _emailError = null;
      _notice = null;
      _form = GlobalKey<FormState>();
    });
    await _auth.cancelRegistration();
  }

  int _remaining(DateTime? deadline) => deadline == null
      ? 0
      : (deadline.difference(_auth.now).inMilliseconds / 1000).ceil().clamp(
          0,
          2147483647,
        );
  String _countdown(int seconds) =>
      '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';

  Future<void> _privacy() async {
    try {
      if (await launchUrl(
        Uri.parse('https://sobrano.ai/privacy.html'),
        mode: LaunchMode.externalApplication,
      ))
        return;
    } catch (_) {}
    _notify('Could not open Privacy Policy.');
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(authNotifierProvider);
    ref.listen(authNotifierProvider, (previous, next) {
      if (next.phase == ActivationPhase.verified && !_finishing) {
        _codeFocus.unfocus();
        setState(() {
          _verify = false;
          _sheet = false;
          _finishing = true;
        });
        Future.delayed(authMotion(context), () {
          if (mounted &&
              ref.read(authNotifierProvider).phase ==
                  ActivationPhase.verified) {
            _goHome();
          }
        });
        return;
      }
      if (previous?.pending != null && next.pending == null) {
        _codeFocus.unfocus();
        setState(() {
          _verify = false;
          _signUp = next.editEmail;
          _form = GlobalKey<FormState>();
        });
      }
      if (_verify &&
          previous?.pending?.challengeId != next.pending?.challengeId) {
        _code.clear();
        setState(() => _codeError = false);
      }
      if (next.errorMessage != null && !identical(previous, next)) {
        if (_signUp && next.errorCode == 'email_already_exists') {
          setState(() {
            _emailError = 'An account with this email already exists.';
            _notice = null;
          });
        } else if (_verify &&
            next.errorCode == 'invalid_code' &&
            previous?.phase == ActivationPhase.verifying) {
          _code.clear();
          setState(() => _codeError = true);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _verify && _codeError) _codeFocus.requestFocus();
          });
          _notify('Incorrect verification code');
        } else {
          _notify(next.errorMessage!);
        }
      } else if (_verify &&
          previous?.phase == ActivationPhase.resending &&
          next.status == AuthStatus.idle) {
        _code.clear();
        setState(() => _codeError = false);
        _notify('A new code has been requested.', error: false);
      }
    });
    final busy = state.status == AuthStatus.loading;
    final duration = authMotion(context);
    final light = ThemeData.light(useMaterial3: true).copyWith(
      colorScheme: const ColorScheme.light(
        primary: Colors.black,
        secondary: AuthPalette.mint,
        error: AuthPalette.error,
        surface: Colors.white,
      ),
      textTheme: ThemeData.light().textTheme.apply(
        fontFamily: 'Manrope',
        bodyColor: Colors.black,
        displayColor: Colors.black,
      ),
    );
    return Theme(
      data: light,
      child: PopScope(
        canPop: !_sheet && !_verify,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) {
            if (_verify) {
              _closeVerification();
            } else if (_sheet) {
              _closeSheet();
            }
          }
        },
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: Scaffold(
            resizeToAvoidBottomInset: false,
            backgroundColor: Colors.black,
            body: Stack(
              fit: StackFit.expand,
              children: [
                ExcludeSemantics(
                  excluding: _sheet,
                  child: IgnorePointer(
                    ignoring: _sheet,
                    child: _welcome(state),
                  ),
                ),
                AnimatedSwitcher(
                  duration: duration,
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, a) =>
                      FadeTransition(opacity: a, child: child),
                  child: _sheet
                      ? GestureDetector(
                          key: const ValueKey('sheet-scrim'),
                          onTap: _closeSheet,
                          child: Container(
                            color: Colors.black.withValues(alpha: .42),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                AnimatedSwitcher(
                  duration: duration,
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, a) => SlideTransition(
                    position: Tween(
                      begin: const Offset(0, 1),
                      end: Offset.zero,
                    ).animate(a),
                    child: child,
                  ),
                  child: _sheet
                      ? KeyedSubtree(
                          key: const ValueKey('email-sheet'),
                          child: ExcludeSemantics(
                            excluding: _verify,
                            child: IgnorePointer(
                              ignoring: _verify,
                              child: _emailSheet(state),
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                AnimatedSwitcher(
                  duration: duration,
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, a) => AnimatedBuilder(
                    animation: a,
                    builder: (context, _) {
                      return FadeTransition(
                        opacity: a,
                        child: child is SizedBox
                            ? child
                            : Stack(
                                fit: StackFit.expand,
                                children: [
                                  BackdropFilter(
                                    filter: ImageFilter.blur(
                                      sigmaX: 9 * a.value,
                                      sigmaY: 9 * a.value,
                                    ),
                                    child: Container(
                                      color: Colors.black.withValues(
                                        alpha: .28 * a.value,
                                      ),
                                    ),
                                  ),
                                  ScaleTransition(
                                    scale: Tween(
                                      begin: .94,
                                      end: 1.0,
                                    ).animate(a),
                                    child: child,
                                  ),
                                ],
                              ),
                      );
                    },
                  ),
                  child: _verify && state.pending != null
                      ? KeyedSubtree(
                          key: const ValueKey('verification-modal'),
                          child: _verification(state),
                        )
                      : const SizedBox.shrink(),
                ),
                if (_notice != null)
                  Positioned(
                    top: MediaQuery.viewPaddingOf(context).top + 8,
                    left: 18,
                    right: 18,
                    child: IgnorePointer(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: AuthNotice(
                            message: _notice!,
                            error: _noticeError,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (_appleBusy && !busy)
                  const Positioned(
                    top: 100,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _welcome(AuthState state) => SafeArea(
    child: LayoutBuilder(
      builder: (context, box) {
        final height = box.maxHeight;
        final logoSpace = (height * .47).clamp(150.0, 410.0);
        final blocked =
            state.status == AuthStatus.loading ||
            _appleBusy ||
            _finishing ||
            _remaining(state.retryUntil) > 0;
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: height),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: (height - 26).clamp(0, double.infinity),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Sobrano',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -.65,
                          ),
                        ),
                        SizedBox(
                          height: logoSpace,
                          child: Center(
                            child: ParticleLogo(
                              size: (box.maxWidth * .75).clamp(150.0, 310.0),
                              active: !_sheet && !_appleBusy,
                            ),
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'Welcome',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 48,
                                height: 1.12,
                                letterSpacing: -2,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'Your conversations, organized.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Color(0xFF969696),
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 34),
                            AuthButton(
                              label: 'Continue with Email',
                              labelStyle: _welcomeButtonStyle,
                              noPressEffect: true,
                              background: Colors.white,
                              foreground: Colors.black,
                              onPressed: blocked ? null : _openSheet,
                            ),
                            const SizedBox(height: 10),
                            if (Platform.isIOS &&
                                !_sheet &&
                                state.pending == null)
                              AbsorbPointer(
                                absorbing: blocked,
                                child: Container(
                                  height: 56,
                                  decoration: BoxDecoration(
                                    color: AuthPalette.apple,
                                    borderRadius: BorderRadius.circular(28),
                                    border: Border.all(
                                      color: AuthPalette.apple,
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: UiKitView(
                                    viewType: 'sobrano/apple',
                                    onPlatformViewCreated: _connectApple,
                                    layoutDirection: TextDirection.ltr,
                                  ),
                                ),
                              )
                            else
                              AuthButton(
                                label: 'Continue with Apple',
                                labelStyle: _welcomeButtonStyle,
                                icon: Icons.apple,
                                background: AuthPalette.apple,
                                foreground: Colors.white,
                                onPressed: () => _notify(
                                  state.pending != null
                                      ? 'Finish email verification or start again.'
                                      : 'Apple sign-in is available on iOS.',
                                ),
                              ),
                            const SizedBox(height: 20),
                            Text.rich(
                              TextSpan(
                                text:
                                    'By pressing “Continue with Email” or “Continue with Apple”, you agree to our ',
                                children: [
                                  TextSpan(
                                    text: 'Privacy Policy',
                                    recognizer: _privacyTap,
                                    style: const TextStyle(
                                      decoration: TextDecoration.underline,
                                      decorationColor: Color(0xFFB7B7B7),
                                    ),
                                  ),
                                  const TextSpan(text: '.'),
                                ],
                              ),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Color(0xFFB7B7B7),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );

  Widget _animateFormSize(BuildContext context, Widget child) =>
      authMotion(context) == Duration.zero
      ? child
      : AnimatedSize(
          duration: authMotion(context),
          curve: Curves.easeInOutCubic,
          alignment: Alignment.topCenter,
          child: child,
        );

  Widget _emailSheet(AuthState state) {
    final busy = state.status == AuthStatus.loading;
    final pending = state.pending;
    final retry = _remaining(state.retryUntil);
    return SafeArea(
      top: true,
      bottom: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Material(
              color: Colors.white,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(36),
              ),
              clipBehavior: Clip.antiAlias,
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(
                  24,
                  16,
                  24,
                  22 + MediaQuery.paddingOf(context).bottom,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton(
                        tooltip: 'Back',
                        onPressed: busy ? null : _closeSheet,
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          color: Colors.black,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    AnimatedSwitcher(
                      duration: authMotion(context),
                      child: Text(
                        _signUp ? 'Create an account' : 'Welcome back',
                        key: ValueKey(_signUp),
                        style: const TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -1.15,
                          height: 1.15,
                        ),
                      ),
                    ),
                    const SizedBox(height: 26),
                    _animateFormSize(
                      context,
                      Form(
                        key: _form,
                        child: AutofillGroup(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_signUp) ...[
                                AuthField(
                                  key: const ValueKey('field-Name'),
                                  label: 'Name',
                                  controller: _name,
                                  enabled: !busy && pending == null,
                                  autofillHints: const [AutofillHints.name],
                                  validator: (v) =>
                                      (v == null || v.trim().isEmpty)
                                      ? 'Name is required'
                                      : v.trim().runes.length > 64
                                      ? 'Use up to 64 characters'
                                      : null,
                                ),
                                const SizedBox(height: 10),
                              ],
                              AuthField(
                                key: const ValueKey('field-Email'),
                                label: 'Email',
                                controller: _email,
                                enabled: !busy && pending == null,
                                keyboardType: TextInputType.emailAddress,
                                autofillHints: const [AutofillHints.email],
                                validator: _validateEmail,
                                errorText: _signUp ? _emailError : null,
                                onChanged: (_) {
                                  if (_emailError != null) {
                                    setState(() => _emailError = null);
                                  }
                                },
                              ),
                              const SizedBox(height: 10),
                              AuthField(
                                key: const ValueKey('field-Password'),
                                label: 'Password',
                                controller: _password,
                                onChanged: (_) {
                                  if (_signUp && _confirm.text.isNotEmpty)
                                    _form.currentState?.validate();
                                },
                                enabled: !busy && pending == null,
                                password: true,
                                autofillHints: [
                                  _signUp
                                      ? AutofillHints.newPassword
                                      : AutofillHints.password,
                                ],
                                validator: _signUp
                                    ? _validateNewPassword
                                    : _validatePassword,
                                action: _signUp
                                    ? TextInputAction.next
                                    : TextInputAction.done,
                                onSubmitted: (_) {
                                  if (!_signUp && !busy && retry == 0)
                                    _submit();
                                },
                              ),
                              if (_signUp) ...[
                                const SizedBox(height: 10),
                                AuthField(
                                  key: const ValueKey('field-Confirm Password'),
                                  label: 'Confirm Password',
                                  controller: _confirm,
                                  enabled: !busy && pending == null,
                                  password: true,
                                  validator: (v) => v == null || v.isEmpty
                                      ? 'Please confirm your password'
                                      : v != _password.text
                                      ? 'Passwords do not match'
                                      : null,
                                  action: TextInputAction.done,
                                  onSubmitted: (_) {
                                    if (!busy && retry == 0) _submit();
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    AuthButton(
                      label: pending != null
                          ? 'Verify email'
                          : _signUp
                          ? 'Create account'
                          : 'Log in',
                      onPressed: busy || retry > 0 ? null : _submit,
                      loading: busy && !_verify,
                    ),
                    if (pending != null && !_verify)
                      TextButton(
                        onPressed: busy ? null : _abandonPending,
                        style: TextButton.styleFrom(
                          overlayColor: Colors.transparent,
                          splashFactory: NoSplash.splashFactory,
                        ),
                        child: const Text('Start a new registration'),
                      ),
                    if (retry > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          'Try again in ${retry}s',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    const SizedBox(height: 12),
                    if (pending == null)
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            _signUp
                                ? 'Already have an account?'
                                : "Don't have an account?",
                            style: const TextStyle(
                              fontSize: 13,
                              color: AuthPalette.muted,
                            ),
                          ),
                          TextButton(
                            onPressed: busy ? null : _switchForm,
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                            ),
                            child: Text(
                              _signUp ? 'Log in' : 'Sign up',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _verification(AuthState state) {
    final pending = state.pending!;
    final busy = state.status == AuthStatus.loading;
    final resend = _remaining(pending.resendAt);
    final verifyWait = _remaining(pending.verifyAt);
    final canVerify =
        _code.text.length == CodeCapsules.length && !busy && verifyWait == 0;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          MediaQuery.viewInsetsOf(context).bottom + 8,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Material(
              color: Colors.black,
              borderRadius: BorderRadius.circular(32),
              clipBehavior: Clip.antiAlias,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(19, 8, 19, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: IconButton(
                        tooltip: 'Close verification',
                        onPressed: busy ? null : _closeVerification,
                        icon: const Icon(Icons.close, color: Colors.white),
                      ),
                    ),
                    const Text(
                      'Verify your email',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        height: 1.12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.8,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Enter the code sent to',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFFAAAAAA), fontSize: 14),
                    ),
                    Text(
                      pending.email,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 26),
                    CodeCapsules(
                      controller: _code,
                      focus: _codeFocus,
                      error: _codeError,
                      enabled: !busy,
                      onChanged: () => setState(() {
                        _codeError = false;
                        if (_notice == "Incorrect verification code")
                          _notice = null;
                      }),
                    ),
                    if (verifyWait > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          'Try again in ${_countdown(verifyWait)}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Color(0xFFAAAAAA)),
                        ),
                      ),
                    const SizedBox(height: 22),
                    Center(
                      child: AnimatedContainer(
                        duration: authMotion(context),
                        decoration: BoxDecoration(
                          color: resend > 0 || busy
                              ? const Color(0xFF333333)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(32),
                          border: Border.all(
                            color: resend > 0 || busy
                                ? Colors.transparent
                                : Colors.white,
                          ),
                        ),
                        child: TextButton(
                          onPressed: busy || resend > 0
                              ? null
                              : () => _auth.resendCode(onSuccess: () {}),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 12,
                            ),
                            foregroundColor: Colors.black,
                            disabledForegroundColor: const Color(0xFFAAAAAA),
                          ),
                          child: Text(
                            state.phase == ActivationPhase.resending
                                ? 'Sending…'
                                : resend > 0
                                ? 'Resend code in ${_countdown(resend)}'
                                : 'Resend code',
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Center(
                      child: AnimatedContainer(
                        duration: authMotion(context),
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          color: canVerify
                              ? Colors.white
                              : const Color(0xFF333333),
                          shape: BoxShape.circle,
                        ),
                        child: IconButton(
                          tooltip: 'Confirm code',
                          key: const ValueKey('verify-submit'),
                          onPressed: canVerify
                              ? () => _auth.verifyEmail(_code.text)
                              : null,
                          icon: state.phase == ActivationPhase.verifying
                              ? const SizedBox.square(
                                  dimension: 21,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Icon(
                                  Icons.check_rounded,
                                  size: 29,
                                  color: canVerify
                                      ? Colors.black
                                      : const Color(0xFFAAAAAA),
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String? _validateEmail(String? value) {
  if (value == null || value.trim().isEmpty) return 'Email is required';
  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value.trim()))
    return 'Enter a valid email';
  return null;
}

String? _validatePassword(String? value) =>
    value == null || value.isEmpty ? 'Password is required' : null;
String? _validateNewPassword(String? value) {
  final missing = _validatePassword(value);
  if (missing != null) return missing;
  if (utf8.encode(value!).length > 72)
    return 'Password is too long. Use fewer characters';
  if (utf8.encode(value).length < 8)
    return 'Password must be at least 8 UTF-8 bytes';
  return null;
}
