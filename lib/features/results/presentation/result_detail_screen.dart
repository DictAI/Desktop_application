import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_exception.dart';
import '../../../core/shell/system_notice.dart';
import '../../../core/shell/tab_transition.dart';
import '../../../core/network/api_error_mapper.dart';
import '../../../core/theme/sobrano.dart';
import '../../../shared/providers/providers.dart';
import '../data/dto/speech_status_dto.dart';
import '../data/ios_document_export.dart';
import 'processing_notifier.dart';
import 'audio_player.dart';
import 'recording_status_pill.dart';
import 'result_detail_notifier.dart';
import 'speaker_editor.dart';

String resultDetailLocation(String audioId, {String? jobId}) => Uri(
  pathSegments: ['', 'results', audioId],
  queryParameters: jobId == null ? null : {'job_id': jobId},
).toString();

class ResultDetailScreen extends ConsumerWidget {
  const ResultDetailScreen({super.key, required this.audioId, this.jobId});
  final String audioId;
  final String? jobId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ColoredBox(
    color: Colors.black,
    child: ref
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
                  key: ValueKey((session, audioId, jobId)),
                  request: (session: session, audioId: audioId, jobId: jobId),
                )
              : const Center(child: CircularProgressIndicator()),
        ),
  );
}

class _Detail extends ConsumerStatefulWidget {
  const _Detail({super.key, required this.request});
  final ResultDetailKey request;
  @override
  ConsumerState<_Detail> createState() => _DetailState();
}

