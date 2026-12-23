import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_exception.dart';
import '../../../core/shell/system_notice.dart';
import '../../../core/theme/sobrano.dart';
import '../../../core/theme/sobrano_controls.dart';
import '../../../shared/providers/providers.dart';
import '../../auth/presentation/auth_notifier.dart';
import '../../auth/presentation/profile_notifier.dart';
import '../../results/data/dto/result_dto.dart';
import '../../results/data/dto/results_page_dto.dart';
import '../../results/presentation/recording_card.dart';
import '../../results/presentation/result_detail_screen.dart';
import '../../results/presentation/results_notifier.dart';
import '../data/workspace_api.dart';
import 'membership.dart';
import 'workspace_notifier.dart';

final _heading = SobranoType.recordingHeading.copyWith(fontSize: 19);
final _body = SobranoType.body.copyWith(fontFamily: 'Manrope');
final _caption = SobranoType.caption.copyWith(fontFamily: 'Manrope');

typedef _Person = ({String name, String? email, Uint8List? avatar});

class WorkspaceFocusScreen extends ConsumerStatefulWidget {
  const WorkspaceFocusScreen({
    super.key,
    required this.workspaceId,
    this.joined = false,
  });
  final String workspaceId;
  final bool joined;

  @override
  ConsumerState<WorkspaceFocusScreen> createState() =>
      _WorkspaceFocusScreenState();
}

