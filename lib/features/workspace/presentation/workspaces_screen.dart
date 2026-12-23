import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/sobrano.dart';
import '../../../core/theme/swipe_action_card.dart';
import '../../../core/theme/sobrano_controls.dart';
import 'workspace_detail_screen.dart';
import 'workspace_focus_screen.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/glass_widgets.dart';
import '../../../core/shell/system_notice.dart';
import '../../../shared/providers/providers.dart';
import '../../auth/data/dto/account_profile.dart';
import '../../auth/presentation/auth_notifier.dart';
import '../../auth/presentation/profile_notifier.dart';
import '../data/dto/workspace_dto.dart';
import '../data/workspace_api.dart';
import 'membership.dart';
import 'incoming_invitations.dart';
import '../../../core/error/app_exception.dart';
import 'workspace_notifier.dart';

/// Workspace operations use the existing W01–W05 contracts.
class WorkspacesScreen extends ConsumerStatefulWidget {
  const WorkspacesScreen({super.key});

  @override
  ConsumerState<WorkspacesScreen> createState() => _WorkspacesScreenState();
}

class _WorkspacesScreenState extends ConsumerState<WorkspacesScreen> {
  final _openCard = ValueNotifier<String?>(null);
  final _scroll = ScrollController();
  final _membershipActions = ValueNotifier<Set<String>>(<String>{});
  String _query = '';
  GoRouter? _router;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final router = GoRouter.maybeOf(context);
    if (router != _router) {
      _router?.routerDelegate.removeListener(_routeChanged);
      _router = router;
      router?.routerDelegate.addListener(_routeChanged);
    }
  }

  void _routeChanged() {
    if (_router?.routerDelegate.currentConfiguration.uri.path !=
        '/workspaces') {
      _closeCard();
    }
  }

  void _closeCard() => _openCard.value = null;

  @override
  void dispose() {
    _router?.routerDelegate.removeListener(_routeChanged);
    _scroll.dispose();
    _openCard.dispose();
    _membershipActions.dispose();
    super.dispose();
  }

  Future<void> _changeMembership(Membership item, String action) async {
    if (!mounted) {
      throw const ValidationException('This session is no longer active.');
    }
    // Shared across modal instances, including closing/reopening during a POST.
    if (_membershipActions.value.contains(item.id)) {
      throw const ValidationException(
        'This invitation is already being updated.',
      );
    }
    _membershipActions.value = {..._membershipActions.value, item.id};
    try {
      await ref
          .read(workspaceApiProvider)
          .changeMembership(item.workspace, action, invitation: item.id);
      if (mounted) ref.invalidate(membershipsProvider);
    } finally {
      if (mounted) {
        _membershipActions.value = {..._membershipActions.value}
          ..remove(item.id);
      }
    }
  }

  void _openInvitations() {
    _closeCard();
    FocusManager.instance.primaryFocus?.unfocus();
    showSobranoDialog<void>(
      context,
      (_) => IncomingInvitationsDialog(
        onAction: _changeMembership,
        activeActions: _membershipActions,
      ),
    );
  }

  Future<void> _openJoined(Membership item) async {
    _closeCard();
    await showSobranoDialog<void>(
      context,
      (dialog) => Column(
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: IconButton(
              tooltip: 'Close',
              onPressed: () => Navigator.pop(dialog),
              icon: const Icon(Icons.close),
            ),
          ),
          Expanded(
            child: WorkspaceFocusScreen(
              workspaceId: item.workspace,
              joined: true,
            ),
          ),
        ],
      ),
      background: Colors.black,
    );
  }

  Future<void> _leaveWorkspace(Membership item) async {
    _closeCard();
    final confirmed = await showSobranoDialog<bool>(
      context,
      (dialog) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              item.name,
              style: SobranoType.recordingHeading.copyWith(fontSize: 22),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 8),
            Text(
              'Owner · ${item.label}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 16),
            const Text('Leave this workspace?'),
            Wrap(
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(dialog, false),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(dialog, true),
                  child: const Text('Leave workspace'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _changeMembership(item, 'leave');
    } on AppException catch (error) {
      if (mounted) SystemNoticeHost.of(context)?.show(error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(workspacesNotifierProvider);
    final notifier = ref.read(workspacesNotifierProvider.notifier);
    final profileState = ref.watch(profileNotifierProvider);
    final profile = profileState.profile;
    final memberships = ref.watch(membershipsProvider);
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
    final disabled = state.isMutating || state.deletingWorkspaceId != null;
    final ownedIds = state.workspaces.map((w) => w.workspaceId).toSet();
    final entries = [
      for (final w in state.workspaces) _WorkspaceEntry(owned: w),
      for (final m in memberships.asData?.value ?? const <Membership>[])
        if (m.role == 'accepted' && !ownedIds.contains(m.workspace))
          _WorkspaceEntry(joined: m),
    ];
    final visible = entries
        .where(
          (w) => w.name.toLowerCase().contains(_query.trim().toLowerCase()),
        )
        .toList();
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = SectionTitle.compact(context, constraints.maxWidth);
        final padding = compact ? 16.0 : 32.0;
        final rowHeight = SobranoField.pillHeight(context);
        final tight = constraints.maxHeight < 440;
        final listReserve = constraints.maxHeight < 230 ? 48.0 : 132.0;
        final verticalPadding = tight ? 4.0 : padding;
        final gap = tight ? 4.0 : 12.0;
        final titleMaxHeight = math.max(
          0.0,
          constraints.maxHeight -
              rowHeight -
              verticalPadding -
              (tight ? 4 : 16) -
              gap -
              listReserve,
        );
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: _closeCard,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  padding,
                  verticalPadding,
                  padding,
                  tight ? 4 : 16,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: titleMaxHeight),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: SizedBox(
                          width: math.max(
                            0,
                            constraints.maxWidth - 2 * padding,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Semantics(
                                header: true,
                                child: const Text(
                                  'Workspaces',
                                  style: SobranoType.recordingHeading,
                                ),
                              ),
                              SizedBox(height: gap),
                              const _WorkspaceSectionTitle('Invitations'),
                              const SizedBox(height: 8),
                              _InvitationsLink(onTap: _openInvitations),
                              SizedBox(height: tight ? 8 : 18),
                              const _WorkspaceSectionTitle('Your workspaces'),
                            ],
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: gap),
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: rowHeight,
                            child: SobranoField(
                              hint: 'Search',
                              icon: Icons.search,
                              pill: true,
                              onTap: _closeCard,
                              onChanged: (value) {
                                _closeCard();
                                setState(() => _query = value);
                                if (_scroll.hasClients) _scroll.jumpTo(0);
                              },
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox.square(
                          dimension: rowHeight,
                          child: IconButton(
                            tooltip: 'Create workspace',
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: Colors.black,
                              disabledBackgroundColor: InkTone.elevated,
                              shape: const CircleBorder(),
                              splashFactory: NoSplash.splashFactory,
                              overlayColor: Colors.transparent,
                            ),
                            onPressed: disabled
                                ? null
                                : () {
                                    _closeCard();
                                    FocusManager.instance.primaryFocus
                                        ?.unfocus();
                                    showWorkspaceNameDialog(
                                      context,
                                      title: 'New Workspace',
                                      actionLabel: 'Create',
                                      successMessage: 'Workspace created.',
                                      onSubmit: (name) async =>
                                          await notifier.create(name) != null,
                                      errorMessage: () => notifier.errorMessage,
                                    );
                                  },
                            icon: const Icon(Icons.add_rounded, size: 27),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: NotificationListener<ScrollStartNotification>(
                  onNotification: (notification) {
                    if (notification.dragDetails != null) _closeCard();
                    return false;
                  },
                  child: RefreshIndicator(
                    onRefresh: () async {
                      _closeCard();
                      ref.invalidate(membershipsProvider);
                      await Future.wait([
                        notifier.load(),
                        if (profile == null)
                          ref.read(profileNotifierProvider.notifier).load(),
                      ]);
                    },
                    child: ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (bounds) => LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: const [
                          Colors.transparent,
                          Colors.white,
                          Colors.white,
                        ],
                        stops: [
                          0,
                          (8 / math.max(8, bounds.height)).clamp(0, 1),
                          1,
                        ],
                      ).createShader(bounds),
                      child: CustomScrollView(
                        key: const PageStorageKey('workspaces-list'),
                        controller: _scroll,
                        physics: const AlwaysScrollableScrollPhysics(),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        slivers: [
                          const SliverToBoxAdapter(child: SizedBox(height: 8)),
                          SliverPadding(
                            padding: EdgeInsets.symmetric(horizontal: padding),
                            sliver: SliverToBoxAdapter(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (notices == null &&
                                      state.errorMessage != null)
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            state.errorMessage!,
                                            style: const TextStyle(
                                              color: AppColors.error,
                                            ),
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'Dismiss error',
                                          onPressed: notifier.clearError,
                                          icon: const Icon(Icons.close_rounded),
                                        ),
                                      ],
                                    ),
                                  if (state.deletingWorkspaceId != null) ...[
                                    const SizedBox(height: 16),
                                    Text(
                                      state.isMutating
                                          ? 'Deleting… Waiting for server cleanup.'
                                          : 'Deletion is not confirmed. Check deletion again to continue.',
                                    ),
                                    if (!state.isMutating) ...[
                                      GlassAction(
                                        onPressed: () async {
                                          final ok = await notifier.delete(
                                            state.deletingWorkspaceId!,
                                          );
                                          if (context.mounted &&
                                              !ok &&
                                              notifier.errorMessage != null) {
                                            notices?.show(
                                              notifier.errorMessage!,
                                            );
                                          }
                                        },
                                        child: const Text(
                                          'Check deletion again',
                                        ),
                                      ),
                                      GlassAction(
                                        onPressed: notifier.closeDeletionCheck,
                                        child: const Text(
                                          'Close deletion check',
                                        ),
                                      ),
                                      const Text(
                                        'Closing this check does not cancel server deletion.',
                                      ),
                                    ],
                                  ],
                                  if (state.isMutating ||
                                      (state.status ==
                                              WorkspacesStatus.loading &&
                                          state.workspaces.isNotEmpty))
                                    const LinearProgressIndicator(),
                                ],
                              ),
                            ),
                          ),
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(
                              padding,
                              0,
                              padding,
                              0,
                            ),
                            sliver: _WorkspaceRows(
                              workspaces: visible,
                              allIds: entries.map((w) => w.workspaceId).toSet(),
                              buildCard: (entry) => entry.joined != null
                                  ? _JoinedWorkspaceCard(
                                      key: ValueKey(entry.workspaceId),
                                      membership: entry.joined!,
                                      profile: profile,
                                      onOpen: () => _openJoined(entry.joined!),
                                      onLeave: () =>
                                          _leaveWorkspace(entry.joined!),
                                    )
                                  : _WorkspaceCard(
                                      key: ValueKey(entry.workspaceId),
                                      workspace: entry.owned!,
                                      notifier: notifier,
                                      disabled: disabled,
                                      profile: profile,
                                      memberships: memberships,
                                      openCard: _openCard,
                                    ),
                            ),
                          ),
                          if (visible.isEmpty)
                            SliverFillRemaining(
                              hasScrollBody: false,
                              child: Center(
                                child: Padding(
                                  padding: EdgeInsets.all(padding),
                                  child:
                                      state.status == WorkspacesStatus.loading
                                      ? const CircularProgressIndicator()
                                      : state.status ==
                                                WorkspacesStatus.error &&
                                            state.workspaces.isEmpty
                                      ? ElevatedButton.icon(
                                          onPressed: notifier.load,
                                          icon: const Icon(
                                            Icons.refresh_rounded,
                                          ),
                                          label: const Text('Retry'),
                                        )
                                      : Text(
                                          entries.isEmpty
                                              ? 'No workspaces yet'
                                              : 'No matches',
                                        ),
                                ),
                              ),
                            ),
                          SliverToBoxAdapter(
                            child: SizedBox(height: padding + 16),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _WorkspaceSectionTitle extends StatelessWidget {
  const _WorkspaceSectionTitle(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      title,
      style: SobranoType.recordingHeading.copyWith(fontSize: 19),
    ),
  );
}

class _InvitationsLink extends StatelessWidget {
  const _InvitationsLink({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(20),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'See who invited you to join their workspace',
                style: SobranoType.recordingHeading.copyWith(
                  color: Colors.black,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 12),
            const CircleAvatar(
              radius: 21,
              backgroundColor: Colors.black,
              child: Icon(Icons.arrow_forward_rounded, color: Colors.white),
            ),
          ],
        ),
      ),
    ),
  );
}