class _DetailState extends ConsumerState<_Detail>
    with SingleTickerProviderStateMixin {
  final _summaryController = ScrollController();
  final _transcriptController = ScrollController();
  late final _motion = TabMotionController(vsync: this, index: 0, count: 2);
  ResultDetailKey get request => widget.request;
  bool get _animate => !MediaQuery.disableAnimationsOf(context);

  @override
  void dispose() {
    _motion.dispose();
    _summaryController.dispose();
    _transcriptController.dispose();
    super.dispose();
  }

  void _select(int index) {
    _motion.cancelDrag(animate: _animate);
    _motion.syncRoute(index, animate: _animate);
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
      if (error != null)
        notices?.show(
          _safeMessage(error, 'The document is not available yet.'),
        );
    });
    final progress = state.progress;
    final transcript = progress?.canonical;
    final labels = transcript == null
        ? null
        : ref.watch(
            speakerLabels((
              session: request.session,
              audio: transcript.recordingId,
              job: transcript.jobId,
            )),
          );
    final canShareNamedTranscript =
        labels?.asData?.value.supportsSegments == true;
    final error = state.error ?? progress?.error;
    final status = _lostAccess(error) || state.error != null
        ? null
        : progress?.status;
    final job = state.jobId;
    final audioKey = job == null
        ? null
        : (session: request.session, audioId: request.audioId, jobId: job);
    final iOS = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    final export = iOS && audioKey != null
        ? ref.watch(iosDocumentExporterProvider(audioKey))
        : null;
    if (iOS && audioKey != null) {
      ref.listen(
        iosDocumentExporterProvider(
          audioKey,
        ).select((exporter) => (exporter.errorMessage, exporter.message)),
        (_, next) {
          final (failure, message) = next;
          if (failure != null)
            notices?.show(failure);
          else if (message != null)
            notices?.show(message, positive: message != 'Export cancelled.');
        },
      );
    }
    void share(IosExportKind kind) {
      if (export == null ||
          audioKey == null ||
          status == null ||
          !kind.canRequest(status))
        return;
      if (export.busy || export.needsCleanup) return;
      unawaited(
        export
            .share(
              audioId: audioKey.audioId,
              jobId: audioKey.jobId,
              kind: kind,
              status: status,
              currentSpeakerNames: kind == IosExportKind.transcriptTxt,
            )
            .catchError((Object _) => IosShareOutcome.cancelled),
      );
    }

    final canExport = export != null && !export.busy && !export.needsCleanup;
    final canShareSummary =
        canExport &&
        state.summary.asData?.value != null &&
        IosExportKind.summaryTxt.canRequest(status);
    final canShareTranscript =
        canExport &&
        transcript != null &&
        canShareNamedTranscript &&
        IosExportKind.transcriptTxt.canRequest(status);
    Future<void> refresh() async {
      if (transcript != null)
        ref.invalidate(
          speakerLabels((
            session: request.session,
            audio: transcript.recordingId,
            job: transcript.jobId,
          )),
        );
      await notifier.refresh();
    }

    final errorContent = _ResultRecovery(
      error: error,
      progress: progress,
      resolving: state.resolving,
      retry: refresh,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final gutter = math.max(16.0, (constraints.maxWidth - 760) / 2);
        // Compact controls make space for the reading panes on small phones.
        final compact =
            constraints.maxHeight < 560 ||
            MediaQuery.textScalerOf(context).scale(16) > 20;
        final spacing = compact ? 6.0 : 10.0;
        // Landscape/large text may leave less space than the fixed header needs.
        // Keep the entire upper group accessible in that exceptional viewport.
        final veryShort = constraints.maxHeight < 345;
        final header = Padding(
          padding: EdgeInsets.fromLTRB(gutter, compact ? 4 : 12, gutter, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Recording result',
                    style: SobranoType.recordingHeading,
                  ),
                ),
              ),
              SizedBox(height: spacing),
              Row(
                children: [
                  const Text(
                    'Status:',
                    style: TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: RecordingStatusPill(
                      status: _recordingStatus(progress, state.resolving),
                    ),
                  ),
                ],
              ),
              SizedBox(height: spacing),
              if (job != null && !_lostAccess(error))
                ResultAudioPlayer(
                  key: ValueKey(job),
                  session: request.session,
                  audioId: request.audioId,
                  jobId: job,
                  available:
                      status != null &&
                      status.jobStatus != SpeechJobStatus.unknown,
                  durationHint: transcript == null
                      ? null
                      : Duration(microseconds: transcript.durationUs),
                  compact: compact,
                  onShare:
                      canExport && IosExportKind.original.canRequest(status)
                      ? () => share(IosExportKind.original)
                      : null,
                ),
              if (job != null && !_lostAccess(error)) SizedBox(height: spacing),
              AnimatedBuilder(
                animation: _motion,
                builder: (context, _) => _SectionSwitch(
                  position: _motion.position,
                  selected: _motion.committedIndex,
                  compact: compact,
                  onSelected: _select,
                  onShareSummary: canShareSummary
                      ? () => share(IosExportKind.summaryTxt)
                      : null,
                  onShareTranscript: canShareTranscript
                      ? () => share(IosExportKind.transcriptTxt)
                      : null,
                ),
              ),
              SizedBox(height: spacing),
              const Divider(height: 1, thickness: 1, color: InkTone.border),
              if (export?.busy == true)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () =>
                        unawaited(export!.cancel().catchError((Object _) {})),
                    child: const Text('Cancel export'),
                  ),
                ),
              if (export?.needsCleanup == true)
                TextButton(
                  onPressed: export!.retryCleanup,
                  child: const Text('Retry deleting the temporary file'),
                ),
            ],
          ),
        );
        final pages = [
          RefreshIndicator(
            onRefresh: refresh,
            child: CustomScrollView(
              key: const Key('result-summary-scroll'),
              controller: _summaryController,
              primary: false,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(gutter, 4, gutter, 24),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        errorContent,
                        _Summary(state: state, retry: notifier.retrySummary),
                        if (export?.errorMessage != null && notices == null)
                          Text(export!.errorMessage!),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          RefreshIndicator(
            onRefresh: refresh,
            child: CustomScrollView(
              key: const Key('result-transcript-scroll'),
              controller: _transcriptController,
              primary: false,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(gutter, 4, gutter, 12),
                  sliver: SliverToBoxAdapter(child: errorContent),
                ),
                if (labels?.asData?.value.supportsSegments == false)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 8),
                    sliver: const SliverToBoxAdapter(
                      child: Text(
                        'Update the service to share current speaker names.',
                      ),
                    ),
                  ),
                if (transcript != null && !_lostAccess(error))
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 24),
                    sliver: EditableTranscript(
                      transcript: transcript,
                      session: request.session,
                    ),
                  )
                else
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 24),
                    sliver: SliverToBoxAdapter(
                      child: Text(
                        progress == null
                            ? 'The transcript is not available yet.'
                            : _progressLabel(progress),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ];
        final reader = _ResultReader(
          motion: _motion,
          pages: pages,
          animate: _animate,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (veryShort)
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: constraints.maxHeight * .74,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.topCenter,
                  child: SizedBox(width: constraints.maxWidth, child: header),
                ),
              )
            else
              header,
            Expanded(child: reader),
          ],
        );
      },
    );
  }
}

