import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_exception.dart';
import '../../../core/shell/system_notice.dart';
import '../../../core/network/api_error_mapper.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/glass_widgets.dart';
import '../../../shared/providers/providers.dart';
import '../data/dto/speech_status_dto.dart';
import '../data/ios_document_export.dart';
import 'processing_notifier.dart';
import 'audio_player.dart';
import 'result_detail_notifier.dart';
import 'transcript_view.dart';

String resultDetailLocation(String audioId, {String? jobId}) => Uri(
  pathSegments: ['', 'results', audioId],
  queryParameters: jobId == null ? null : {'job_id': jobId},
).toString();

class ResultDetailScreen extends ConsumerWidget {
  const ResultDetailScreen({super.key, required this.audioId, this.jobId});
  final String audioId;
  final String? jobId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(batchSessionProvider)
      .when(
        skipLoadingOnRefresh: false,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              SystemNoticeHost.of(context) == null
                  ? _safeMessage(error, 'Could not open the result.')
                  : 'Could not open the result.',
            ),
          ),
        ),
        data: (session) => session.isCurrent
            ? _Detail(
                request: (session: session, audioId: audioId, jobId: jobId),
              )
            : const Center(child: CircularProgressIndicator()),
      );
}

class _Detail extends ConsumerStatefulWidget {
  const _Detail({required this.request});
  final ResultDetailKey request;

  @override
  ConsumerState<_Detail> createState() => _DetailState();
}

class _DetailState extends ConsumerState<_Detail> {
  final _summaryController = ScrollController();
  final _transcriptController = ScrollController();

  ResultDetailKey get request => widget.request;