class _WorkspaceEntry {
  const _WorkspaceEntry({this.owned, this.joined});
  final WorkspaceDto? owned;
  final Membership? joined;
  String get workspaceId => owned?.workspaceId ?? joined!.workspace;
  String get name => owned?.name ?? joined!.name;
}

class _JoinedWorkspaceCard extends StatelessWidget {
  const _JoinedWorkspaceCard({
    super.key,
    required this.membership,
    required this.profile,
    required this.onOpen,
    required this.onLeave,
  });
  final Membership membership;
  final AccountProfile? profile;
  final VoidCallback onOpen, onLeave;

  @override
  Widget build(BuildContext context) {
    final count = membership.memberCount;
    final people = [
      (label: membership.label, image: membership.avatar),
      if (profile != null) (label: profile!.label, image: profile!.avatar),
    ];
    return Semantics(
      onLongPress: onLeave,
      hint: "Hold to leave workspace",
      child: GestureDetector(
        onLongPress: onLeave,
        child: SobranoCard(
          leading: const SizedBox.shrink(),
          workspaceLayout: true,
          title: membership.name,
          metadata: count == null
              ? 'Members unavailable'
              : count == 1
              ? '1 member'
              : '$count members',
          trailing: ContactFaces(
            [
              for (final p in people)
                p.label.isEmpty ? '?' : p.label.characters.first.toUpperCase(),
            ],
            active: true,
            overlap: true,
            images: [
              for (final p in people)
                p.image == null ? null : MemoryImage(p.image!),
            ],
          ),
          onOpen: onOpen,
        ),
      ),
    );
  }
}

