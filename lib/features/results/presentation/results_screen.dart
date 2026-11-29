import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
            const SectionTitle('Results'),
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
                  : const Center(child: CircularProgressIndicator()),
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

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = SectionTitle.compact(context, constraints.maxWidth);
        final showActionIcons =
            constraints.maxWidth >= 370 &&
            MediaQuery.textScalerOf(context).scale(14) <= 18;
        final refresh = IconButton(
          tooltip: 'Refresh results',
          onPressed: state.page.isLoading ? null : notifier.refresh,
          icon: const Icon(Icons.refresh_rounded),
        );
        return RefreshIndicator(
          onRefresh: notifier.refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(compact ? 16 : 32),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Expanded(child: SectionTitle('Results')),
                  refresh,
                ],
              ),
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Row(
                    children: [
                      Expanded(
                        flex: showActionIcons ? 1 : 5,
                        child: GlassAction.icon(
                          icon: showActionIcons
                              ? Icons.date_range_outlined
                              : null,
                          label: 'Date range',
                          highlight: dates == null ? null : AppColors.accent,
                          onPressed: () =>
                              _chooseDates(context, notifier, dates),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: showActionIcons ? 1 : 6,
                        child: GlassAction.icon(
                          onPressed: () => context.go('/record'),
                          icon: showActionIcons ? Icons.mic_none_rounded : null,
                          label: 'New recording',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (dates != null)
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${_date(dates.start)} — ${_date(dates.end)}',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    TextButton(
                      onPressed: () => notifier.setDates(null),
                      child: const Text('Clear dates'),
                    ),
                  ],
                ),
              if (state.actionMessage case final message? when notices == null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          message,
                          style: TextStyle(
                            color: state.actionFailed ? AppColors.error : null,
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
              if (notices == null && (uploads?.damagedEntries ?? 0) > 0)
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
                    blockedReason: state.blockedReplays[entry.localId],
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
                  child: Center(child: CircularProgressIndicator()),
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
              else if (rows.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(18),
                  child: Text(
                    dates == null
                        ? 'No results yet.'
                        : 'No results for this date range.',
                  ),
                )
              else
                for (final row in rows)
                  _ResultCard(
                    key: ValueKey((row.audioId, row.resultId)),
                    result: row,
                    progress: jobs[(audioId: row.audioId, jobId: row.resultId)],
                    deleting: state.deleting.contains(row.audioId),
                    onDelete: () => notifier.delete(row.audioId),
                    onOpen: onOpen,
                  ),
              if (page != null && page.pagination.totalPages > 1)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Previous page',
                        onPressed: state.pageNumber > 1 && !state.page.isLoading
                            ? () => notifier.goToPage(state.pageNumber - 1)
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
                            state.pageNumber < page.pagination.totalPages &&
                                !state.page.isLoading
                            ? () => notifier.goToPage(state.pageNumber + 1)
                            : null,
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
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
        const glassTint = Color(0xFFA69AFF);
        return Theme(
          data: theme.copyWith(
            colorScheme: theme.colorScheme.copyWith(primary: glassTint),
            datePickerTheme: theme.datePickerTheme.copyWith(
              backgroundColor: const Color(0xFF262338),
              rangePickerBackgroundColor: const Color(0xFF1C192D),
              rangePickerHeaderBackgroundColor: const Color(0xFF302C45),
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
      colors: [Color(0xD78071ED), Color(0xC14B3A9C)],
    );
    const rim = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      stops: [0, 0.50, 1],
      colors: [Color(0xFFE2DCFF), Color(0x507F6AD5), Color(0xE0B7A4FF)],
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
    required this.onDelete,
    this.progress,
    this.onOpen,
  });

  final ResultDto result;
  final bool deleting;
  final VoidCallback onDelete;
  final JobProgress? progress;
  final OpenResult? onOpen;

  @override
  Widget build(BuildContext context) {
    final workspace = result.workspaceId.isEmpty
        ? 'No workspace'
        : (result.workspaceName?.isNotEmpty ?? false)
        ? result.workspaceName!
        : 'Workspace ${_shortId(result.workspaceId)}';
    final status =
        _phaseLabel(progress) ??
        switch (result.status) {
          'pending' => 'Processing',
          'done' => 'Transcript generated',
          'failed' => 'Processing did not complete',
          _ => 'Unknown status',
        };
    void open() {
      if (context.mounted) onOpen?.call(result.audioId, result.resultId);
    }

    return CatalogCard(
      icon: Icons.description_outlined,
      title: 'Recording ${_shortId(result.audioId)}',
      metadata:
          [
            workspace,
            status,
            if (result.createdAt case final created?) _date(created.toLocal()),
          ].join(' · ') +
          (deleting ? '\nDeleting…' : ''),
      onOpen: deleting || onOpen == null ? null : open,
      trailing: GlassOverflowMenu(
        label: 'Recording actions',
        enabled: !deleting,
        actions: [
          if (onOpen != null)
            (
              label: 'Open',
              icon: Icons.description_outlined,
              destructive: false,
              onPressed: open,
            ),
          (
            label: 'Delete result',
            icon: Icons.delete_outline_rounded,
            destructive: true,
            onPressed: () {
              if (context.mounted) onDelete();
            },
          ),
        ],
      ),
    );
  }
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