  @override
  void dispose() {
    _summaryController.dispose();
    _transcriptController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = resultDetailNotifierProvider(request);
    final state = ref.watch(provider);
    final notifier = ref.read(provider.notifier);
    final notices = SystemNoticeHost.of(context);
    ref.listen(provider.select((state) => state.error), (_, error) {
      if (error != null) notices?.show(error.message);
    });

    ref.listen(provider.select((state) => state.summary.error), (_, error) {
      if (error != null) {
        notices?.show(
          _safeMessage(error, 'The document is not available yet.'),
        );
      }
    });
    final progress = state.progress;
    final transcript = progress?.canonical;
    final error = state.error ?? progress?.error;
    return LayoutBuilder(
      builder: (context, constraints) {
        final gutter = math.max(16.0, (constraints.maxWidth - 760) / 2);
        return RefreshIndicator(
          onRefresh: notifier.refresh,
          child: CustomScrollView(
            key: const Key('result-detail-scroll'),
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(gutter, 16, gutter, 12),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      GlassSurface(
                        radius: 24,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.description_outlined,
                                    color: Color(0xFFB7A4FF),
                                    size: 25,
                                  ),
                                  const SizedBox(width: 10),
                                  const Expanded(
                                    child: SectionTitle('Recording result'),
                                  ),
                                  IconButton(
                                    tooltip: 'Refresh result',
                                    style: IconButton.styleFrom(
                                      overlayColor: AppColors.accent,
                                    ),
                                    onPressed: state.resolving
                                        ? null
                                        : notifier.refresh,
                                    icon: const Icon(Icons.refresh_rounded),
                                  ),
                                ],
                              ),
                              if (state.resolving) ...[
                                const SizedBox(height: 8),
                                const LinearProgressIndicator(),
                              ] else if (progress != null) ...[
                                const SizedBox(height: 8),
                                Semantics(
                                  liveRegion: true,
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.circle,
                                        size: 8,
                                        color:
                                            error != null ||
                                                progress.phase ==
                                                    ProcessingPhase.failed
                                            ? glassError
                                            : transcript != null
                                            ? AppColors.success
                                            : const Color(0xFFB7A4FF),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(_progressLabel(progress)),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              if (error != null) ...[
                                const SizedBox(height: 12),
                                if (notices == null)
                                  Semantics(
                                    liveRegion: true,
                                    child: Text(error.message),
                                  ),
                                TextButton(
                                  onPressed: notifier.refresh,
                                  child: const Text('Retry loading the result'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      if (state.jobId case final jobId?) ...[
                        const SizedBox(height: 12),
                        _ResultPanel(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ResultAudioPlayer(
                                session: request.session,
                                audioId: request.audioId,
                                jobId: jobId,
                              ),
                              if (!kIsWeb &&
                                  defaultTargetPlatform ==
                                      TargetPlatform.iOS) ...[
                                const SizedBox(height: 12),
                                _ResultExports(
                                  request: (
                                    session: request.session,
                                    audioId: request.audioId,
                                    jobId: jobId,
                                  ),
                                  status:
                                      state.error != null || _lostAccess(error)
                                      ? null
                                      : progress?.status,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      _ResultPanel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _ResultSectionTitle(
                              icon: Icons.notes_rounded,
                              label: 'Summary',
                            ),
                            const SizedBox(height: 10),
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight: (constraints.maxHeight * 0.45).clamp(
                                  200.0,
                                  480.0,
                                ),
                              ),
                              child: Scrollbar(
                                controller: _summaryController,
                                child: SingleChildScrollView(
                                  controller: _summaryController,
                                  key: const Key('result-summary-scroll'),
                                  primary: false,
                                  child: _Summary(
                                    state: state,
                                    retry: notifier.retrySummary,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      const _ResultSectionTitle(
                        icon: Icons.subject_rounded,
                        label: 'Transcript',
                      ),
                      if (transcript != null) ...[
                        const SizedBox(height: 8),
                        SizedBox(
                          height: (constraints.maxHeight * 0.55).clamp(
                            240.0,
                            600.0,
                          ),
                          child: Scrollbar(
                            controller: _transcriptController,
                            child: CustomScrollView(
                              controller: _transcriptController,
                              key: const Key('result-transcript-scroll'),
                              primary: false,
                              slivers: [
                                TranscriptView(
                                  transcript: transcript,
                                  padding: EdgeInsets.zero,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ] else ...[
                        const SizedBox(height: 8),
                        const _ResultPanel(
                          child: Text('The transcript is not available yet.'),
                        ),
                      ],
                    ],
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

class _ResultPanel extends StatelessWidget {
  const _ResultPanel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => GlassSurface(
    radius: 22,
    child: Padding(padding: const EdgeInsets.all(16), child: child),
  );
}

class _ResultSectionTitle extends StatelessWidget {
  const _ResultSectionTitle({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Row(
      children: [
        Icon(icon, size: 20, color: const Color(0xFFB7A4FF)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.titleMedium),
        ),
      ],
    ),
  );
}

class _ResultExports extends ConsumerWidget {
  const _ResultExports({required this.request, required this.status});
  final ResultAudioKey request;
  final SpeechStatusDto? status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = iosDocumentExporterProvider(request);
    final exporter = ref.watch(provider);
    final notices = SystemNoticeHost.of(context);
    ref.listen(
      provider.select((exporter) => (exporter.errorMessage, exporter.message)),
      (_, status) {
        final (error, success) = status;
        if (error != null) {
          notices?.show(error);
        } else if (success != null) {
          notices?.show(success, positive: success != 'Export cancelled.');
        }
      },
    );
    final canRequest =
        status != null &&
        IosExportKind.values.any((kind) => kind.canRequest(status));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (exporter.busy)
          TextButton.icon(
            onPressed: () =>
                unawaited(exporter.cancel().catchError((Object _) {})),
            icon: const Icon(Icons.close),
            label: const Text('Cancel export'),
          )
        else
          PopupMenuButton<IosExportKind>(
            enabled: canRequest && !exporter.needsCleanup,
            tooltip: 'Download and share',
            onSelected: (kind) => unawaited(
              exporter
                  .share(
                    audioId: request.audioId,
                    jobId: request.jobId,
                    kind: kind,
                    status: status!,
                  )
                  .catchError((Object _) => IosShareOutcome.cancelled),
            ),
            itemBuilder: (_) => [
              for (final kind in IosExportKind.values)
                PopupMenuItem(
                  value: kind,
                  enabled: kind.canRequest(status),
                  child: Text(kind.label),
                ),
            ],
            child: GlassSurface(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.ios_share),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Download and share',
                        style: TextStyle(
                          color: canRequest
                              ? null
                              : Theme.of(context).disabledColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (exporter.errorMessage ?? exporter.message case final message?
            when notices == null)
          Semantics(liveRegion: true, child: Text(message)),
        if (exporter.needsCleanup)
          TextButton(
            onPressed: exporter.retryCleanup,
            child: const Text('Retry deleting the temporary file'),
          ),
      ],
    );
  }
}

bool _lostAccess(Object? error) =>
    error is NotFoundException ||
    error is UnauthorizedException ||
    error is ApiFailure &&
        (error.kind == ApiFailureKind.forbidden ||
            error.kind == ApiFailureKind.notFound ||
            error.kind == ApiFailureKind.unauthorized);

class _Summary extends StatelessWidget {
  const _Summary({required this.state, required this.retry});
  final ResultDetailState state;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) {
    if (state.summary.isLoading) {
      return const Text('Loading summary…');
    }
    if (state.summary.hasError) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            SystemNoticeHost.of(context) == null
                ? _safeMessage(
                    state.summary.error,
                    'The document is not available yet.',
                  )
                : 'The document is not available yet.',
          ),
          TextButton(
            onPressed: retry,
            child: const Text('Retry loading the summary'),
          ),
        ],
      );
    }
    if (state.summary.asData?.value case final text?) {
      return SelectableText(text);
    }
    final status = state.progress?.status;
    return Text(switch (status?.summaryStatus) {
      SummaryStatus.failed =>
        ApiErrorMapper.summaryFailureMessage(status?.summaryError) ??
            'Could not generate a summary.',
      SummaryStatus.ready => 'The summary is not available yet.',
      SummaryStatus.unknown => 'This summary status is unsupported.',
      _ => 'The summary is still being generated.',
    });
  }
}

String _progressLabel(JobProgress progress) {
  if (progress.canonical != null) return 'The transcript is ready.';
  return switch (progress.phase) {
    ProcessingPhase.failed => 'Could not transcribe the recording.',
    ProcessingPhase.cancelled => 'Processing was cancelled.',
    ProcessingPhase.expired => 'The session timed out.',
    ProcessingPhase.unavailable => 'The result is temporarily unavailable.',
    ProcessingPhase.unsupported => 'This processing status is unsupported.',
    _ => switch (progress.status?.jobStatus) {
      SpeechJobStatus.queued => 'The recording is queued for processing.',
      SpeechJobStatus.running => 'The recording is processing.',
      SpeechJobStatus.completed => 'Waiting for the transcript.',
      _ => 'Checking the recording status…',
    },
  };
}

String _safeMessage(Object? error, String fallback) =>
    error is AppException ? error.message : fallback;