/// Keeps the row animation separate from the server-backed list. A row is
/// removed only after the notifier has confirmed deletion (or a search hides it).
class _WorkspaceRows extends StatefulWidget {
  const _WorkspaceRows({
    required this.workspaces,
    required this.allIds,
    required this.buildCard,
  });
  final List<_WorkspaceEntry> workspaces;
  final Set<String> allIds;
  final Widget Function(_WorkspaceEntry) buildCard;

  @override
  State<_WorkspaceRows> createState() => _WorkspaceRowsState();
}

class _WorkspaceRowsState extends State<_WorkspaceRows> {
  final _list = GlobalKey<SliverAnimatedListState>();
  late final _items = widget.workspaces.toList();

  @override
  void didUpdateWidget(covariant _WorkspaceRows oldWidget) {
    super.didUpdateWidget(oldWidget);
    final wanted = widget.workspaces.map((w) => w.workspaceId).toSet();
    final duration = Pulse.time(context, Pulse.select);
    for (var index = _items.length - 1; index >= 0; index--) {
      if (wanted.contains(_items[index].workspaceId)) continue;
      final removed = _items.removeAt(index);
      final deleted = !widget.allIds.contains(removed.workspaceId);
      _list.currentState!.removeItem(
        index,
        (context, animation) => _transition(
          animation,
          IgnorePointer(child: oldWidget.buildCard(removed)),
        ),
        duration: deleted ? duration : Duration.zero,
      );
    }
    for (var index = 0; index < widget.workspaces.length; index++) {
      final workspace = widget.workspaces[index];
      final existing = _items.indexWhere(
        (w) => w.workspaceId == workspace.workspaceId,
      );
      if (existing == index) {
        _items[index] = workspace;
      } else {
        if (existing >= 0) {
          final moved = _items.removeAt(existing);
          _list.currentState!.removeItem(
            existing,
            (_, __) => const SizedBox.shrink(),
            duration: Duration.zero,
          );
          assert(moved.workspaceId == workspace.workspaceId);
        }
        _items.insert(index, workspace);
        _list.currentState!.insertItem(index, duration: Duration.zero);
      }
    }
  }

