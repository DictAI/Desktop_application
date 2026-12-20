import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/glass_widgets.dart';
import 'profile_notifier.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});
  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _visible = [false, false, false];

  @override
  void dispose() {
    _current.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _changePassword() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final changed = await ref
        .read(profileNotifierProvider.notifier)
        .changePassword(_current.text, _password.text);
    if (!mounted || !changed) return;
    _current.clear();
    _password.clear();
    _confirm.clear();
    _form.currentState!.reset();
  }

  Future<void> _delete() async {
    FocusScope.of(context).unfocus();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => GlassDialog(
        title: 'Delete account?',
        content: const Text(
          'This permanently deletes your account, your workspaces, recordings, transcripts and summaries. Workspaces owned by other people are kept. This cannot be undone.',
        ),
        actions: [
          GlassAction(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          GlassAction(
            onPressed: () => Navigator.pop(context, true),
            highlight: glassError,
            child: const Text('Delete permanently'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) {
      _current.clear();
      _password.clear();
      _confirm.clear();
      await ref.read(profileNotifierProvider.notifier).deleteAccount();
    }
  }

  Widget _field(
    String label,
    TextEditingController controller,
    int index,
    String? Function(String?) validator,
    bool enabled,
  ) => GlassTextField(
    inputKey: ValueKey(label),
    controller: controller,
    label: label,
    enabled: enabled,
    leadingIcon: Icons.lock_outline_rounded,
    obscureText: !_visible[index],
    textInputAction: index == 2 ? TextInputAction.done : TextInputAction.next,
    validator: validator,
    onFieldSubmitted: index == 2 && enabled ? (_) => _changePassword() : null,
    suffixIcon: IconButton(
      tooltip: _visible[index] ? 'Hide $label' : 'Show $label',
      onPressed: enabled
          ? () => setState(() => _visible[index] = !_visible[index])
          : null,
      icon: Icon(
        _visible[index]
            ? Icons.visibility_off_outlined
            : Icons.visibility_outlined,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(profileNotifierProvider);
    final notifier = ref.read(profileNotifierProvider.notifier);
    final enabled = !state.busy && !state.deletionPending;
    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionTitle('Profile'),
              const SizedBox(height: 8),
              const Text(
                'Your account and security',
                style: TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 24),
              if (state.loading)
                const Center(child: CircularProgressIndicator())
              else if (state.profile case final profile?) ...[
                GlassSurface(
                  radius: 24,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Email',
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                        const SizedBox(height: 8),
                        SelectableText(profile.email),
                        const SizedBox(height: 8),
                        const Text(
                          'Changing your email is temporarily unavailable.',
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                if (!state.deletionPending) ...[
                  Text(
                    'Change password',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Choose a new password. Your current sessions will stay signed in.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 8),
                  Form(
                    key: _form,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _field(
                          'Current password',
                          _current,
                          0,
                          (value) => value == null || value.isEmpty
                              ? 'Enter your current password'
                              : null,
                          enabled,
                        ),
                        _field('New password', _password, 1, (value) {
                          final length = utf8.encode(value ?? '').length;
                          return length < 8
                              ? 'Password is too short'
                              : length > 72
                              ? 'Password is too long. Use fewer characters'
                              : null;
                        }, enabled),
                        _field(
                          'Confirm password',
                          _confirm,
                          2,
                          (value) => value == null || value.isEmpty
                              ? 'Confirm your new password'
                              : value != _password.text
                              ? 'Passwords do not match'
                              : null,
                          enabled,
                        ),
                        const SizedBox(height: 12),
                        GlassAction(
                          onPressed: enabled ? _changePassword : null,
                          highlight: AppColors.accent,
                          child: const Text('Save password'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 32),
                  Text(
                    'Delete account',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Permanently remove your account and all data you own.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 16),
                  GlassAction(
                    onPressed: enabled ? _delete : null,
                    highlight: glassError,
                    child: const Text('Delete account'),
                  ),
                ] else ...[
                  Text(
                    'Account deletion',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Normal account activity is paused. We will check deletion automatically for up to two minutes. Stopping this wait does not cancel server deletion.',
                  ),
                  const SizedBox(height: 16),
                  GlassAction(
                    onPressed: state.busy ? null : notifier.deleteAccount,
                    highlight: glassError,
                    child: Text(
                      state.busy ? 'Deleting…' : 'Check deletion again',
                    ),
                  ),
                ],
              ],
              if (state.busy) ...[
                const SizedBox(height: 20),
                const LinearProgressIndicator(),
              ],
              if (state.error case final error?) ...[
                const SizedBox(height: 20),
                _Notice(error, positive: false),
                if (state.profile == null) ...[
                  const SizedBox(height: 12),
                  GlassAction(
                    onPressed: notifier.load,
                    child: const Text('Retry profile'),
                  ),
                ],
              ],
              if (state.notice case final notice?) ...[
                const SizedBox(height: 20),
                _Notice(notice, positive: true),
              ],
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice(this.message, {required this.positive});
  final String message;
  final bool positive;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: GlassSurface(
      radius: 24,
      highlight: positive ? const Color(0xFF81DCA7) : glassError,
      child: Padding(padding: const EdgeInsets.all(16), child: Text(message)),
    ),
  );
}