/// One pill tracks the same continuous position as both reading panes.
class _SectionSwitch extends StatelessWidget {
  const _SectionSwitch({
    required this.position,
    required this.selected,
    required this.compact,
    required this.onSelected,
    required this.onShareSummary,
    required this.onShareTranscript,
  });
  final double position;
  final int selected;
  final bool compact;
  final ValueChanged<int> onSelected;
  final VoidCallback? onShareSummary, onShareTranscript;

  double _activity(int index) => 1.0 - (position - index).abs().clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final height = math.max(
      compact ? 42.0 : 48.0,
      MediaQuery.textScalerOf(context).scale(15) * 1.4 + 16,
    );
    return SizedBox(
      height: height,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: InkTone.surface,
          borderRadius: BorderRadius.all(Radius.circular(100)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth / 2;
              const inset = 3.0;
              final shareSize = math.min(
                constraints.maxHeight - 2 * inset,
                width * .32,
              );
              const labels = ['Summary', 'Transcript'];
              final labelStyle = DefaultTextStyle.of(context).style.merge(
                const TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              );
              final shareIndex = position < .5 ? 0 : 1;
              // Fade the outgoing button to zero halfway through the swipe,
              // then fade in the incoming button at the capsule's right edge.
              final shareActivity = (2 * position - 1).abs();
              final shareRight = (position + 1) * width - inset;
              var visibleShareSize = shareSize * shareActivity;
              // Keep the moving circle clear of both labels, including at
              // accessibility text sizes. Its size falls smoothly to zero
              // while crossing a label and grows back in the available space.
              for (final (i, label) in labels.indexed) {
                final reserve = (shareSize + inset) * _activity(i);
                final painter = TextPainter(
                  text: TextSpan(text: label, style: labelStyle),
                  textDirection: Directionality.of(context),
                  textScaler: MediaQuery.textScalerOf(context),
                  maxLines: 1,
                )..layout();
                final labelWidth = math.min(
                  painter.width,
                  math.max(0.0, width - 8 - reserve),
                );
                painter.dispose();
                final center = (i + .5) * width - reserve / 2;
                final left = center - labelWidth / 2;
                final right = center + labelWidth / 2;
                final clearance = shareRight < left
                    ? (left - shareRight) * shareSize / inset
                    : shareRight - right - 2;
                visibleShareSize = math.min(
                  visibleShareSize,
                  math.max(0.0, clearance),
                );
              }
              return Stack(
                fit: StackFit.expand,
                children: [
                  Positioned(
                    left: width * position,
                    top: 0,
                    bottom: 0,
                    width: width,
                    child: const DecoratedBox(
                      key: ValueKey('result-active-section-pill'),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.all(Radius.circular(100)),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (final (i, label) in labels.indexed)
                        Expanded(
                          child: Semantics(
                            selected: selected == i,
                            button: true,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => onSelected(i),
                              child: Padding(
                                padding: EdgeInsets.only(
                                  left: 4,
                                  right: 4 + (shareSize + inset) * _activity(i),
                                ),
                                child: Center(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      label,
                                      style: labelStyle.copyWith(
                                        color: Color.lerp(
                                          Colors.white,
                                          Colors.black,
                                          _activity(i),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (visibleShareSize > 0)
                    Positioned(
                      left: shareRight - shareSize,
                      top: (constraints.maxHeight - shareSize) / 2,
                      child: _SectionShareButton(
                        size: shareSize,
                        scale: visibleShareSize / shareSize,
                        opacity: shareActivity,
                        interactive:
                            selected == shareIndex &&
                            _activity(shareIndex) == 1,
                        tooltip: shareIndex == 0
                            ? 'Share summary'
                            : 'Share transcript',
                        onPressed: shareIndex == 0
                            ? onShareSummary
                            : onShareTranscript,
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SectionShareButton extends StatelessWidget {
  const _SectionShareButton({
    required this.size,
    required this.scale,
    required this.opacity,
    required this.interactive,
    required this.tooltip,
    required this.onPressed,
  });

  final double size, scale, opacity;
  final bool interactive;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    excluding: !interactive,
    child: ExcludeFocus(
      excluding: !interactive,
      child: Opacity(
        opacity: opacity,
        child: Transform.scale(
          scale: scale,
          alignment: Alignment.centerRight,
          child: AbsorbPointer(
            absorbing: !interactive,
            child: SizedBox.square(
              dimension: size,
              child: IconButton(
                tooltip: tooltip,
                onPressed: onPressed,
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: Colors.black,
                  disabledForegroundColor: Colors.white38,
                  shape: const CircleBorder(),
                  overlayColor: Colors.transparent,
                  splashFactory: NoSplash.splashFactory,
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: Icon(Icons.ios_share_rounded, size: size * .6),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Both scrollables remain mounted. This recognizer competes normally with
/// vertical scrolling and reserves the Cupertino back-gesture edge.
class _ResultReader extends StatelessWidget {
  const _ResultReader({
    required this.motion,
    required this.pages,
    required this.animate,
  });
  final TabMotionController motion;
  final List<Widget> pages;
  final bool animate;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      return RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: <Type, GestureRecognizerFactory>{
          _ReaderSwipeRecognizer:
              GestureRecognizerFactoryWithHandlers<_ReaderSwipeRecognizer>(
                _ReaderSwipeRecognizer.new,
                (recognizer) {
                  recognizer.screenWidth = MediaQuery.sizeOf(context).width;
                  recognizer.dragStartBehavior = DragStartBehavior.down;
                  recognizer.onStart = (_) {
                    motion.beginDrag();
                  };
                  recognizer.onUpdate = (details) {
                    motion.dragBy(-(details.primaryDelta ?? 0) / width);
                  };
                  recognizer.onEnd = (details) {
                    final target = motion.endDrag(
                      -(details.primaryVelocity ?? 0) / width,
                      animate: animate,
                    );
                    if (target != null)
                      motion.syncRoute(target, animate: animate);
                  };
                  recognizer.onCancel = () =>
                      motion.cancelDrag(animate: animate);
                  recognizer.onPointerCancelled = recognizer.onCancel;
                },
              ),
        },
        child: AnimatedBuilder(
          animation: motion,
          builder: (context, _) => ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                for (var i = 0; i < pages.length; i++)
                  Offstage(
                    key: ValueKey(i),
                    offstage:
                        (i - motion.position).abs() >= 1 &&
                        i != motion.committedIndex,
                    child: ExcludeSemantics(
                      excluding: i != motion.committedIndex,
                      child: IgnorePointer(
                        ignoring: i != motion.committedIndex,
                        child: FractionalTranslation(
                          translation: Offset(i - motion.position, 0),
                          child: pages[i],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _ReaderSwipeRecognizer extends HorizontalDragGestureRecognizer {
  double screenWidth = 0;
  VoidCallback? onPointerCancelled;
  @override
  bool isPointerAllowed(PointerEvent event) =>
      event.position.dx > 24 &&
      event.position.dx < screenWidth - 24 &&
      super.isPointerAllowed(event);
  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerCancelEvent) onPointerCancelled?.call();
    super.handleEvent(event);
  }
}

class _ResultRecovery extends StatelessWidget {
  const _ResultRecovery({
    required this.error,
    required this.progress,
    required this.resolving,
    required this.retry,
  });
  final AppException? error;
  final JobProgress? progress;
  final bool resolving;
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) {
    if (resolving)
      return const Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: LinearProgressIndicator(),
      );
    if (error == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (SystemNoticeHost.of(context) == null)
          Semantics(liveRegion: true, child: Text(error!.message)),
        TextButton(
          onPressed: retry,
          child: const Text('Retry loading the result'),
        ),
      ],
    );
  }
}

String _recordingStatus(JobProgress? progress, bool resolving) {
  final status = progress?.status;
  if (status?.isTerminalFailure == true ||
      progress?.phase == ProcessingPhase.failed ||
      progress?.phase == ProcessingPhase.cancelled)
    return 'failed';
  if (status?.transcriptStatus == TranscriptStatus.ready ||
      progress?.canonical != null)
    return 'done';
  if (resolving || progress?.phase == ProcessingPhase.waiting) return 'pending';
  return 'unknown';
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
      return SelectableText(
        text,
        style: const TextStyle(
          fontFamily: 'Manrope',
          fontSize: 16,
          height: 1.55,
          color: Colors.white,
        ),
      );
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