  Widget _transition(Animation<double> animation, Widget child) =>
      SizeTransition(
        sizeFactor: animation.drive(CurveTween(curve: Curves.easeInOutCubic)),
        child: FadeTransition(
          opacity: animation,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: child,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => SliverAnimatedList(
    key: _list,
    initialItemCount: _items.length,
    itemBuilder: (context, index, animation) => KeyedSubtree(
      key: ValueKey(_items[index].workspaceId),
      child: _transition(animation, widget.buildCard(_items[index])),
    ),
  );
}

class _WorkspaceCard extends StatefulWidget {
  const _WorkspaceCard({
    required super.key,
    required this.workspace,
    required this.notifier,
    required this.disabled,
    required this.profile,
    required this.memberships,
    required this.openCard,
  });
  final WorkspaceDto workspace;
  final WorkspacesNotifier notifier;
  final bool disabled;
  final AccountProfile? profile;
  final AsyncValue<List<Membership>> memberships;
  final ValueNotifier<String?> openCard;

  @override
  State<_WorkspaceCard> createState() => _WorkspaceCardState();
}

class _WorkspaceCardState extends State<_WorkspaceCard> {
  String get _id => widget.workspace.workspaceId;
  bool get _canManage =>
      !widget.disabled &&
      widget.profile?.userId == widget.workspace.ownerUserId;

  Future<void> _delete() async {
    await showWorkspaceDeleteDialog(
      context,
      widget.workspace,
      onDelete: () => widget.notifier.delete(_id),
      errorMessage: () => widget.notifier.errorMessage,
    );
  }

  Future<void> _edit() async {
    await showWorkspaceNameDialog(
      context,
      title: 'Rename Workspace',
      actionLabel: 'Save',
      initialName: widget.workspace.name,
      onSubmit: (name) async =>
          name == widget.workspace.name.trim() ||
          await widget.notifier.rename(_id, name) != null,
      errorMessage: () => widget.notifier.errorMessage,
    );
  }

  Future<void> _openWorkspace() async {
    if (widget.disabled) return;
    await showSobranoDialog<void>(
      context,
      (dialog) => Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.pop(dialog),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          Expanded(child: WorkspaceDetailScreen(workspaceId: _id, modal: true)),
        ],
      ),
      background: Colors.black,
    );
    if (mounted) await widget.notifier.load();
  }

