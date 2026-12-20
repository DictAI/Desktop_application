import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/glass_widgets.dart';
import '../../../core/shell/system_notice.dart';
import '../../../shared/providers/providers.dart';
import '../../auth/presentation/auth_notifier.dart';
import '../data/dto/workspace_dto.dart';
import 'workspace_notifier.dart';

/// Workspace operations use the existing W01–W05 contracts.
class WorkspacesScreen extends ConsumerWidget {
  const WorkspacesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(workspacesNotifierProvider);
    final notifier = ref.read(workspacesNotifierProvider.notifier);
    final notices = SystemNoticeHost.of(context);
    ref.listen(
      workspacesNotifierProvider.select(
        (state) =>
            state.status == WorkspacesStatus.error ? state.errorMessage : null,
      ),
      (_, error) {
        if (error != null) notices?.show(error);
      },
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = SectionTitle.compact(context, constraints.maxWidth);
        final padding = compact ? 16.0 : 32.0;
        final actions = Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            IconButton(
              onPressed: state.isMutating ? null : notifier.load,
              tooltip: 'Refresh workspaces',
              icon: const Icon(Icons.refresh_rounded),
            ),
            GlassAction.icon(
              onPressed: state.isMutating
                  ? null
                  : () => showWorkspaceNameDialog(
                      context,
                      title: 'New Workspace',
                      actionLabel: 'Create',
                      successMessage: 'Workspace created.',
                      onSubmit: (name) async =>
                          await notifier.create(name) != null,
                      errorMessage: () => notifier.errorMessage,
                    ),
              icon: Icons.add_rounded,
              label: 'New Workspace',
            ),
          ],
        );
        const title = SectionTitle('Workspaces');
        return CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(padding, padding, padding, 16),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (compact) ...[
                      title,
                      const SizedBox(height: 12),
                      actions,
                    ] else
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Expanded(child: title),
                          actions,
                        ],
                      ),
                    const SizedBox(height: 8),
                    const Text(
                      'Manage your meeting workspaces',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                    if (notices == null && state.errorMessage != null) ...[
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              state.errorMessage!,
                              style: const TextStyle(color: AppColors.error),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Dismiss error',
                            onPressed: notifier.clearError,
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                    ],
                    if (state.deletingWorkspaceId != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        state.isMutating
                            ? 'Deleting… Waiting for server cleanup.'
                            : 'Deletion is not confirmed. Check deletion again to continue.',
                      ),
                      if (!state.isMutating)
                        GlassAction(
                          onPressed: () async {
                            final ok = await notifier.delete(
                              state.deletingWorkspaceId!,
                            );
                            if (context.mounted &&
                                !ok &&
                                notifier.errorMessage != null) {
                              notices?.show(notifier.errorMessage!);
                            }
                          },
                          child: const Text('Check deletion again'),
                        ),
                      if (!state.isMutating) ...[
                        GlassAction(
                          onPressed: notifier.closeDeletionCheck,
                          child: const Text('Close deletion check'),
                        ),
                        const Text(
                          'Closing this check does not cancel server deletion.',
                        ),
                      ],
                    ],
                    if (state.isMutating) const LinearProgressIndicator(),
                  ],
                ),
              ),
            ),
            if (state.status == WorkspacesStatus.loading)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: CircularProgressIndicator()),
              )
            else if (state.workspaces.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(padding),
                    child: state.status == WorkspacesStatus.error
                        ? ElevatedButton.icon(
                            onPressed: notifier.load,
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Retry'),
                          )
                        : const Text('No workspaces yet'),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(padding, 0, padding, padding),
                sliver: compact
                    ? SliverList.builder(
                        itemCount: state.workspaces.length,
                        itemBuilder: (context, index) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _WorkspaceCard(
                            key: ValueKey(state.workspaces[index].workspaceId),
                            workspace: state.workspaces[index],
                            notifier: notifier,
                            disabled:
                                state.isMutating ||
                                state.deletingWorkspaceId != null,
                          ),
                        ),
                      )
                    : SliverGrid.builder(
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 320,
                              mainAxisExtent: 190,
                              crossAxisSpacing: 16,
                              mainAxisSpacing: 16,
                            ),
                        itemCount: state.workspaces.length,
                        itemBuilder: (context, index) => _WorkspaceCard(
                          key: ValueKey(state.workspaces[index].workspaceId),
                          workspace: state.workspaces[index],
                          notifier: notifier,
                          disabled:
                              state.isMutating ||
                              state.deletingWorkspaceId != null,
                        ),
                      ),
              ),
          ],
        );
      },
    );
  }
}

class _WorkspaceCard extends StatelessWidget {
  const _WorkspaceCard({
    required super.key,
    required this.workspace,
    required this.notifier,
    required this.disabled,
  });
  final WorkspaceDto workspace;
  final WorkspacesNotifier notifier;
  final bool disabled;

  @override
  Widget build(BuildContext context) => CatalogCard(
    icon: Icons.folder_rounded,
    title: workspace.name,
    metadata: 'ID: ${workspace.workspaceId}',
    metadataMaxLines: 1,
    onOpen: () => _openWorkspace(context),
    trailing: _buildMenu(context),
  );

