import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/glass_widgets.dart';
import 'auth_notifier.dart';
import 'login_screen.dart' show AuthNotice;

Future<bool> confirmRegistrationCancellation(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel registration?'),
        content: const Text(
          'This will end this registration attempt. You will need to sign up again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep registering'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancel registration'),
          ),
        ],
      ),
    ) ??
    false;

class EmailActivationScreen extends ConsumerStatefulWidget {
  const EmailActivationScreen({super.key});
  @override
  ConsumerState<EmailActivationScreen> createState() =>
      _EmailActivationScreenState();
}

class _EmailActivationScreenState extends ConsumerState<EmailActivationScreen>
    with WidgetsBindingObserver {
  late final AuthNotifier _auth;
  final _code = TextEditingController();
  final _form = GlobalKey<FormState>();
  Timer? _timer;
  bool _showingCancel = false;

  @override
  void initState() {
    super.initState();
    _auth = ref.read(authNotifierProvider.notifier);
    WidgetsBinding.instance.addObserver(this);
    // Ticks repaint only. Remaining time always comes from stored deadlines.
    _code.addListener(_changed);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _tick();
  }

  @override
  void dispose() {
    _auth.abandonPublicPage(verification: true);
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _code.removeListener(_changed);
    _code.dispose();
    super.dispose();
  }

  int _remaining(DateTime? deadline) {
    if (deadline == null) return 0;
    final delta = deadline.difference(
      ref.read(authNotifierProvider.notifier).now,
    );
    return delta.isNegative ? 0 : (delta.inMilliseconds / 1000).ceil();
  }

  void _verify() {
    if (_form.currentState?.validate() != true) return;
    ref.read(authNotifierProvider.notifier).verifyEmail(_code.text);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _tick() {
    if (!mounted) return;
    _auth.checkRegistrationExpiry();
    if (mounted) setState(() {});
  }

  String _countdown(int seconds) =>
      '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
  Future<void> _cancel() async {
    if (_showingCancel) return;
    _showingCancel = true;
    final id = ref.read(authNotifierProvider).pending?.registrationId;
    final confirmed = await confirmRegistrationCancellation(context);
    _showingCancel = false;
    if (!mounted ||
        !confirmed ||
        ref.read(authNotifierProvider).pending?.registrationId != id) {
      return;
    }
    _code.clear();
    unawaited(_auth.cancelRegistration());
    context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(authNotifierProvider);
    ref.listen(authNotifierProvider, (previous, next) {
      if (next.phase == ActivationPhase.verified) {
        _code.clear();
        context.go('/record');
      } else if (previous?.pending?.challengeId != next.pending?.challengeId) {
        _code.clear();
      }
    });
    final pending = state.pending;
    if (pending == null) return const Scaffold(body: SizedBox.shrink());
    final busy = state.status == AuthStatus.loading;
    final resend = _remaining(pending.resendAt);
    final verify = _remaining(pending.verifyAt);
    final expires = _remaining(pending.expiresAt);
    final notice = state.errorMessage ?? state.notice;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_cancel());
      },
      child: Scaffold(
        backgroundColor: AppColors.atmosphereBase,
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: AppColors.atmosphereGradient,
          ),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: GlassSurface(
                    radius: 32,
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Icon(
                            Icons.mark_email_unread_rounded,
                            size: 52,
                            color: AppColors.accent,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Verify your email',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            pending.email,
                            key: const ValueKey('verification-email'),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Check your email for the six-digit code. Delivery may take a moment.',
                          ),
                          const SizedBox(height: 12),
                          Form(
                            key: _form,
                            child: GlassTextField(
                              inputKey: const ValueKey('verification-code'),
                              controller: _code,
                              label: 'Verification code',
                              leadingIcon: Icons.password_rounded,
                              enabled: !busy,
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.done,
                              autofillHints: const [AutofillHints.oneTimeCode],
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(6),
                              ],
                              validator: (value) =>
                                  RegExp(r'^[0-9]{6}$').hasMatch(value ?? '')
                                  ? null
                                  : 'Enter the six-digit code.',
                              onFieldSubmitted: (_) {
                                if (!busy && verify == 0) _verify();
                              },
                            ),
                          ),
                          if (expires == 0)
                            const Text(
                              'This code may have expired. Request a new code.',
                            )
                          else
                            Text('Code expires in ${_countdown(expires)}'),
                          const SizedBox(height: 12),
                          ElevatedButton(
                            onPressed:
                                busy ||
                                    verify > 0 ||
                                    !RegExp(r'^[0-9]{6}$').hasMatch(_code.text)
                                ? null
                                : _verify,
                            child: Text(
                              state.phase == ActivationPhase.verifying
                                  ? 'Verifying…'
                                  : 'Verify email',
                            ),
                          ),
                          if (verify > 0)
                            Text('Try verification again in ${verify}s'),
                          TextButton(
                            onPressed: busy || resend > 0
                                ? null
                                : () {
                                    ref
                                        .read(authNotifierProvider.notifier)
                                        .resendCode(onSuccess: _code.clear);
                                  },
                            child: Text(
                              state.phase == ActivationPhase.resending
                                  ? 'Requesting code…'
                                  : resend > 0
                                  ? 'Resend code in ${_countdown(resend)}'
                                  : 'Resend code',
                            ),
                          ),
                          const Text(
                            'A new code does not reset verification attempt limits.',
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                          if (notice != null) ...[
                            const SizedBox(height: 12),
                            LayoutBuilder(
                              builder: (_, constraints) => AuthNotice(
                                key: const ValueKey('verification-notice'),
                                message: notice,
                                highlight: state.errorMessage == null
                                    ? AppColors.success
                                    : glassError,
                                width: constraints.maxWidth,
                              ),
                            ),
                          ],
                          TextButton(
                            onPressed: _cancel,
                            child: const Text('Cancel registration'),
                          ),
                        ],
                      ),
                    ),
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