  @override
  Widget build(BuildContext context) {
    final owner = widget.profile?.userId == widget.workspace.ownerUserId
        ? widget.profile
        : null;
    final members =
        (widget.memberships.asData?.value ?? const <Membership>[])
            .where((m) => m.workspace == _id && m.role == 'member')
            .toList()
          ..sort((a, b) => a.id.compareTo(b.id));
    final people = [
      if (owner != null) (label: owner.label, image: owner.avatar),
      for (final m in members) (label: m.label, image: m.avatar),
    ].take(4).toList();
    final count =
        members.length + 1; // The owner exists independently of invitations.
    final label = owner == null || widget.memberships.asData == null
        ? 'Members unavailable'
        : count == 1
        ? '1 member'
        : '$count members';
    return SwipeActionCard(
      id: _id,
      openCard: widget.openCard,
      enabled: _canManage,
      onEdit: _edit,
      onDelete: _delete,
      editTooltip: 'Rename workspace',
      deleteTooltip: 'Delete workspace',
      onOpen: widget.disabled ? null : _openWorkspace,
      builder: (open) => SobranoCard(
        leading: const SizedBox.shrink(),
        workspaceLayout: true,
        title: widget.workspace.name,
        metadata: label,
        trailing: people.isEmpty
            ? null
            : ContactFaces(
                [
                  for (final p in people)
                    p.label.isEmpty
                        ? '?'
                        : p.label.characters.first.toUpperCase(),
                ],
                active: true,
                overlap: true,
                images: [
                  for (final p in people)
                    p.image == null ? null : MemoryImage(p.image!),
                ],
              ),
        onOpen: open,
      ),
    );
  }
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