  void _openWorkspace(BuildContext context) {
    if (!context.mounted) return;
    context.go('/workspaces/${Uri.encodeComponent(workspace.workspaceId)}');
  }

  Widget _buildMenu(BuildContext context) => GlassOverflowMenu(
    label: 'Workspace actions',
    enabled: !disabled,
    actions: [
      (
        label: 'Open',
        icon: Icons.folder_open_rounded,
        destructive: false,
        onPressed: () => _openWorkspace(context),
      ),
      (
        label: 'Rename',
        icon: Icons.edit_outlined,
        destructive: false,
        onPressed: () {
          if (!context.mounted) return;
          showWorkspaceNameDialog(
            context,
            title: 'Rename Workspace',
            actionLabel: 'Save',
            initialName: workspace.name,
            onSubmit: (name) async =>
                await notifier.rename(workspace.workspaceId, name) != null,
            errorMessage: () => notifier.errorMessage,
          );
        },
      ),
      (
        label: 'Delete',
        icon: Icons.delete_outline_rounded,
        destructive: true,
        onPressed: () {
          if (!context.mounted) return;
          showWorkspaceDeleteDialog(
            context,
            workspace,
            onDelete: () => notifier.delete(workspace.workspaceId),
            errorMessage: () => notifier.errorMessage,
          );
        },
      ),
    ],
  );
}

Future<bool?> showWorkspaceNameDialog(
  BuildContext context, {
  required String title,
  required String actionLabel,
  String initialName = '',
  String? successMessage,
  required Future<bool> Function(String) onSubmit,
  required String? Function() errorMessage,
}) => showDialog<bool>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _WorkspaceActionDialog(
    title: title,
    actionLabel: actionLabel,
    initialName: initialName,
    successMessage: successMessage,
    onSubmit: onSubmit,
    errorMessage: errorMessage,
  ),
);

Future<bool?> showWorkspaceDeleteDialog(
  BuildContext context,
  WorkspaceDto workspace, {
  required Future<bool> Function() onDelete,
  required String? Function() errorMessage,
}) => showDialog<bool>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _WorkspaceActionDialog(
    title: 'Delete ${workspace.name}?',
    actionLabel: 'Delete',
    explanation:
        'This permanently removes the workspace and its recordings, transcripts and summaries. Other workspaces are kept.',
    onSubmit: (_) => onDelete(),
    errorMessage: errorMessage,
  ),
);

class _WorkspaceActionDialog extends ConsumerStatefulWidget {
  const _WorkspaceActionDialog({
    required this.title,
    required this.actionLabel,
    required this.onSubmit,
    required this.errorMessage,
    this.initialName,
    this.explanation,
    this.successMessage,
  });
  final String title, actionLabel;
  final String? initialName, explanation, successMessage;
  final Future<bool> Function(String) onSubmit;
  final String? Function() errorMessage;
  @override
  ConsumerState<_WorkspaceActionDialog> createState() =>
      _WorkspaceActionDialogState();
}

class _WorkspaceActionDialogState
    extends ConsumerState<_WorkspaceActionDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.initialName,
  );
  final _form = GlobalKey<FormState>();
  bool _busy = false;
  bool _submitted = false;
  String? _error;
  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _submitted = true;
      _error = null;
    });
    final ok = await widget.onSubmit(_name.text.trim());
    if (!mounted) return;
    final notices = SystemNoticeHost.of(context);
    if (ok) {
      if (widget.successMessage case final message?) {
        notices?.show(message, positive: true);
      }
      Navigator.of(context).pop(true);
      return;
    }
    final error =
        widget.errorMessage() ?? 'Could not complete the action. Try again.';
    notices?.show(error);
    setState(() {
      _busy = false;
      _error = notices == null ? error : null;
    });
  }

  void _dismissSession() {
    _name.clear();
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
    return PopScope(
      canPop: !_busy,
      child: GlassDialog(
        title: widget.title,
        content: SizedBox(
          width: 400,
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.initialName != null)
                  GlassTextField(
                    inputKey: const Key('workspace-name-input'),
                    controller: _name,
                    leadingIcon: Icons.folder_outlined,
                    label: 'Workspace name',
                    textInputAction: TextInputAction.done,
                    enabled: !_busy,
                    onFieldSubmitted: (_) => _submit(),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Enter a workspace name.'
                        : null,
                  ),
                if (widget.explanation != null) Text(widget.explanation!),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(
                      _error!,
                      style: const TextStyle(color: AppColors.error),
                    ),
                  ),
                if (_busy)
                  const Padding(
                    padding: EdgeInsets.only(top: 16),
                    child: LinearProgressIndicator(),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          GlassAction(
            onPressed: _busy ? null : () => Navigator.of(context).pop(false),
            child: Text(
              widget.initialName == null && _submitted ? 'Close' : 'Cancel',
            ),
          ),
          GlassAction(
            highlight: widget.initialName == null
                ? glassError
                : AppColors.accent,
            onPressed: _busy ? null : _submit,
            child: Text(
              widget.initialName == null && _submitted
                  ? _busy
                        ? 'Deleting…'
                        : 'Check deletion again'
                  : widget.actionLabel,
            ),
          ),
        ],
      ),
    );
  }
}
