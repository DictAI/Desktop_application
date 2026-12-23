import 'workspace_focus_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/shell/system_notice.dart';
import '../../../shared/providers/providers.dart';
import '../../auth/presentation/auth_notifier.dart';
import '../data/dto/participant_dto.dart';
import 'workspace_notifier.dart';
import 'workspaces_screen.dart';
import '../../record/presentation/record_notifier.dart';

/// React-аналог: WorkspaceDetailPage.tsx
/// Детальная страница воркспейса: информация + список участников +
/// форма добавления участника.
class WorkspaceDetailScreen extends ConsumerWidget {
  final String workspaceId;

  final bool modal;
  const WorkspaceDetailScreen({
    super.key,
    required this.workspaceId,
    this.modal = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (modal) return WorkspaceFocusScreen(workspaceId: workspaceId);
    final state = ref.watch(workspaceDetailProvider(workspaceId));
    final notifier = ref.read(workspaceDetailProvider(workspaceId).notifier);
    final notices = SystemNoticeHost.of(context);
    ref.listen(
      workspaceDetailProvider(workspaceId).select(
        (state) =>
            state.status == DetailStatus.error ? state.errorMessage : null,
      ),
      (_, error) {
        if (error != null) notices?.show(error);
      },
    );

    return Padding(
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 700 ? 16 : 32),
      child: switch (state.status) {
        DetailStatus.loading => const Center(
          child: CircularProgressIndicator(color: AppColors.accent),
        ),
        DetailStatus.error => _ErrorView(
          message: notices == null
              ? state.errorMessage ?? 'Unknown error'
              : 'Could not open the workspace.',
          onRetry: notifier.load,
        ),
        DetailStatus.loaded => _DetailContent(state: state, notifier: notifier),
      },
    );
  }
}

// Основной контент

class _DetailContent extends ConsumerWidget {
  final WorkspaceDetailState state;
  final WorkspaceDetailNotifier notifier;
  const _DetailContent({required this.state, required this.notifier});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ws = state.workspace!;
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.accentSubtle,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.folder_rounded,
                      color: AppColors.accent,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      ws.name,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ElevatedButton.icon(
                    onPressed: state.isUpdatingWorkspace
                        ? null
                        : () {
                            final recording = ref.exists(recordNotifierProvider)
                                ? ref.read(recordNotifierProvider.notifier)
                                : null;
                            if (recording?.hasActiveOperation == true) {
                              const message =
                                  'Finish the current recording or upload first. Your selected workspace has not changed.';
                              final notices = SystemNoticeHost.of(context);
                              if (notices != null) {
                                notices.show(message);
                              } else {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text(message)),
                                );
                              }
                              return;
                            }
                            context.go(
                              Uri(
                                path: '/record',
                                queryParameters: {
                                  'workspaceId': ws.workspaceId,
                                },
                              ).toString(),
                              extra: ws,
                            );
                          },
                    icon: const Icon(Icons.mic_rounded),
                    label: const Text('New recording'),
                  ),
                  TextButton.icon(
                    onPressed: state.isUpdatingWorkspace
                        ? null
                        : () => showWorkspaceNameDialog(
                            context,
                            title: 'Rename Workspace',
                            actionLabel: 'Save',
                            successMessage: 'Workspace name saved.',
                            initialName: ws.name,
                            onSubmit: notifier.updateWorkspace,
                            errorMessage: () => notifier.errorMessage,
                          ),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Rename'),
                  ),
                  IconButton(
                    onPressed: state.isUpdatingWorkspace ? null : notifier.load,
                    icon: const Icon(
                      Icons.refresh_rounded,
                      color: AppColors.textSecondary,
                    ),
                    tooltip: 'Refresh',
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _MetaRow(
                label: 'Created',
                value: ws.createdAt.toLocal().toString().split('.').first,
              ),
              const SizedBox(height: 24),
              if (SystemNoticeHost.of(context) == null &&
                  state.errorMessage != null)
                _ErrorBanner(
                  message: state.errorMessage!,
                  onDismiss: notifier.clearError,
                ),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Participants (${state.participants.length})',
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  TextButton.icon(
                    onPressed:
                        state.isContactBusy || state.needsContactReconciliation
                        ? null
                        : () =>
                              _showContactDialog(context, notifier.workspaceId),
                    icon: const Icon(
                      Icons.person_add_rounded,
                      size: 16,
                      color: AppColors.accent,
                    ),
                    label: const Text(
                      'Add',
                      style: TextStyle(
                        color: AppColors.accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'Workspace contacts are not accounts or invitations. '
                'Changing a contact does not rename speakers in the transcript.',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 8),
              const Text(
                'For workspace recordings, results are emailed to the owner and workspace contacts. '
                'For recordings without a workspace, only the owner receives email. Delivery depends on server settings. '
                'Changing a contact does not resend an existing email.',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
              ),
              if (state.needsContactReconciliation) ...[
                const SizedBox(height: 8),
                Text(
                  notifier.pendingContactDescription ??
                      'Most recent contact change',
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: state.isContactBusy
                          ? null
                          : notifier.reconcileContactMutation,
                      child: const Text('Check status'),
                    ),
                    if (state.canRetryContactMutation)
                      TextButton(
                        onPressed: state.isContactBusy
                            ? null
                            : notifier.retryContactMutation,
                        child: const Text('Retry the same change'),
                      ),
                  ],
                ),
              ],
              if (state.isContactBusy) const LinearProgressIndicator(),
              const SizedBox(height: 16),
            ],
          ),
        ),
        if (state.participants.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: _EmptyParticipants(),
          )
        else
          SliverList.builder(
            itemCount: state.participants.length,
            itemBuilder: (_, index) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _ParticipantCard(
                contact: state.participants[index],
                workspaceId: notifier.workspaceId,
                disabled:
                    state.isContactBusy || state.needsContactReconciliation,
              ),
            ),
          ),
      ],
    );
  }
}

