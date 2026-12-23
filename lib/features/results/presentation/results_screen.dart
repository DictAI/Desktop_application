import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/sobrano_controls.dart';
import '../../../core/theme/sobrano.dart';
import '../../../core/theme/sobrano_graphics.dart';
import '../../workspace/presentation/workspace_notifier.dart';
import '../../workspace/presentation/workspace_picker.dart';
import '../../../core/theme/swipe_action_card.dart';
import 'recording_card.dart';

import '../../../core/error/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/glass_widgets.dart';
import '../../../core/shell/system_notice.dart';
import '../../../shared/providers/providers.dart';
import '../../record/data/dto/pending_upload.dart';
import '../data/dto/result_dto.dart';
import 'processing_notifier.dart';
import 'results_notifier.dart';

typedef OpenResult = void Function(String audioId, String jobId);

class ResultsScreen extends ConsumerWidget {
  const ResultsScreen({super.key, this.onOpen});

  /// The result detail route supplies this when it is registered.
  final OpenResult? onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(batchSessionProvider);
    final value = session.asData?.value;
    if (value != null && value.isCurrent) {
      return _Library(key: ValueKey(value), session: value, onOpen: onOpen);
    }
    return LayoutBuilder(
      builder: (context, constraints) => Padding(
        padding: EdgeInsets.all(
          SectionTitle.compact(context, constraints.maxWidth) ? 16 : 32,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _ResultsHeading(),
            Expanded(
              child: session.hasError
                  ? _Message(
                      text: SystemNoticeHost.of(context) == null
                          ? _safeMessage(
                              session.error,
                              'Could not open results.',
                            )
                          : 'Could not open results.',
                      onRetry: () => ref.invalidate(batchSessionProvider),
                    )
                  : const Center(child: SobranoMark(loading: true)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Library extends ConsumerStatefulWidget {
  const _Library({super.key, required this.session, this.onOpen});

  final BatchSession session;
  final OpenResult? onOpen;

  @override
  ConsumerState<_Library> createState() => _LibraryState();
}

class _LibraryState extends ConsumerState<_Library>
    with WidgetsBindingObserver {
  bool _wasAway = false;
  final _openCard = ValueNotifier<String?>(null);
  final _scroll = ScrollController();
  GoRouter? _router;

  void _closeCard() => _openCard.value = null;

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
    if (_router?.routerDelegate.currentConfiguration.uri.path != '/results') {
      _closeCard();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.session.isCurrent) {
        ref
            .read(resultsNotifierProvider(widget.session).notifier)
            .openLibrary();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _router?.routerDelegate.removeListener(_routeChanged);
    _scroll.dispose();
    _openCard.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _wasAway = true;
      return;
    }
    if (!_wasAway) return;
    _wasAway = false;
    if (mounted && widget.session.isCurrent) {
      final provider = resultsNotifierProvider(widget.session);
      if (!ref.read(provider).page.isLoading) {
        ref.read(provider.notifier).refresh();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final onOpen = widget.onOpen;
    final provider = resultsNotifierProvider(session);
    final state = ref.watch(provider);
    final notifier = ref.read(provider.notifier);
    final notices = SystemNoticeHost.of(context);
    ref.listen(provider, (previous, next) {
      if (next.actionMessage case final message?
          when message != previous?.actionMessage ||
              next.actionFailed != previous?.actionFailed) {
        notices?.show(message, positive: !next.actionFailed);
      } else if (next.page.hasError &&
          !identical(previous?.page.error, next.page.error)) {
        notices?.show(_safeMessage(next.page.error, 'Could not load results.'));
      } else if ((next.uploads.asData?.value.damagedEntries ?? 0) >
          (previous?.uploads.asData?.value.damagedEntries ?? 0)) {
        notices?.show(
          'Some saved uploads are damaged and cannot be recovered.',
        );
      } else if (next.uploads.hasError &&
          !identical(previous?.uploads.error, next.uploads.error)) {
        notices?.show(
          _safeMessage(next.uploads.error, 'Could not read saved uploads.'),
        );
      }
    });

    final jobs = ref.watch(
      processingNotifierProvider(session.processingSession),
    );
    final page = state.page.asData?.value;
    final dates = state.dates;
    final rows = page?.data ?? const <ResultDto>[];
    final uploads = state.uploads.asData?.value;
    final listedAudio = rows.map((row) => row.audioId).toSet();
    final local =
        uploads?.entries.where((entry) {
          if (state.workspace.isNotEmpty) {
            final target = entry.options.anonymous
                ? 'personal'
                : entry.options.workspaceId;
            if (state.workspace != target || entry.accepted != null)
              return false;
          }
          if (dates != null) {
            final day = DateUtils.dateOnly(entry.createdAt.toLocal());
            if (day.isBefore(DateUtils.dateOnly(dates.start)) ||
                day.isAfter(DateUtils.dateOnly(dates.end)))
              return false;
          }
          final receipt = entry.accepted;
          if (receipt == null) return true;
          final key = (audioId: receipt.audioId, jobId: receipt.jobId);
          // Recovery receipts supplement the first unfiltered page. They are not
          // counted as server rows or proof that other pages lack the result.
          return state.pageNumber == 1 &&
              state.dates == null &&
              !listedAudio.contains(receipt.audioId) &&
              !session.jobs.isDeleted(key);
        }).toList() ??
        const <PendingUpload>[];

    final workspaceName = state.workspace.isEmpty
        ? ''
        : state.workspace == 'personal'
        ? 'Personal workspace'
        : ref
                  .watch(workspacesNotifierProvider)
                  .workspaces
                  .where((w) => w.workspaceId == state.workspace)
                  .firstOrNull
                  ?.name ??
              'Selected workspace';

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = SectionTitle.compact(context, constraints.maxWidth);
        final showActionIcons =
            constraints.maxWidth >= 370 &&
            MediaQuery.textScalerOf(context).scale(14) <= 18;
        final padding = compact ? 16.0 : 32.0;
        final tight = constraints.maxHeight < 440;
        final gap = tight ? 4.0 : 12.0;
        final rowHeight = math.max(
          Rhythm.tap,
          MediaQuery.textScalerOf(context).scale(14) * 1.5 + 16,
        );
        return ColoredBox(
          color: Colors.black,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: _closeCard,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: math.max(
                      0,
                      constraints.maxHeight - (tight ? 48 : 100),
                    ),
                  ),
                  child: FittedBox(
                    alignment: Alignment.topLeft,
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: constraints.maxWidth,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          padding,
                          tight ? 4 : padding,
                          padding,
                          tight ? 4 : 16,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight: math.max(
                                  0,
                                  constraints.maxHeight - rowHeight - 80,
                                ),
                              ),
                              child: const FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: _ResultsHeading(),
                              ),
                            ),
                            SizedBox(height: gap),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 460),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: SizedBox(
                                      height: rowHeight,
                                      child: DateFilterButton(
                                        value: dates == null
                                            ? null
                                            : DateTimeRange(
                                                start: dates.start,
                                                end: dates.end,
                                              ),
                                        firstDate: DateTime(1970),
                                        lastDate: DateTime.now(),
                                        label: 'Date range',
                                        showIcon: showActionIcons,
                                        showClear: false,
                                        onChanged: (_) {},
                                        onPressed: () {
                                          _closeCard();
                                          _chooseDates(
                                            context,
                                            notifier,
                                            dates,
                                          );
                                        },
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: SizedBox(
                                      height: rowHeight,
                                      child: TextButton(
                                        style: TextButton.styleFrom(
                                          backgroundColor: Colors.white,
                                          foregroundColor: Colors.black,
                                          shape: const StadiumBorder(),
                                          elevation: 0,
                                          textStyle: SobranoType.smallLabel
                                              .copyWith(fontFamily: 'Manrope'),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 8,
                                          ),
                                        ),
                                        onPressed: () {
                                          _closeCard();
                                          _chooseWorkspace(
                                            notifier,
                                            state.workspace,
                                          );
                                        },
                                        child: const Text(
                                          'Filter',
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (state.workspace.isNotEmpty || dates != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        [
                                          if (state.workspace.isNotEmpty)
                                            workspaceName,
                                          if (dates != null)
                                            '${_date(dates.start)} — ${_date(dates.end)}',
                                        ].join(' · '),
                                        style: SobranoType.caption,
                                        overflow: TextOverflow.ellipsis,
                                        maxLines: 2,
                                      ),
                                    ),
                                    if (dates != null)
                                      TextButton(
                                        onPressed: () {
                                          _closeCard();
                                          notifier.setDates(null);
                                        },
                                        child: const Text('Clear dates'),
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: NotificationListener<ScrollStartNotification>(
                    onNotification: (notification) {
                      if (notification.dragDetails != null) _closeCard();
                      return false;
                    },
                    child: RefreshIndicator(
                      onRefresh: () {
                        _closeCard();
                        return notifier.refresh();
                      },
                      child: ListView(
                        key: const PageStorageKey('results-list'),
                        controller: _scroll,
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.fromLTRB(padding, 0, padding, 20),
                        children: [
                          if (state.actionMessage case final message?
                              when notices == null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Text(
                                      message,
                                      style: TextStyle(
                                        color: state.actionFailed
                                            ? AppColors.error
                                            : null,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Dismiss message',
                                    onPressed: notifier.clearAction,
                                    icon: const Icon(Icons.close),
                                  ),
                                ],
                              ),
                            ),
                          const SizedBox(height: 12),
                          if (state.uploads.hasError)
                            _Message(
                              text: notices == null
                                  ? _safeMessage(
                                      state.uploads.error,
                                      'Could not read saved uploads.',
                                    )
                                  : 'Could not read saved uploads.',
                              onRetry: notifier.refresh,
                            ),
                          if (notices == null &&
                              (uploads?.damagedEntries ?? 0) > 0)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 8),
                              child: Text(
                                'Some saved uploads are damaged and cannot be recovered.',
                              ),
                            ),
                          if (local.isNotEmpty) ...[
                            const Text('Uploads saved on this device'),
                            const SizedBox(height: 8),
                            for (final entry in local)
                              _UploadCard(
                                entry: entry,
                                sending: state.sending.contains(entry.localId),
                                blockedReason:
                                    state.blockedReplays[entry.localId],
                                replay: () => notifier.replay(entry.localId),
                                progress: entry.accepted == null
                                    ? null
                                    : jobs[(
                                        audioId: entry.accepted!.audioId,
                                        jobId: entry.accepted!.jobId,
                                      )],
                                onOpen: onOpen,
                              ),
                            const SizedBox(height: 16),
                          ],
                          if (state.page.isLoading)
                            const Padding(
                              padding: EdgeInsets.all(24),
                              child: Center(child: SobranoMark(loading: true)),
                            )
                          else if (state.page.hasError)
                            _Message(
                              text: notices == null
                                  ? _safeMessage(
                                      state.page.error,
                                      'Could not load results.',
                                    )
                                  : 'Could not load results.',
                              onRetry: notifier.refresh,
                            )
                          else ...[
                            _AnimatedResults(
                              key: ValueKey((
                                state.workspace,
                                state.dates,
                                state.pageNumber,
                              )),
                              rows: rows,
                              buildRow: (row) => _ResultCard(
                                key: ValueKey((row.audioId, row.resultId)),
                                result: row,
                                progress:
                                    jobs[(
                                      audioId: row.audioId,
                                      jobId: row.resultId,
                                    )],
                                deleting: state.deleting.contains(row.audioId),
                                onRename: (title) =>
                                    notifier.rename(row.audioId, title),
                                onDelete: () => notifier.delete(row.audioId),
                                onOpen: onOpen,
                                openCard: _openCard,
                              ),
                            ),
                            if (rows.isEmpty)
                              Padding(
                                padding: const EdgeInsets.all(18),
                                child: Text(
                                  dates == null
                                      ? 'No results yet.'
                                      : 'No results for this date range.',
                                ),
                              ),
                          ],
                          if (page != null && page.pagination.totalPages > 1)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Row(
                                children: [
                                  IconButton(
                                    tooltip: 'Previous page',
                                    onPressed:
                                        state.pageNumber > 1 &&
                                            !state.page.isLoading
                                        ? () => notifier.goToPage(
                                            state.pageNumber - 1,
                                          )
                                        : null,
                                    icon: const Icon(Icons.chevron_left),
                                  ),
                                  Expanded(
                                    child: Text(
                                      'Page ${state.pageNumber} of ${page.pagination.totalPages}',
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Next page',
                                    onPressed:
                                        state.pageNumber <
                                                page.pagination.totalPages &&
                                            !state.page.isLoading
                                        ? () => notifier.goToPage(
                                            state.pageNumber + 1,
                                          )
                                        : null,
                                    icon: const Icon(Icons.chevron_right),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _chooseWorkspace(
    ResultsNotifier notifier,
    String current,
  ) async {
    final selection = await showWorkspacePicker(
      context,
      ref,
      selectedId: current,
      filter: true,
    );
    if (mounted && widget.session.isCurrent && selection != null) {
      await notifier.setWorkspace(selection.id);
    }
  }

  Future<void> _chooseDates(
    BuildContext context,
    ResultsNotifier notifier,
    ResultsDateFilter? dates,
  ) async {
    final selected = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1970),
      lastDate: DateTime.now(),
      builder: (context, child) {
        final theme = Theme.of(context);
        const glassTint = Color(0xFFA6F2E3);
        return Theme(
          data: theme.copyWith(
            colorScheme: theme.colorScheme.copyWith(primary: glassTint),
            datePickerTheme: theme.datePickerTheme.copyWith(
              backgroundColor: const Color(0xFF19191B),
              rangePickerBackgroundColor: const Color(0xFF060607),
              rangePickerHeaderBackgroundColor: const Color(0xFF29292C),
              rangePickerHeaderForegroundColor: AppColors.textPrimary,
              rangePickerSurfaceTintColor: Colors.transparent,
              rangeSelectionBackgroundColor: glassTint.withValues(alpha: 0.20),
              rangeSelectionOverlayColor: WidgetStateProperty.resolveWith(
                (states) =>
                    states.contains(WidgetState.pressed) ||
                        states.contains(WidgetState.focused) ||
                        states.contains(WidgetState.hovered)
                    ? glassTint.withValues(alpha: 0.19)
                    : null,
              ),
              dayShape: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? const _GlassCalendarDay()
                    : const StadiumBorder(),
              ),
              dayBackgroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? Colors.transparent
                    : null,
              ),
              dayForegroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? AppColors.textPrimary
                    : null,
              ),
              todayForegroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? AppColors.textPrimary
                    : null,
              ),
              todayBackgroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? Colors.transparent
                    : null,
              ),
            ),
          ),
          child: child!,
        );
      },
      initialDateRange: dates == null
          ? null
          : DateTimeRange(start: dates.start, end: dates.end),
    );
    if (selected != null && context.mounted) {
      await notifier.setDates((start: selected.start, end: selected.end));
    }
  }
}

// The native picker paints the translucent band and clips its joins. The
// endpoint shape adds the same beveled light used by the glass controls.
class _GlassCalendarDay extends StadiumBorder {
  const _GlassCalendarDay();

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final path = getOuterPath(rect.deflate(0.8), textDirection: textDirection);
    const fill = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFF21514B), Color(0xFF21514B)],
    );
    const rim = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      stops: [0, 0.50, 1],
      colors: [Color(0xFFA6F2E3), Color(0x5080DCCA), Color(0xE0A6F2E3)],
    );
    canvas.drawPath(path, Paint()..shader = fill.createShader(rect));
    canvas.drawPath(
      path,
      Paint()
        ..shader = rim.createShader(rect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }
}

class _UploadCard extends StatelessWidget {
  const _UploadCard({
    required this.entry,
    required this.sending,
    required this.replay,
    this.blockedReason,
    this.progress,
    this.onOpen,
  });

  final PendingUpload entry;
  final bool sending;
  final VoidCallback replay;
  final String? blockedReason;
  final JobProgress? progress;
  final OpenResult? onOpen;

  @override
  Widget build(BuildContext context) {
    final receipt = entry.accepted;
    final label = switch (entry.state) {
      PendingUploadState.pending => 'Upload not confirmed',
      PendingUploadState.conflict => 'Upload conflict. Cannot retry.',
      PendingUploadState.accepted =>
        'Accepted by server · ${_phaseLabel(progress) ?? 'Waiting for processing'}',
    };
    final action = switch (entry.state) {
      PendingUploadState.pending when blockedReason == null => TextButton(
        onPressed: sending ? null : replay,
        child: Text(sending ? 'Uploading…' : 'Retry upload'),
      ),
      PendingUploadState.accepted
          when receipt != null && onOpen != null && !_accessLost(progress) =>
        TextButton(
          onPressed: () => onOpen!(receipt.audioId, receipt.jobId),
          child: const Text('Open'),
        ),
      _ => null,
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Icon(
                    receipt == null
                        ? Icons.cloud_upload_outlined
                        : Icons.cloud_done_outlined,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              blockedReason ??
                  '${entry.options.anonymous ? 'No workspace' : 'Workspace'} · ${_date(entry.createdAt.toLocal())}',
            ),
            if (action != null)
              Align(alignment: AlignmentDirectional.centerEnd, child: action),
          ],
        ),
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({
    required super.key,
    required this.result,
    required this.deleting,
    required this.onRename,
    required this.onDelete,
    required this.openCard,
    this.progress,
    this.onOpen,
  });

  final ResultDto result;
  final bool deleting;
  final Future<void> Function(String) onRename;
  final Future<void> Function() onDelete;
  final ValueNotifier<String?> openCard;
  final JobProgress? progress;
  final OpenResult? onOpen;

  @override
  Widget build(BuildContext context) {
    final local = result.createdAt?.toLocal();
    final title = result.title?.isNotEmpty == true
        ? result.title!
        : local == null
        ? 'New recording'
        : 'Recording · ${TimeOfDay.fromDateTime(local).format(context)}';
    final workspace = result.workspaceId.isEmpty
        ? 'Personal workspace'
        : (result.workspaceName?.isNotEmpty ?? false)
        ? result.workspaceName!
        : 'Workspace ${_shortId(result.workspaceId)}';
    final status = result.status == 'pending'
        ? switch (progress?.phase) {
            ProcessingPhase.ready => 'done',
            ProcessingPhase.failed => 'failed',
            _ => result.status,
          }
        : result.status;
    void open() {
      if (context.mounted) onOpen?.call(result.audioId, result.resultId);
    }

    Future<void> rename() async {
      final name = await showSobranoDialog<String>(context, (dialog) {
        var draft = title;
        return StatefulBuilder(
          builder: (context, update) {
            final valid =
                draft.trim().isNotEmpty &&
                draft.trim().runes.length <= 120 &&
                draft.trim() != title;
            void save() {
              if (valid) Navigator.pop(dialog, draft.trim());
            }

            return SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Rename recording',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    autofocus: true,
                    initialValue: title,
                    maxLength: 120,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      labelText: 'Recording title',
                    ),
                    onChanged: (value) => update(() => draft = value),
                    onFieldSubmitted: (_) => save(),
                  ),
                  OverflowBar(
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialog),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: valid ? save : null,
                        child: const Text('Save'),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      });
      if (context.mounted && name != null) await onRename(name);
    }

    Future<void> confirmDelete() async {
      final confirmed = await showSobranoDialog<bool>(
        context,
        (dialog) => SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Delete recording?',
                style: Theme.of(dialog).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              Text('$title · $workspace'),
              const Text('This action cannot be undone.'),
              const SizedBox(height: 16),
              Wrap(
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialog, false),
                    child: const Text('Cancel'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(dialog, true),
                    child: const Text(
                      'Delete result',
                      style: TextStyle(color: AppColors.error),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
      if (confirmed == true && context.mounted) await onDelete();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SwipeActionCard(
        id: result.audioId,
        openCard: openCard,
        enabled: !deleting,
        onEdit: rename,
        onDelete: confirmDelete,
        editTooltip: 'Rename recording',
        deleteTooltip: 'Delete recording',
        onOpen: deleting || onOpen == null ? null : open,
        builder: (tap) => Semantics(
          label: title,
          child: RecordingCard(
            tapKey: ValueKey('result-recording-${result.audioId}'),
            createdAt: result.createdAt,
            status: status,
            workspaceName: workspace,
            onTap: tap,
            deleting: deleting,
          ),
        ),
      ),
    );
  }
}

class _ResultsHeading extends StatelessWidget {
  const _ResultsHeading();
  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: const Text('Results', style: SobranoType.recordingHeading),
  );
}

class _AnimatedResults extends StatefulWidget {
  const _AnimatedResults({
    super.key,
    required this.rows,
    required this.buildRow,
  });
  final List<ResultDto> rows;
  final Widget Function(ResultDto) buildRow;

  @override
  State<_AnimatedResults> createState() => _AnimatedResultsState();
}

class _AnimatedResultsState extends State<_AnimatedResults> {
  final _key = GlobalKey<AnimatedListState>();
  late List<ResultDto> _rows = [...widget.rows];

  @override
  void didUpdateWidget(covariant _AnimatedResults oldWidget) {
    super.didUpdateWidget(oldWidget);
    final list = _key.currentState;
    if (list == null) {
      _rows = [...widget.rows];
      return;
    }
    final ids = widget.rows.map((r) => r.audioId).toSet();
    for (var i = _rows.length - 1; i >= 0; i--) {
      if (!ids.contains(_rows[i].audioId)) {
        final row = _rows.removeAt(i);
        list.removeItem(
          i,
          (_, animation) => SizeTransition(
            sizeFactor: animation,
            child: FadeTransition(
              opacity: animation,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: RecordingCard(
                  createdAt: row.createdAt,
                  status: row.status,
                  workspaceName: row.workspaceId.isEmpty
                      ? 'Personal workspace'
                      : row.workspaceName ??
                            'Workspace ${_shortId(row.workspaceId)}',
                ),
              ),
            ),
          ),
          duration: Pulse.time(context, Pulse.select),
        );
      }
    }
    for (var i = 0; i < widget.rows.length; i++) {
      final row = widget.rows[i];
      if (i < _rows.length && _rows[i].audioId == row.audioId) {
        _rows[i] = row;
      } else {
        final old = _rows.indexWhere((r) => r.audioId == row.audioId);
        if (old >= 0) {
          _rows.removeAt(old);
          list.removeItem(
            old,
            (_, _) => const SizedBox.shrink(),
            duration: Duration.zero,
          );
        }
        _rows.insert(i, row);
        list.insertItem(i, duration: Pulse.time(context, Pulse.select));
      }
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedList(
    key: _key,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    padding: EdgeInsets.zero,
    initialItemCount: _rows.length,
    itemBuilder: (_, index, animation) => SizeTransition(
      sizeFactor: animation,
      child: widget.buildRow(_rows[index]),
    ),
  );
}

class _Message extends StatelessWidget {
  const _Message({required this.text, required this.onRetry});
  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(text),
        TextButton(onPressed: onRetry, child: const Text('Retry loading')),
      ],
    ),
  );
}

String _safeMessage(Object? error, String fallback) =>
    error is AppException ? error.message : fallback;

String _shortId(String id) => id.length > 12 ? '${id.substring(0, 12)}…' : id;

bool _accessLost(JobProgress? progress) {
  final error = progress?.error;
  return error is NotFoundException ||
      error is ApiFailure &&
          (error.kind == ApiFailureKind.notFound ||
              error.kind == ApiFailureKind.forbidden);
}

String _date(DateTime date) {
  String pad(int value) => value.toString().padLeft(2, '0');
  return '${pad(date.day)}.${pad(date.month)}.${date.year}';
}

String? _phaseLabel(JobProgress? progress) => switch (progress?.phase) {
  ProcessingPhase.waiting => 'Processing',
  ProcessingPhase.ready => 'Transcript ready',
  ProcessingPhase.failed => 'Processing error',
  ProcessingPhase.cancelled => 'Processing cancelled',
  ProcessingPhase.expired => 'The processing session expired',
  ProcessingPhase.unavailable => 'Result unavailable',
  ProcessingPhase.unsupported => 'Unknown status',
  null => null,
};
