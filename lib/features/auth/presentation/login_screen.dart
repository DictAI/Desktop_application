import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/glass_widgets.dart';
import 'auth_notifier.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final AuthNotifier _auth;
  int _selectedTab = 0;

  final _loginFormKey = GlobalKey<FormState>();
  final _registerFormKey = GlobalKey<FormState>();
  final _confirmFieldKey = GlobalKey<FormFieldState<String>>();
  final _authNoticeKey = GlobalKey();
  Timer? _retryTimer;

  final _loginEmailCtrl = TextEditingController();
  final _loginPasswordCtrl = TextEditingController();
  final _regEmailCtrl = TextEditingController();
  final _regPasswordCtrl = TextEditingController();
  final _regConfirmCtrl = TextEditingController();

  bool _loginPasswordVisible = false;
  bool _regPasswordVisible = false;
  bool _regConfirmVisible = false;

  @override
  void initState() {
    super.initState();
    _auth = ref.read(authNotifierProvider.notifier);
    final initial = ref.read(authNotifierProvider);
    _loginEmailCtrl.text = initial.emailHint ?? '';
    _regEmailCtrl.text = initial.emailHint ?? '';
    _selectedTab = initial.editEmail ? 1 : 0;
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: _selectedTab,
    );
    _retryTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && ref.read(authNotifierProvider).retryUntil != null) {
        setState(() {});
      }
    });
    _tabController.addListener(() {
      if (_selectedTab == _tabController.index) return;
      FocusScope.of(context).unfocus();
      ref
          .read(authNotifierProvider.notifier)
          .cancelActivation(
            email: _selectedTab == 1
                ? _regEmailCtrl.text
                : _loginEmailCtrl.text,
          );
      _loginPasswordCtrl.clear();
      _regPasswordCtrl.clear();
      _regConfirmCtrl.clear();
      setState(() {
        _selectedTab = _tabController.index;
      });
    });
  }

  @override
  void dispose() {
    _auth.abandonPublicPage(verification: false);
    _retryTimer?.cancel();
    _tabController.dispose();
    _loginEmailCtrl.dispose();
    _loginPasswordCtrl.dispose();
    _regEmailCtrl.dispose();
    _regPasswordCtrl.dispose();
    _regConfirmCtrl.dispose();
    super.dispose();
  }

  void _handleLogin() {
    if (!_loginFormKey.currentState!.validate()) return;
    ref
        .read(authNotifierProvider.notifier)
        .login(
          email: _loginEmailCtrl.text,
          password: _loginPasswordCtrl.text,
          onSuccess: () {
            if (mounted) context.go('/record');
          },
        );
  }

  void _handleRegister() {
    if (!_registerFormKey.currentState!.validate()) return;
    ref
        .read(authNotifierProvider.notifier)
        .register(
          email: _regEmailCtrl.text,
          password: _regPasswordCtrl.text,
          onSuccess: () {
            if (!mounted) return;
            _regPasswordCtrl.clear();
            _regConfirmCtrl.clear();
            _loginPasswordCtrl.clear();
            context.go('/verify-email');
          },
        );
  }

  Duration get _motionDuration => MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : _glassTransition;

  Widget _animateSize(Widget child) => _motionDuration == Duration.zero
      ? child
      : AnimatedSize(
          duration: _motionDuration,
          curve: _glassCurve,
          clipBehavior: Clip.none,
          child: child,
        );

  void _revealNotice(bool Function() isCurrent) {
    final duration = _motionDuration;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (duration != Duration.zero) {
        await Future<void>.delayed(duration);
      }
      if (!mounted || !isCurrent()) return;
      final noticeContext = _authNoticeKey.currentContext;
      if (noticeContext != null && noticeContext.mounted) {
        await Scrollable.ensureVisible(
          noticeContext,
          duration: duration,
          curve: _glassCurve,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);
    final isLoading = authState.status == AuthStatus.loading;
    final errorMessage = authState.errorMessage;
    final notice = errorMessage ?? authState.notice;
    final remaining = authState.retryUntil?.difference(
      ref.read(authNotifierProvider.notifier).now,
    );
    final retrySeconds = remaining == null || remaining.isNegative
        ? 0
        : (remaining.inMilliseconds / 1000).ceil();
    ref.listen(authNotifierProvider, (_, next) {
      if (next.errorMessage != null) {
        _revealNotice(() => identical(ref.read(authNotifierProvider), next));
      }
    });

    final isLogin = _selectedTab == 0;
    final onSubmit = isLoading || retrySeconds > 0
        ? null
        : (isLogin ? _handleLogin : _handleRegister);
    return Scaffold(
      backgroundColor: AppColors.atmosphereBase,
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppColors.atmosphereGradient),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 600;
              final tabHeight =
                  46 + MediaQuery.textScalerOf(context).scale(14) - 14;
              final horizontalPadding = compact ? 22.0 : 38.0;
              final cardWidth = (constraints.maxWidth - 32).clamp(0.0, 440.0);
              final cardBorder = Border.all(color: const Color(0x22C2B6FF));
              final fieldWidth =
                  (cardWidth -
                          2 * horizontalPadding -
                          cardBorder.dimensions.horizontal)
                      .clamp(0.0, cardWidth);
              final card = Container(
                key: const ValueKey('auth-card'),
                width: cardWidth,
                padding: EdgeInsets.symmetric(
                  horizontal: horizontalPadding,
                  vertical: 24,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xE61B192D),
                  borderRadius: BorderRadius.circular(32),
                  border: cardBorder,
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x44000000),
                      blurRadius: 40,
                      offset: Offset(0, 14),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Image.asset(
                        'assets/auth/sobrano-mark.png',
                        width: 76,
                        height: 76,
                        excludeFromSemantics: true,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Sobrano',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 32,
                        height: 1.15,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const ShapeDecoration(
                        color: Color(0xFF302D45),
                        shape: StadiumBorder(),
                      ),
                      child: TabBar(
                        controller: _tabController,
                        indicatorSize: TabBarIndicatorSize.tab,
                        indicator: const ShapeDecoration(
                          color: AppColors.accent,
                          shape: StadiumBorder(),
                        ),
                        dividerColor: Colors.transparent,
                        labelColor: AppColors.textPrimary,
                        unselectedLabelColor: const Color(0xFFCDC9DD),
                        labelPadding: EdgeInsets.zero,
                        labelStyle: const TextStyle(
                          fontFamily: AppTheme.fontFamily,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                        tabs: [
                          Tab(text: 'Sign In', height: tabHeight),
                          Tab(text: 'Sign Up', height: tabHeight),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (isLogin)
                      _LoginForm(
                        formKey: _loginFormKey,
                        enabled: !isLoading,
                        emailCtrl: _loginEmailCtrl,
                        passwordCtrl: _loginPasswordCtrl,
                        passwordVisible: _loginPasswordVisible,
                        onTogglePassword: () => setState(
                          () => _loginPasswordVisible = !_loginPasswordVisible,
                        ),
                        onSubmit: onSubmit,
                      )
                    else
                      _RegisterForm(
                        formKey: _registerFormKey,
                        enabled: !isLoading,
                        emailCtrl: _regEmailCtrl,
                        passwordCtrl: _regPasswordCtrl,
                        confirmCtrl: _regConfirmCtrl,
                        confirmFieldKey: _confirmFieldKey,
                        passwordVisible: _regPasswordVisible,
                        confirmVisible: _regConfirmVisible,
                        onTogglePassword: () => setState(
                          () => _regPasswordVisible = !_regPasswordVisible,
                        ),
                        onToggleConfirm: () => setState(
                          () => _regConfirmVisible = !_regConfirmVisible,
                        ),
                        onSubmit: onSubmit,
                      ),
                    const SizedBox(height: 8),
                    Center(
                      child: FractionallySizedBox(
                        widthFactor: 0.84,
                        child: _SubmitButton(
                          isLoading: isLoading,
                          label: isLogin ? 'Sign In' : 'Create Account',
                          onPressed: onSubmit,
                        ),
                      ),
                    ),
                    if (retrySeconds > 0)
                      Text(
                        'Try again in ${retrySeconds}s',
                        textAlign: TextAlign.center,
                      ),
                    if (authState.offerRecovery)
                      TextButton(
                        onPressed: isLoading
                            ? null
                            : () {
                                if (authState.pending != null) {
                                  context.go('/verify-email');
                                } else {
                                  _tabController.animateTo(1);
                                }
                              },
                        child: Text(
                          authState.pending != null
                              ? 'Continue registration'
                              : 'Sign up again',
                        ),
                      ),
                  ],
                ),
              );

              return CustomScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      20,
                      16,
                      notice == null ? 20 : 0,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: _animateSize(
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: notice == null
                                ? (constraints.maxHeight - 40).clamp(
                                    0.0,
                                    constraints.maxHeight,
                                  )
                                : 0,
                          ),
                          child: Center(child: card),
                        ),
                      ),
                    ),
                  ),
                  if (notice != null)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: AuthNotice(
                            key: _authNoticeKey,
                            message: notice,
                            highlight: errorMessage == null
                                ? AppColors.success
                                : glassError,
                            width: fieldWidth,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

// Вспомогательные виджеты

class AuthNotice extends StatelessWidget {
  const AuthNotice({
    required super.key,
    required this.message,
    required this.highlight,
    required this.width,
  });

  final String message;
  final Color highlight;
  final double width;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      liveRegion: true,
      label: message,
      child: SizedBox(
        key: const ValueKey('auth-notice'),
        width: width,
        child: GlassSurface(
          height: GlassFieldMetrics(context).inputHeight,
          highlight: highlight,
          child: Center(
            child: SingleChildScrollView(
              primary: false,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: ExcludeSemantics(
                child: Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LoginForm extends StatelessWidget {
  final GlobalKey<FormState> formKey;
  final bool enabled;
  final TextEditingController emailCtrl;
  final TextEditingController passwordCtrl;
  final bool passwordVisible;
  final VoidCallback onTogglePassword;
  final VoidCallback? onSubmit;

  const _LoginForm({
    required this.formKey,
    required this.enabled,
    required this.emailCtrl,
    required this.passwordCtrl,
    required this.passwordVisible,
    required this.onTogglePassword,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    final fieldInset =
        (GlassFieldMetrics(context).slotHeight + _fieldSpacing) / 2;
    return Form(
      key: formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: fieldInset),
          GlassTextField(
            enabled: enabled,
            inputKey: const ValueKey('auth-field-Email'),
            controller: emailCtrl,
            label: 'Email',
            leadingIcon: Icons.mail_outline_rounded,
            keyboardType: TextInputType.emailAddress,
            validator: _validateEmail,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: _fieldSpacing),
          GlassTextField(
            enabled: enabled,
            inputKey: const ValueKey('auth-field-Password'),
            controller: passwordCtrl,
            label: 'Password',
            leadingIcon: Icons.lock_outline_rounded,
            obscureText: !passwordVisible,
            validator: _validatePassword,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => onSubmit?.call(),
            suffixIcon: IconButton(
              tooltip: passwordVisible ? 'Hide password' : 'Show password',
              icon: Icon(
                passwordVisible ? Icons.visibility_off : Icons.visibility,
                color: _fieldTextMuted,
                size: 20,
              ),
              onPressed: onTogglePassword,
            ),
          ),
          SizedBox(height: fieldInset),
        ],
      ),
    );
  }
}

class _RegisterForm extends StatelessWidget {
  final GlobalKey<FormState> formKey;
  final bool enabled;
  final TextEditingController emailCtrl;
  final TextEditingController passwordCtrl;
  final TextEditingController confirmCtrl;
  final GlobalKey<FormFieldState<String>> confirmFieldKey;
  final bool passwordVisible;
  final bool confirmVisible;
  final VoidCallback onTogglePassword;
  final VoidCallback onToggleConfirm;
  final VoidCallback? onSubmit;

  const _RegisterForm({
    required this.formKey,
    required this.enabled,
    required this.emailCtrl,
    required this.passwordCtrl,
    required this.confirmCtrl,
    required this.confirmFieldKey,
    required this.passwordVisible,
    required this.confirmVisible,
    required this.onTogglePassword,
    required this.onToggleConfirm,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    return Form(
      key: formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GlassTextField(
            enabled: enabled,
            inputKey: const ValueKey('auth-field-Email'),
            controller: emailCtrl,
            label: 'Email',
            leadingIcon: Icons.mail_outline_rounded,
            keyboardType: TextInputType.emailAddress,
            validator: _validateEmail,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: _fieldSpacing),
          GlassTextField(
            enabled: enabled,
            inputKey: const ValueKey('auth-field-Password'),
            controller: passwordCtrl,
            label: 'Password',
            leadingIcon: Icons.lock_outline_rounded,
            obscureText: !passwordVisible,
            validator: _validateNewPassword,
            onChanged: () {
              if (confirmCtrl.text.isNotEmpty) {
                confirmFieldKey.currentState?.validate();
              }
            },
            textInputAction: TextInputAction.next,
            suffixIcon: IconButton(
              tooltip: passwordVisible ? 'Hide password' : 'Show password',
              icon: Icon(
                passwordVisible ? Icons.visibility_off : Icons.visibility,
                color: _fieldTextMuted,
                size: 20,
              ),
              onPressed: onTogglePassword,
            ),
          ),
          const SizedBox(height: _fieldSpacing),
          GlassTextField(
            enabled: enabled,
            controller: confirmCtrl,
            formFieldKey: confirmFieldKey,
            inputKey: const ValueKey('auth-field-Confirm Password'),
            label: 'Confirm Password',
            leadingIcon: Icons.lock_outline_rounded,
            obscureText: !confirmVisible,
            validator: (v) {
              if (v == null || v.isEmpty) {
                return 'Please confirm your password';
              }
              if (v != passwordCtrl.text) return 'Passwords do not match';
              return null;
            },
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => onSubmit?.call(),
            suffixIcon: IconButton(
              tooltip: confirmVisible
                  ? 'Hide confirmation password'
                  : 'Show confirmation password',
              icon: Icon(
                confirmVisible ? Icons.visibility_off : Icons.visibility,
                color: _fieldTextMuted,
                size: 20,
              ),
              onPressed: onToggleConfirm,
            ),
          ),
        ],
      ),
    );
  }
}

const _fieldSpacing = 4.0;
const _fieldTextMuted = Color(0xFFC6C1D8);
const _glassTransition = Duration(milliseconds: 320);
const _glassCurve = Curves.easeInOutCubic;

class _SubmitButton extends StatelessWidget {
  final bool isLoading;
  final String label;
  final VoidCallback? onPressed;

  const _SubmitButton({
    required this.isLoading,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    const labelStyle = TextStyle(
      inherit: false,
      fontFamily: AppTheme.fontFamily,
      color: AppColors.textPrimary,
      fontSize: 15,
      fontWeight: FontWeight.w600,
    );

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.accent,
          disabledBackgroundColor: AppColors.surfaceElevated,
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // The longer label reserves the same space at large text sizes.
            ExcludeSemantics(
              child: Opacity(
                opacity: 0,
                child: RichText(
                  text: const TextSpan(
                    text: 'Create Account',
                    style: labelStyle,
                  ),
                  textScaler: MediaQuery.textScalerOf(context),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            if (isLoading)
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.textPrimary,
                  semanticsLabel: 'Authentication in progress',
                ),
              )
            else
              Text(label, textAlign: TextAlign.center, style: labelStyle),
          ],
        ),
      ),
    );
  }
}

// Validators (вынесены как функции — переиспользуются в обеих формах)

String? _validateEmail(String? value) {
  if (value == null || value.trim().isEmpty) return 'Email is required';
  final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  if (!emailRegex.hasMatch(value.trim())) return 'Enter a valid email';
  return null;
}

String? _validatePassword(String? value) {
  if (value == null || value.isEmpty) return 'Password is required';
  return null;
}

String? _validateNewPassword(String? value) {
  final missing = _validatePassword(value);
  if (missing != null) return missing;
  if (utf8.encode(value!).length > 72) {
    return 'Password is too long. Use fewer characters';
  }
  if (utf8.encode(value).length < 8) {
    return 'Password must be at least 8 UTF-8 bytes';
  }
  return null;
}