class _MetaRow extends StatelessWidget {
  final String label;
  final String value;

  const _MetaRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        children: [
          Text(
            '$label: ',
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
            ),
          ),
          Text(
            value,
            style: const TextStyle(color: AppColors.textPrimary, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

void _showContactDialog(
  BuildContext context,
  String workspaceId, {
  ParticipantDto? contact,
  bool remove = false,
}) {
  showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ContactDialog(
      workspaceId: workspaceId,
      contact: contact,
      remove: remove,
    ),
  );
}

class _ContactDialog extends ConsumerStatefulWidget {
  const _ContactDialog({
    required this.workspaceId,
    this.contact,
    this.remove = false,
  });
  final String workspaceId;
  final ParticipantDto? contact;
  final bool remove;
  @override
  ConsumerState<_ContactDialog> createState() => _ContactDialogState();
}

class _ContactDialogState extends ConsumerState<_ContactDialog> {
  late final _name = TextEditingController(text: widget.contact?.name ?? '');
  late final _email = TextEditingController(text: widget.contact?.email ?? '');
  final _form = GlobalKey<FormState>();
  bool _working = false;
  String? _error;
  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit({bool check = false, bool retry = false}) async {
    if (_working ||
        (!check && !retry && !(_form.currentState?.validate() ?? false))) {
      return;
    }
    final notifier = ref.read(
      workspaceDetailProvider(widget.workspaceId).notifier,
    );
    setState(() {
      _working = true;
      _error = null;
    });
    final bool ok;
    if (check) {
      ok = await notifier.reconcileContactMutation();
    } else if (retry) {
      ok = await notifier.retryContactMutation();
    } else if (widget.remove) {
      ok = await notifier.deleteParticipant(widget.contact!.participantId);
    } else if (widget.contact != null) {
      ok = await notifier.updateParticipant(
        participantId: widget.contact!.participantId,
        name: _name.text,
        email: _email.text,
      );
    } else {
      ok = await notifier.addParticipant(name: _name.text, email: _email.text);
    }
    if (!mounted) return;
    final notices = SystemNoticeHost.of(context);
    if (ok) {
      notices?.show('Contact changes saved.', positive: true);
      Navigator.of(context).pop(true);
      return;
    }
    final error = notifier.errorMessage;
    if (error != null) notices?.show(error);
    setState(() {
      _working = false;
      _error = notices == null ? error : null;
    });
  }

  void _dismissSession() {
    _name.clear();
    _email.clear();
    final route = ModalRoute.of(context);
    final navigator = Navigator.of(context);
    Future.microtask(() {
      if (mounted && navigator.mounted && route?.isActive == true) {
        navigator.removeRoute(route!, false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authNotifierProvider, (_, __) => _dismissSession());
    ref.listen(sessionNotifierProvider, (_, __) => _dismissSession());
    final state = ref.watch(workspaceDetailProvider(widget.workspaceId));
    final busy = _working || state.isContactBusy;
    final contactAvailable =
        widget.contact == null ||
        state.participants.any(
          (contact) => contact.participantId == widget.contact!.participantId,
        );
    final editable =
        !busy && contactAvailable && !state.needsContactReconciliation;
    final action = widget.remove
        ? 'Remove'
        : widget.contact == null
        ? 'Add'
        : 'Save';
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        backgroundColor: AppColors.surface,
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        title: Text(
          widget.remove
              ? 'Remove ${widget.contact!.name}?'
              : widget.contact == null
              ? 'Add Participant'
              : 'Edit contact',
        ),
        content: SizedBox(
          width: 400,
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.remove)
                  const Text(
                    'This removes the workspace contact. It does not rename speakers or change an existing transcript.',
                  )
                else ...[
                  TextFormField(
                    controller: _name,
                    enabled: editable,
                    autofocus: true,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(hintText: 'Full name'),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Name required'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _email,
                    enabled: editable,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.done,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      hintText: 'Email address',
                    ),
                    onFieldSubmitted: (_) {
                      if (editable) _submit();
                    },
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Email required'
                        : !RegExp(
                            r'^[^\s@<>]+@[^\s@<>]+$',
                          ).hasMatch(value.trim())
                        ? 'Invalid email'
                        : null,
                  ),
                ],
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(
                      _error!,
                      style: const TextStyle(color: AppColors.error),
                    ),
                  ),
                if (busy)
                  const Padding(
                    padding: EdgeInsets.only(top: 16),
                    child: LinearProgressIndicator(),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          if (state.needsContactReconciliation) ...[
            TextButton(
              onPressed: busy ? null : () => _submit(check: true),
              child: const Text('Check status'),
            ),
            if (state.canRetryContactMutation)
              ElevatedButton(
                onPressed: busy ? null : () => _submit(retry: true),
                child: const Text('Retry the same change'),
              ),
          ] else if (contactAvailable)
            ElevatedButton(
              onPressed: busy ? null : _submit,
              child: Text(action),
            ),
        ],
      ),
    );
  }
}

class _ParticipantCard extends StatelessWidget {
  const _ParticipantCard({
    required this.contact,
    required this.workspaceId,
    required this.disabled,
  });
  final ParticipantDto contact;
  final String workspaceId;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Edit contact',
          onPressed: disabled
              ? null
              : () =>
                    _showContactDialog(context, workspaceId, contact: contact),
          icon: const Icon(Icons.edit_outlined),
        ),
        IconButton(
          tooltip: 'Remove contact',
          onPressed: disabled
              ? null
              : () => _showContactDialog(
                  context,
                  workspaceId,
                  contact: contact,
                  remove: true,
                ),
          icon: const Icon(Icons.person_remove_rounded, color: AppColors.error),
        ),
      ],
    );
    return Card(
      key: ValueKey(contact.participantId),
      color: AppColors.surface,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 600 ||
              MediaQuery.textScalerOf(context).scale(16) > 24) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    contact.name,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(contact.email),
                  const SizedBox(height: 8),
                  Align(alignment: Alignment.centerRight, child: actions),
                ],
              ),
            );
          }
          return ListTile(
            title: Text(contact.name),
            subtitle: Text(contact.email),
            leading: const Icon(
              Icons.person_outline_rounded,
              color: AppColors.accent,
            ),
            trailing: actions,
          );
        },
      ),
    );
  }
}

class _EmptyParticipants extends StatelessWidget {
  const _EmptyParticipants();
  @override
  Widget build(BuildContext context) => const Center(
    child: Text(
      'No participants yet',
      style: TextStyle(color: AppColors.textSecondary),
    ),
  );
}

class _ErrorBanner extends StatelessWidget {
  final String message;
  final VoidCallback onDismiss;

  const _ErrorBanner({required this.message, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.errorSubtle,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: AppColors.error,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: AppColors.error, fontSize: 13),
            ),
          ),
          IconButton(
            tooltip: 'Dismiss error',
            onPressed: onDismiss,
            icon: const Icon(
              Icons.close_rounded,
              color: AppColors.error,
              size: 16,
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorView({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: AppColors.error,
              size: 48,
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: AppColors.textPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