class _WorkspaceFocusScreenState extends ConsumerState<WorkspaceFocusScreen> {
  final ScrollController _vertical = ScrollController();
  final ScrollController _members = ScrollController();
  bool _renaming = false;
  bool _inviting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final profile = ref.read(profileNotifierProvider);
      if (profile.profile == null && !profile.loading) {
        ref.read(profileNotifierProvider.notifier).load();
      }
      ref.invalidate(membershipsProvider);
    });
  }

  @override
  void dispose() {
    _vertical.dispose();
    _members.dispose();
    super.dispose();
  }

  void _closeSession() {
    final route = ModalRoute.of(context);
    final nav = Navigator.of(context);
    Future.microtask(() {
      if (mounted && nav.mounted && route?.isActive == true) {
        nav.removeRoute(route!);
      }
    });
  }

  Future<void> _rename(String name, WorkspacesNotifier notifier) async {
    if (_renaming) return;
    _renaming = true;
    try {
      await showSobranoDialog<bool>(
        context,
        (_) => _WorkspaceInputDialog(
          title: 'Rename Workspace',
          field: 'Name',
          action: 'Save',
          initial: name,
          submit: (value) async {
            if (!mounted) return 'This workspace is no longer open.';
            final ws = ref
                .read(workspacesNotifierProvider)
                .workspaces
                .where((w) => w.workspaceId == widget.workspaceId)
                .firstOrNull;
            final user = ref.read(profileNotifierProvider).profile;
            if (user == null || user.userId != ws?.ownerUserId) {
              return 'You do not have permission to rename this workspace.';
            }
            if (value == ws?.name) return null;
            final renamed = await notifier.rename(widget.workspaceId, value);
            if (renamed == null) {
              return notifier.errorMessage ?? 'Could not rename the workspace.';
            }
            if (mounted && ref.exists(batchSessionProvider)) {
              final session = ref.read(batchSessionProvider).asData?.value;
              if (session != null &&
                  session.isCurrent &&
                  ref.exists(resultsNotifierProvider(session))) {
                unawaited(
                  ref.read(resultsNotifierProvider(session).notifier).refresh(),
                );
              }
            }
            return null;
          },
        ),
        background: Colors.black,
        barrierDismissible: false,
      );
    } finally {
      _renaming = false;
    }
  }

  Future<void> _invite() async {
    if (_inviting) return;
    _inviting = true;
    try {
      final success = await showSobranoDialog<bool>(
        context,
        (_) => _WorkspaceInputDialog(
          title: 'Invite member',
          field: 'Email',
          action: 'Invite',
          email: true,
          submit: (value) async {
            if (!mounted) return 'This workspace is no longer open.';
            final ws = ref
                .read(workspacesNotifierProvider)
                .workspaces
                .where((w) => w.workspaceId == widget.workspaceId)
                .firstOrNull;
            final user = ref.read(profileNotifierProvider).profile;
            if (user == null || user.userId != ws?.ownerUserId) {
              return 'You do not have permission to invite members.';
            }
            try {
              await ref
                  .read(workspaceApiProvider)
                  .changeMembership(widget.workspaceId, 'invite', email: value);
              if (mounted) ref.invalidate(membershipsProvider);
              return null;
            } on AppException catch (error) {
              return error.message;
            }
          },
        ),
        background: Colors.black,
        barrierDismissible: false,
      );
      if (mounted && success == true) {
        // A 204 intentionally does not disclose whether the target account exists.
        SystemNoticeHost.of(context)?.show(
          'Invitation request accepted. Eligible accounts can find it in Workspaces.',
          positive: true,
        );
      }
    } finally {
      _inviting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authNotifierProvider, (_, __) => _closeSession());
    ref.listen(sessionNotifierProvider, (_, __) => _closeSession());
    final profileState = ref.watch(profileNotifierProvider);
    final profile = profileState.profile;
    final roster = ref.watch(membershipsProvider);
    final all = roster.asData?.value ?? const <Membership>[];
    final joined = all
        .where((m) => m.workspace == widget.workspaceId && m.role == 'accepted')
        .firstOrNull;
    final owned = ref.watch(workspacesNotifierProvider);
    final ws = widget.joined
        ? null
        : owned.workspaces
              .where((w) => w.workspaceId == widget.workspaceId)
              .firstOrNull;
    if (widget.joined
        ? roster.isLoading && joined == null
        : owned.status == WorkspacesStatus.loading && ws == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (widget.joined ? joined == null : ws == null) {
      return Center(
        child: TextButton(
          onPressed: () {
            if (widget.joined) {
              ref.invalidate(membershipsProvider);
            } else {
              ref.read(workspacesNotifierProvider.notifier).load();
            }
          },
          child: const Text('Could not open workspace. Try again'),
        ),
      );
    }
    final canManage =
        !widget.joined && profile != null && profile.userId == ws!.ownerUserId;
    final owner = canManage
        ? (name: profile.label, email: profile.email, avatar: profile.avatar)
        : joined == null
        ? null
        : (name: joined.label, email: joined.email, avatar: joined.avatar);
    final people = <_Person>[
      if (canManage)
        for (final m in all.where(
          (m) => m.workspace == widget.workspaceId && m.role == 'member',
        ))
          (name: m.label, email: m.email, avatar: m.avatar),
      if (widget.joined && profile != null)
        (name: profile.label, email: profile.email, avatar: profile.avatar),
    ];
    return ColoredBox(
      color: Colors.black,
      child: ListView(
        key: const PageStorageKey('workspace-detail-scroll'),
        controller: _vertical,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Material(
            color: InkTone.surface,
            borderRadius: BorderRadius.circular(Rhythm.cardRadius),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          ws?.name ?? joined!.name,
                          style: SobranoType.recordingHeading.copyWith(
                            fontSize: 24,
                          ),
                        ),
                      ),
                      if (canManage)
                        IconButton(
                          tooltip: 'Rename workspace',
                          icon: const Icon(Icons.edit_outlined, size: 19),
                          onPressed: owned.isMutating
                              ? null
                              : () => _rename(
                                  ws.name,
                                  ref.read(workspacesNotifierProvider.notifier),
                                ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text('Owner', style: _caption),
                  const SizedBox(height: 8),
                  if (owner == null)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          profileState.loading
                              ? 'Loading owner profile…'
                              : 'Owner profile unavailable',
                          style: _caption,
                        ),
                        if (!profileState.loading && !widget.joined)
                          TextButton(
                            onPressed: () => ref
                                .read(profileNotifierProvider.notifier)
                                .load(),
                            child: const Text('Refresh profile'),
                          ),
                      ],
                    )
                  else
                    InkWell(
                      onTap: () => _showPerson(context, owner),
                      borderRadius: BorderRadius.circular(12),
                      child: Row(
                        children: [
                          _avatar(owner, 24),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  owner.name,
                                  style: _body.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (owner.email case final email?)
                                  Text(
                                    email,
                                    style: _caption,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text('Members', style: _heading),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (canManage) ...[
                SizedBox(
                  width: 62,
                  child: Column(
                    children: [
                      SizedBox.square(
                        dimension: 54,
                        child: IconButton(
                          key: const Key('workspace-invite'),
                          tooltip: 'Invite member',
                          onPressed: _invite,
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: Colors.black,
                            shape: const CircleBorder(),
                          ),
                          icon: const Icon(Icons.add_rounded, size: 26),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Invite',
                        style: _caption.copyWith(color: Colors.white),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: SingleChildScrollView(
                  key: const PageStorageKey('workspace-members-scroll'),
                  controller: _members,
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final person in people)
                        Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: SizedBox(
                            width: 66,
                            child: InkWell(
                              onTap: () => _showPerson(context, person),
                              borderRadius: BorderRadius.circular(12),
                              child: Column(
                                children: [
                                  _avatar(person, 27),
                                  const SizedBox(height: 6),
                                  Text(
                                    person.name,
                                    style: _caption.copyWith(
                                      color: Colors.white,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (roster.isLoading) const LinearProgressIndicator(),
          if (roster.hasError)
            TextButton(
              onPressed: () => ref.invalidate(membershipsProvider),
              child: const Text('Could not load members. Try again'),
            ),
          if (!roster.isLoading &&
              !roster.hasError &&
              people.isEmpty &&
              (canManage || widget.joined && profile != null))
            Text('No members yet', style: _caption),
          if (widget.joined)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Only your profile is available in this list.',
                style: _caption,
              ),
            ),
          const SizedBox(height: 24),
          _WorkspaceRecordingList(
            workspaceId: widget.workspaceId,
            joined: widget.joined,
          ),
        ],
      ),
    );
  }
}

Widget _avatar(_Person person, double radius) => SobranoAvatar(
  radius: radius,
  label: person.name,
  image: person.avatar == null ? null : MemoryImage(person.avatar!),
);

void _showPerson(BuildContext context, _Person person) {
  showSobranoDialog<void>(
    context,
    (dialog) => _PersonDialog(person: person),
    background: Colors.black,
  );
}

class _PersonDialog extends ConsumerWidget {
  const _PersonDialog({required this.person});
  final _Person person;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    _dismissOnSessionChange(context, ref);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: IconButton(
              tooltip: 'Close profile',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close_rounded),
            ),
          ),
          _avatar(person, 47),
          const SizedBox(height: 16),
          Text(person.name, textAlign: TextAlign.center, style: _heading),
          const SizedBox(height: 6),
          Text(
            person.email ?? 'Email unavailable',
            textAlign: TextAlign.center,
            style: _caption,
          ),
        ],
      ),
    );
  }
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

class _WorkspaceInputDialog extends ConsumerStatefulWidget {
  const _WorkspaceInputDialog({
    required this.title,
    required this.field,
    required this.action,
    required this.submit,
    this.initial = '',
    this.email = false,
  });
  final String title, field, action, initial;
  final bool email;
  final Future<String?> Function(String) submit;
  @override
  ConsumerState<_WorkspaceInputDialog> createState() =>
      _WorkspaceInputDialogState();
}

class _WorkspaceInputDialogState extends ConsumerState<_WorkspaceInputDialog> {
  late final _controller = TextEditingController(text: widget.initial);
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final value = _controller.text.trim();
    if (widget.email
        ? value.length > 254 ||
              !RegExp(r'^[^\s@<>]+@[^\s@<>]+$').hasMatch(value)
        : value.isEmpty) {
      setState(
        () => _error = widget.email
            ? 'Enter a valid email address.'
            : 'Enter a workspace name.',
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.submit(value);
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    if (error == null) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    _dismissOnSessionChange(context, ref);
    return PopScope(
      canPop: !_busy,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(widget.title, style: _heading)),
                if (widget.email)
                  IconButton(
                    tooltip: 'Close invitation',
                    onPressed: _busy ? null : () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (!widget.email) ...[
              Text(widget.field, style: _caption),
              const SizedBox(height: 6),
            ],
            SobranoField(
              hint: widget.field,
              controller: _controller,
              keyboardType: widget.email
                  ? TextInputType.emailAddress
                  : TextInputType.text,
              pill: true,
              enabled: !_busy,
              error: _error,
              onSubmitted: (_) => _submit(),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 16),
            SobranoButton(
              widget.action,
              monochrome: true,
              loading: _busy,
              onPressed: _submit,
            ),
            if (!widget.email) ...[
              const SizedBox(height: 8),
              SobranoButton(
                'Cancel',
                monochrome: true,
                outlined: true,
                onPressed: _busy ? null : () => Navigator.pop(context),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WorkspaceRecordingList extends ConsumerStatefulWidget {
  const _WorkspaceRecordingList({
    required this.workspaceId,
    required this.joined,
  });
  final String workspaceId;
  final bool joined;
  @override
  ConsumerState<_WorkspaceRecordingList> createState() =>
      _WorkspaceRecordingListState();
}

class _WorkspaceRecordingListState
    extends ConsumerState<_WorkspaceRecordingList>
    with WidgetsBindingObserver, AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  DateTimeRange? _dates;
  ResultsPageDto? _data;
  String? _error;
  int _page = 1, _generation = 0;
  bool _loading = true, _refreshing = false;
  Timer? _timer;
  CancelToken? _request;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted && _foreground && ModalRoute.of(context)?.isCurrent == true) {
        _load(background: true);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.resumed &&
        mounted &&
        ModalRoute.of(context)?.isCurrent == true)
      _load(background: true);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _request?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _load({bool background = false}) async {
    if (background && (_loading || _refreshing)) return;
    final generation = ++_generation;
    _request?.cancel();
    final request = _request = CancelToken();
    if (background) {
      _refreshing = true;
    } else {
      setState(() {
        _loading = true;
        _data = null;
        _refreshing = false;
        _error = null;
      });
    }
    final end = _dates?.end;
    try {
      Future<ResultsPageDto> fetch(int page) => ref
          .read(resultsApiProvider)
          .getResultsPage(
            workspace: widget.workspaceId,
            page: page,
            startDate: _dates?.start,
            endDate: end == null
                ? null
                : DateTime(
                    end.year,
                    end.month,
                    end.day + 1,
                  ).subtract(const Duration(microseconds: 1)),
            cancelToken: request,
          );
      var data = await fetch(_page);
      if (!mounted || generation != _generation) return;
      final last = data.pagination.totalPages;
      if (_page > 1 && _page > last) {
        final page = last == 0 ? 1 : last;
        data = await fetch(page);
        if (!mounted || generation != _generation) return;
        _page = page;
      }
      if (!mounted || generation != _generation) return;
      setState(() {
        _data = data;
        _error = null;
        _loading = false;
        _refreshing = false;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = error is AppException
            ? error.message
            : 'Could not load recordings.';
        _loading = false;
        _refreshing = false;
      });
    }
  }

  Future<void> _open(ResultDto item) async {
    if (!mounted) return;
    await Navigator.of(context, rootNavigator: true).push<void>(
      CupertinoPageRoute(
        builder: (context) => Consumer(
          builder: (context, ref, _) {
            _dismissOnSessionChange(context, ref);
            return Scaffold(
              backgroundColor: Colors.black,
              appBar: AppBar(
                backgroundColor: Colors.black,
                leading: BackButton(onPressed: () => Navigator.pop(context)),
              ),
              body: SafeArea(
                child: ResultDetailScreen(
                  audioId: item.audioId,
                  jobId: item.resultId,
                ),
              ),
            );
          },
        ),
      ),
    );
    if (mounted) _load(background: true);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final viewer = ref.watch(profileNotifierProvider).profile?.userId;
    final rows =
        _data?.data
            .where(
              (item) =>
                  item.workspaceId == widget.workspaceId &&
                  item.uploadUserId == viewer,
            )
            .toList() ??
        [];
    final pages = _data?.pagination.totalPages ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Recordings', style: _heading),
        const SizedBox(height: 10),
        DateFilterButton(
          value: _dates,
          firstDate: DateTime(1970),
          lastDate: DateTime.now(),
          pickerWrapper: (_, child) => Consumer(
            builder: (context, ref, _) {
              _dismissOnSessionChange(context, ref);
              return child;
            },
          ),
          onChanged: (dates) {
            _dates = dates;
            _page = 1;
            _load();
          },
        ),
        const SizedBox(height: 12),
        if (widget.joined)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Only recordings accessible to your account are listed.',
              style: _caption,
            ),
          ),
        if (_loading)
          const LinearProgressIndicator()
        else ...[
          if (_error != null)
            TextButton(
              onPressed: () => _load(),
              child: Text('$_error Try again', textAlign: TextAlign.left),
            ),
          if (rows.isEmpty && _error == null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                viewer == null
                    ? 'Account profile unavailable.'
                    : 'No recordings found.',
                style: _caption,
              ),
            ),
          for (final item in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: RecordingCard(
                tapKey: ValueKey('workspace-recording-${item.audioId}'),
                createdAt: item.createdAt,
                status: item.status,
                onTap: () => _open(item),
              ),
            ),
          if (pages > 1)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Previous page',
                  onPressed: _page > 1
                      ? () {
                          _page--;
                          _load();
                        }
                      : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                Text('$_page / $pages', style: _caption),
                IconButton(
                  tooltip: 'Next page',
                  onPressed: _page < pages
                      ? () {
                          _page++;
                          _load();
                        }
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
        ],
      ],
    );
  }
}
