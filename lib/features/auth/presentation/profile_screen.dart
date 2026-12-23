import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/glass_widgets.dart';
import '../../../core/theme/sobrano_controls.dart';
import '../../../core/theme/sobrano.dart';
import '../../../core/shell/tab_transition.dart';
import '../../../shared/providers/providers.dart';
import '../data/dto/account_profile.dart';
import 'particle_logo.dart';
import 'profile_notifier.dart';
import 'auth_notifier.dart';
import '../../record/presentation/record_exit_guard.dart';
import '../../record/presentation/record_notifier.dart';
import 'package:go_router/go_router.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});
  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  Future<void> _editAvatar(AccountProfile profile) async {
    if (profile.avatar == null) {
      await pickAvatar(profile.userId);
      return;
    }
    final replace = await showSobranoDialog<bool>(
      context,
      (dialog) => _ProfileDialog(
        title: 'Edit photo',
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ProfileAction(
              'Change photo',
              onPressed: () => Navigator.pop(dialog, true),
            ),
            const SizedBox(height: Rhythm.s),
            _ProfileAction(
              'Remove photo',
              outlined: true,
              onPressed: () => Navigator.pop(dialog, false),
            ),
          ],
        ),
        actions: [
          _ProfileAction(
            'Cancel',
            outlined: true,
            onPressed: () => Navigator.pop(dialog),
          ),
        ],
      ),
      background: Colors.black,
    );
    if (!mounted ||
        ref.read(profileNotifierProvider).profile?.userId != profile.userId)
      return;
    if (replace == true) {
      await pickAvatar(profile.userId);
    } else if (replace == false) {
      await ref
          .read(profileNotifierProvider.notifier)
          .saveAvatar(profile.userId, null);
    }
  }

  Future<void> pickAvatar(String owner) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png'],
      );
      if (result == null || !mounted) return;
      final file = result.files.single;
      if (file.size > 8 * 1024 * 1024 || file.path == null)
        throw const FormatException();
      final bytes = await File(file.path!).readAsBytes();
      if (bytes.length > 8 * 1024 * 1024) throw const FormatException();
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      try {
        final descriptor = await ui.ImageDescriptor.encoded(buffer);
        try {
          if (descriptor.width * descriptor.height > 24000000)
            throw const FormatException();
          final codec = await descriptor.instantiateCodec(
            targetWidth: descriptor.width >= descriptor.height ? 640 : null,
            targetHeight: descriptor.height > descriptor.width ? 640 : null,
          );
          try {
            final image = (await codec.getNextFrame()).image;
            final recorder = ui.PictureRecorder();
            final canvas = Canvas(recorder);
            final size = Size(image.width.toDouble(), image.height.toDouble());
            final src = Alignment.center.inscribe(
              Size.square(size.shortestSide),
              Offset.zero & size,
            );
            canvas.drawImageRect(
              image,
              src,
              const Rect.fromLTWH(0, 0, 256, 256),
              Paint()..filterQuality = FilterQuality.high,
            );
            final picture = recorder.endRecording();
            final cropped = await picture.toImage(256, 256);
            picture.dispose();
            image.dispose();
            final encoded = await cropped.toByteData(
              format: ui.ImageByteFormat.png,
            );
            cropped.dispose();
            if (encoded == null || !mounted) return;
            final photo = encoded.buffer.asUint8List();
            final save = await showSobranoDialog<bool>(
              context,
              (ctx) => SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 90,
                      backgroundImage: MemoryImage(photo),
                    ),
                    const SizedBox(height: 16),
                    _ProfileAction(
                      'Use photo',
                      onPressed: () => Navigator.pop(ctx, true),
                    ),
                    _ProfileAction(
                      'Cancel',
                      outlined: true,
                      onPressed: () => Navigator.pop(ctx, false),
                    ),
                  ],
                ),
              ),
              background: Colors.black,
            );
            if (save == true && mounted)
              await ref
                  .read(profileNotifierProvider.notifier)
                  .saveAvatar(owner, photo);
          } finally {
            codec.dispose();
          }
        } finally {
          descriptor.dispose();
        }
      } finally {
        buffer.dispose();
      }
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Choose a JPG or PNG up to 8 MB and 24 megapixels.'),
          ),
        );
    }
  }

  Future<void> logout() async {
    final recording = ref.exists(recordNotifierProvider)
        ? ref.read(recordNotifierProvider.notifier)
        : null;
    final revision = recording?.recordingRevision;
    if (Theme.of(context).platform == TargetPlatform.iOS &&
        !await ref.read(recordExitGuardProvider).canLeave(context)) {
      return;
    }
    if (!context.mounted) return;
    if (recording != null &&
        (!recording.mounted || revision != recording.recordingRevision)) {
      return;
    }
    await ref.read(authNotifierProvider.notifier).logout();
    if (context.mounted) context.go('/login');
  }

  Future<void> _openPasswordDialog(String owner) => showSobranoDialog<void>(
    context,
    (_) => _PasswordDialog(owner: owner),
    background: Colors.black,
    barrierDismissible: false,
  );

  Future<void> _editName(AccountProfile profile) => showSobranoDialog<void>(
    context,
    (_) => _NameDialog(profile: profile),
    background: Colors.black,
    barrierDismissible: false,
  );

  Future<void> _delete(String owner) async {
    FocusScope.of(context).unfocus();
    final confirmed = await showSobranoDialog<bool>(
      context,
      (dialog) => _ProfileDialog(
        title: 'Delete account?',
        content: const Text(
          'This permanently deletes your account, your workspaces, recordings, transcripts and summaries. Workspaces owned by other people are kept. This cannot be undone.',
        ),
        actions: [
          _ProfileAction(
            'Cancel',
            outlined: true,
            onPressed: () => Navigator.pop(dialog, false),
          ),
          _ProfileAction(
            'Delete permanently',
            destructive: true,
            onPressed: () => Navigator.pop(dialog, true),
          ),
        ],
      ),
      background: Colors.black,
      barrierDismissible: false,
    );
    if (mounted &&
        confirmed == true &&
        ref.read(profileNotifierProvider).profile?.userId == owner) {
      await ref.read(profileNotifierProvider.notifier).deleteAccount();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(profileNotifierProvider);
    final notifier = ref.read(profileNotifierProvider.notifier);
    final enabled = !state.busy && !state.deletionPending;
    final motion = TabMotionHost.maybeOf(context);
    return ColoredBox(
      color: Colors.black,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = SectionTitle.compact(context, constraints.maxWidth);
          final inset = compact ? 16.0 : 32.0;
          final width = math.min(560.0, constraints.maxWidth);
          final logoSize = math.min(
            width - inset * 2,
            (constraints.maxHeight - 375).clamp(240.0, 360.0),
          );
          return SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: width,
                  maxWidth: width,
                  minHeight: constraints.maxHeight,
                ),
                child: IntrinsicHeight(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(inset, inset, inset, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Semantics(
                                header: true,
                                child: const Text(
                                  'Profile',
                                  style: SobranoType.recordingHeading,
                                ),
                              ),
                            ),
                            if (!state.deletionPending) ...[
                              const SizedBox(width: Rhythm.s),
                              _ProfileAction(
                                'Log out',
                                onPressed: enabled ? logout : null,
                              ),
                            ],
                          ],
                        ),
                        if (state.loading) ...[
                          const Spacer(),
                          const Center(child: CircularProgressIndicator()),
                        ] else if (state.profile case final profile?) ...[
                          const SizedBox(height: Rhythm.s),
                          Center(
                            child: _ProfilePortrait(
                              profile: profile,
                              size: logoSize,
                              motion: motion,
                              onEdit: enabled
                                  ? () => _editAvatar(profile)
                                  : null,
                            ),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  profile.label,
                                  key: const ValueKey('profile-name'),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontFamily: 'Manrope',
                                    fontSize: 26,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Edit name',
                                onPressed: enabled
                                    ? () => _editName(profile)
                                    : null,
                                icon: const Icon(
                                  Icons.edit_outlined,
                                  size: 20,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: Rhythm.m),
                          _EmailPanel(profile.email),
                          if (profile.hasPassword &&
                              !state.deletionPending) ...[
                            const SizedBox(height: Rhythm.m),
                            _ProfileAction(
                              'Change password',
                              large: true,
                              onPressed: enabled
                                  ? () => _openPasswordDialog(profile.userId)
                                  : null,
                            ),
                          ],
                          if (state.deletionPending) ...[
                            const SizedBox(height: Rhythm.xl),
                            Text(
                              'Account deletion',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: Rhythm.s),
                            const Text(
                              'Normal account activity is paused. We will check deletion automatically for up to two minutes. Stopping this wait does not cancel server deletion.',
                            ),
                          ],
                        ],
                        if (state.busy) ...[
                          const SizedBox(height: Rhythm.l),
                          const LinearProgressIndicator(),
                        ],
                        if (state.error case final error?) ...[
                          const SizedBox(height: Rhythm.l),
                          _Notice(error, positive: false),
                          if (state.profile == null) ...[
                            const SizedBox(height: Rhythm.m),
                            _ProfileAction(
                              'Retry profile',
                              onPressed: notifier.load,
                            ),
                          ],
                        ],
                        if (state.notice case final notice?) ...[
                          const SizedBox(height: Rhythm.l),
                          _Notice(notice, positive: true),
                        ],
                        const Spacer(),
                        if (state.profile case final profile?) ...[
                          const SizedBox(height: Rhythm.xl),
                          Align(
                            alignment: Alignment.centerRight,
                            child: _ProfileAction(
                              state.deletionPending
                                  ? (state.busy
                                        ? 'Deleting…'
                                        : 'Check deletion again')
                                  : 'Delete account',
                              destructive: true,
                              onPressed: state.deletionPending
                                  ? (state.busy ? null : notifier.deleteAccount)
                                  : (enabled
                                        ? () => _delete(profile.userId)
                                        : null),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ProfilePortrait extends StatelessWidget {
  const _ProfilePortrait({
    required this.profile,
    required this.size,
    required this.motion,
    required this.onEdit,
  });
  final AccountProfile profile;
  final double size;
  final TabMotionController? motion;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final radius = size * ProfileLogoCenter.avatarRadius;
    final editSize = size * ProfileLogoCenter.editRadius * 2;
    final editOffset = size * ProfileLogoCenter.editOffset;
    Widget logo() => ParticleLogo(
      size: size,
      withProfileCenter: true,
      active: motion == null || motion!.committedIndex == 3,
    );
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ExcludeSemantics(
            child: IgnorePointer(
              child: motion == null
                  ? logo()
                  : ListenableBuilder(
                      listenable: motion!,
                      builder: (_, __) => logo(),
                    ),
            ),
          ),
          CircleAvatar(
            key: const ValueKey('profile-avatar'),
            radius: radius,
            foregroundImage: profile.avatar == null
                ? null
                : MemoryImage(profile.avatar!),
            backgroundColor: AppColors.surfaceElevated,
            child: Icon(
              Icons.person_rounded,
              color: AppColors.accent,
              size: radius * 1.2,
            ),
          ),
          Positioned(
            left: size / 2 + editOffset - 24,
            top: size / 2 + editOffset - 24,
            child: SizedBox.square(
              dimension: 48,
              child: IconButton(
                key: const ValueKey('profile-edit-avatar'),
                tooltip: 'Edit photo',
                padding: EdgeInsets.zero,
                onPressed: onEdit,
                icon: Container(
                  width: editSize,
                  height: editSize,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .82),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.edit_rounded,
                    size: editSize * .55,
                    color: Colors.black,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmailPanel extends StatelessWidget {
  const _EmailPanel(this.email);
  final String email;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 17, vertical: Rhythm.m),
    decoration: BoxDecoration(
      border: Border.all(color: Colors.white),
      borderRadius: BorderRadius.circular(Rhythm.sheetRadius),
    ),
    child: Row(
      children: [
        const Icon(Icons.mail_outline_rounded, color: Colors.white, size: 24),
        const SizedBox(width: Rhythm.m),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Email',
                style: SobranoType.label.copyWith(
                  fontFamily: 'Manrope',
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: Rhythm.xs),
              SelectableText(
                email,
                style: SobranoType.caption.copyWith(fontFamily: 'Manrope'),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _ProfileAction extends StatelessWidget {
  const _ProfileAction(
    this.label, {
    required this.onPressed,
    this.large = false,
    this.outlined = false,
    this.destructive = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool large, outlined, destructive;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      minimumSize: Size(Rhythm.tap, large ? Rhythm.action : Rhythm.tap),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      backgroundColor: outlined
          ? Colors.black
          : destructive
          ? const Color(0xfff3b4b4)
          : Colors.white,
      foregroundColor: outlined ? Colors.white : Colors.black,
      disabledBackgroundColor: InkTone.elevated,
      disabledForegroundColor: InkTone.disabled,
      side: outlined ? const BorderSide(color: Colors.white) : null,
      shape: const StadiumBorder(),
      textStyle: SobranoType.label.copyWith(
        fontFamily: 'Manrope',
        fontSize: large ? 17 : 14,
      ),
    ),
    child: Text(label, textAlign: TextAlign.center),
  );
}

class _Notice extends StatelessWidget {
  const _Notice(this.message, {required this.positive});
  final String message;
  final bool positive;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      message,
      style: TextStyle(color: positive ? InkTone.mint : InkTone.error),
    ),
  );
}

void _dismissOnSessionChange(BuildContext context, WidgetRef ref) {
  void dismiss() {
    final route = ModalRoute.of(context);
    final nav = Navigator.of(context);
    Future.microtask(() {
      if (context.mounted && nav.mounted && route?.isActive == true)
        nav.removeRoute(route!);
    });
  }

  ref.listen(authNotifierProvider, (_, __) => dismiss());
  ref.listen(sessionNotifierProvider, (_, __) => dismiss());
}

class _ProfileDialog extends ConsumerWidget {
  const _ProfileDialog({
    required this.title,
    required this.content,
    this.actions = const [],
  });
  final String title;
  final Widget content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    _dismissOnSessionChange(context, ref);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: SobranoType.recordingHeading.copyWith(fontSize: 19),
            ),
          ),
          const SizedBox(height: Rhythm.l),
          content,
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 20),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: Rhythm.s,
              runSpacing: Rhythm.s,
              children: actions,
            ),
          ],
        ],
      ),
    );
  }
}

InputDecoration _fieldDecoration(String label, {Widget? suffixIcon}) {
  OutlineInputBorder edge(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(Rhythm.cardRadius),
    borderSide: BorderSide(color: color),
  );
  return InputDecoration(
    labelText: label,
    labelStyle: const TextStyle(fontFamily: 'Manrope', color: Colors.white),
    floatingLabelStyle: const TextStyle(
      fontFamily: 'Manrope',
      color: Colors.white,
    ),
    filled: true,
    fillColor: Colors.black,
    contentPadding: const EdgeInsets.symmetric(horizontal: 17, vertical: 16),
    enabledBorder: edge(Colors.white),
    focusedBorder: edge(Colors.white),
    disabledBorder: edge(InkTone.disabled),
    errorBorder: edge(InkTone.error),
    focusedErrorBorder: edge(InkTone.error),
    errorMaxLines: 3,
    suffixIcon: suffixIcon,
  );
}

class _NameDialog extends ConsumerStatefulWidget {
  const _NameDialog({required this.profile});
  final AccountProfile profile;
  @override
  ConsumerState<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends ConsumerState<_NameDialog> {
  late final _name = TextEditingController(text: widget.profile.label);
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final state = ref.read(profileNotifierProvider);
    if (state.busy ||
        state.deletionPending ||
        state.profile?.userId != widget.profile.userId)
      return;
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Enter a name.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _error = null);
    await ref.read(profileNotifierProvider.notifier).saveName(_name.text);
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    final next = ref.read(profileNotifierProvider);
    if (next.profile?.userId == widget.profile.userId &&
        next.notice == 'Name updated') {
      Navigator.of(context).pop();
    } else {
      setState(
        () => _error = next.error ?? 'Could not save your name. Try again.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(profileNotifierProvider);
    final enabled =
        !state.busy &&
        !state.deletionPending &&
        state.profile?.userId == widget.profile.userId;
    return PopScope(
      canPop: !state.busy,
      child: _ProfileDialog(
        title: 'Edit name',
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Name',
              style: SobranoType.caption.copyWith(fontFamily: 'Manrope'),
            ),
            const SizedBox(height: 6),
            SobranoField(
              key: const ValueKey('profile-name-input'),
              hint: 'Name',
              controller: _name,
              enabled: enabled,
              pill: true,
              maxLength: 64,
              error: _error,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              onSubmitted: enabled ? (_) => _save() : null,
            ),
            const SizedBox(height: Rhythm.l),
            SobranoButton(
              'Save',
              monochrome: true,
              loading: state.busy,
              onPressed: enabled ? _save : null,
            ),
            const SizedBox(height: Rhythm.s),
            SobranoButton(
              'Cancel',
              monochrome: true,
              outlined: true,
              onPressed: state.busy ? null : () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
  }
}

class _PasswordDialog extends ConsumerStatefulWidget {
  const _PasswordDialog({required this.owner});
  final String owner;
  @override
  ConsumerState<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends ConsumerState<_PasswordDialog> {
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
    final state = ref.read(profileNotifierProvider);
    if (state.busy ||
        state.deletionPending ||
        state.profile?.userId != widget.owner ||
        state.profile?.hasPassword != true ||
        !_form.currentState!.validate())
      return;
    FocusScope.of(context).unfocus();
    final changed = await ref
        .read(profileNotifierProvider.notifier)
        .changePassword(_current.text, _password.text);
    if (!mounted || !changed) return;
    _current.clear();
    _password.clear();
    _confirm.clear();
    Navigator.of(context).pop();
  }

  Widget _field(
    String label,
    TextEditingController controller,
    int index,
    String? Function(String?) validator,
    bool enabled,
  ) => TextFormField(
    key: ValueKey(label),
    controller: controller,
    style: const TextStyle(fontFamily: 'Manrope', color: Colors.white),
    enabled: enabled,
    obscureText: !_visible[index],
    textInputAction: index == 2 ? TextInputAction.done : TextInputAction.next,
    validator: validator,
    onFieldSubmitted: index == 2 && enabled ? (_) => _changePassword() : null,
    decoration: _fieldDecoration(
      label,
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
    ),
  );

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(profileNotifierProvider);
    final enabled =
        !state.busy &&
        !state.deletionPending &&
        state.profile?.userId == widget.owner &&
        state.profile?.hasPassword == true;
    return PopScope(
      canPop: !state.busy,
      child: _ProfileDialog(
        title: 'Change password',
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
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
                  const SizedBox(height: Rhythm.m),
                  _field('New password', _password, 1, (value) {
                    final length = utf8.encode(value ?? '').length;
                    return length < 8
                        ? 'Password is too short'
                        : length > 72
                        ? 'Password is too long. Use fewer characters'
                        : null;
                  }, enabled),
                  const SizedBox(height: Rhythm.m),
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
                  _ProfileAction(
                    'Save password',
                    large: true,
                    onPressed: enabled ? _changePassword : null,
                  ),
                ],
              ),
            ),

            if (state.error case final error?) _Notice(error, positive: false),
            if (state.busy) const LinearProgressIndicator(),
            const SizedBox(height: Rhythm.s),
            _ProfileAction(
              'Cancel',
              outlined: true,
              onPressed: state.busy ? null : () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
  }
}
