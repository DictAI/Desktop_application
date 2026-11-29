import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/shell/system_notice.dart';
import '../../../shared/providers/providers.dart';
import '../data/pending_job_store.dart';
import 'processing_notifier.dart';
import 'result_detail_notifier.dart';
import 'result_detail_screen.dart';

/// A session-local view of the existing tracker, with no requests or timers.
/// Reading a result or dismissing its notice acknowledges only that exact job.
final class ResultReadyNoticeController
    extends StateNotifier<List<ProcessingJob>> {
  ResultReadyNoticeController({
    required ProcessingNotifier tracker,
    required String ownerId,
    required bool Function() isCurrentSession,
    required bool Function(ProcessingKey) isDeleted,
  }) : _ownerId = ownerId,
       _isCurrentSession = isCurrentSession,
       _isDeleted = isDeleted,
       super(const []) {
    _removeTrackerListener = tracker.addListener(_progressChanged);
  }

  final String _ownerId;
  final bool Function() _isCurrentSession;
  final bool Function(ProcessingKey) _isDeleted;
  late final void Function() _removeTrackerListener;
  final _acknowledged = <ProcessingKey>{};
  Map<ProcessingKey, ProcessingJob> _ready = const {};
  bool _closed = false;

  bool get _current => mounted && !_closed && _isCurrentSession();

  void _progressChanged(Map<ProcessingKey, JobProgress> jobs) {
    if (!_current) {
      stopSession();
      return;
    }
    _ready = {
      for (final entry in jobs.entries)
        if (entry.value.canonicalReady &&
            entry.value.job.ownerId == _ownerId &&
            !_isDeleted(entry.key))
          entry.key: entry.value.job,
    };
    _publish();
  }

  void _publish() {
    final next = [
      for (final entry in _ready.entries)
        if (!_acknowledged.contains(entry.key)) entry.value,
    ];
    if (next.length == state.length &&
        Iterable<int>.generate(
          next.length,
        ).every((index) => next[index].key == state[index].key)) {
      return;
    }
    state = List.unmodifiable(next);
  }

  bool canOpen(ProcessingKey key) =>
      _current && _ready.containsKey(key) && !_isDeleted(key);

  void acknowledge(ProcessingKey key) {
    if (!canOpen(key)) return;
    _acknowledged.add(key);
    _publish();
  }

  void stopSession() {
    if (_closed) return;
    _closed = true;
    _ready = const {};
    _acknowledged.clear();
    if (mounted) state = const [];
  }

  @override
  void dispose() {
    _removeTrackerListener();
    stopSession();
    super.dispose();
  }
}

/// Keeps the exact result action available across authenticated routes.
class ResultReadyNoticeHost extends ConsumerWidget {
  const ResultReadyNoticeHost({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(batchSessionProvider).asData?.value;
    final router = GoRouter.of(context);
    return ListenableBuilder(
      listenable: router.routerDelegate,
      child: child,
      builder: (context, child) => Stack(
        fit: StackFit.passthrough,
        children: [
          child!,
          if (session != null && session.isCurrent)
            _SessionReadyNotice(
              key: ValueKey(session),
              session: session,
              uri: router.routerDelegate.currentConfiguration.uri,
            ),
        ],
      ),
    );
  }
}

class _SessionReadyNotice extends ConsumerStatefulWidget {
  const _SessionReadyNotice({
    super.key,
    required this.session,
    required this.uri,
  });

  final BatchSession session;
  final Uri uri;

  @override
  ConsumerState<_SessionReadyNotice> createState() =>
      _SessionReadyNoticeState();
}

class _SessionReadyNoticeState extends ConsumerState<_SessionReadyNotice> {
  final _published = <ProcessingKey>{};
  SystemNoticeHostState? _host;
  Object? _noticeId;
  ProcessingKey? _visible;
  bool _waitUntilIdle = false;

  void _noticeActivityChanged() {
    if (!_waitUntilIdle || _host?.active.value != false) return;
    setState(() => _waitUntilIdle = false);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final host = SystemNoticeHost.of(context);
    if (identical(_host, host)) return;
    _host?.active.removeListener(_noticeActivityChanged);
    _host = host;
    host?.active.addListener(_noticeActivityChanged);
  }

  @override
  void dispose() {
    _host?.active.removeListener(_noticeActivityChanged);
    if (_noticeId case final id?) _host?.hide(id: id);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final host = _host;
    final actionEnabled = ModalRoute.isCurrentOf(context) != false;
    if (_noticeId case final id?) host?.setActionEnabled(id, actionEnabled);

    final provider = resultReadyNoticeProvider(session);
    final notices = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    ref.listen(processingNotifierProvider(session.processingSession), (
      previous,
      next,
    ) {
      for (final entry in next.entries) {
        final progress = entry.value;
        if (progress.job.ownerId != session.ownerId ||
            session.jobs.isDeleted(entry.key)) {
          continue;
        }
        final message = _failureMessage(progress);
        if (message != null &&
            message != _failureMessage(previous?[entry.key])) {
          host?.show(message);
        }
      }
    });
    final router = GoRouter.of(context);
    ProcessingKey? viewed;
    final path = widget.uri.pathSegments;
    if (path.length == 2 && path.first == 'results') {
      final audioId = path[1];
      final requestedJob = widget.uri.queryParameters['job_id'];
      final detail = ref.watch(
        resultDetailNotifierProvider((
          session: session,
          audioId: audioId,
          jobId: requestedJob,
        )),
      );
      final jobId = detail.jobId ?? requestedJob;
      if (jobId != null) viewed = (audioId: audioId, jobId: jobId);
    }

    final viewedKey = viewed;
    if (viewedKey != null && notices.any((job) => job.key == viewedKey)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) controller.acknowledge(viewedKey);
      });
    }
    if (_visible case final key?
        when key == viewed || !notices.any((job) => job.key == key)) {
      host?.hide(id: _noticeId);
      _visible = null;
      _noticeId = null;
    }

    if (host != null &&
        session.isCurrent &&
        _visible == null &&
        !_waitUntilIdle) {
      final ready = notices
          .where(
            (job) =>
                job.key != viewed &&
                controller.canOpen(job.key) &&
                !_published.contains(job.key),
          )
          .firstOrNull;
      if (ready != null) {
        _published.add(ready.key);
        _visible = ready.key;
        final id = _noticeId = Object();
        host.show(
          'Transcript ready. Open',
          positive: true,
          id: id,
          noticeKey: const Key('result-ready-notice'),
          actionEnabled: actionEnabled,
          dismissLabel: 'Dismiss transcript notification',
          duration: const Duration(seconds: 8),
          onDismiss: () {
            if (!mounted || _noticeId != id) return;
            _visible = null;
            _noticeId = null;
            controller.acknowledge(ready.key);
          },
          onReplaced: () {
            if (!mounted || _noticeId != id) return;
            _visible = null;
            _noticeId = null;
            _waitUntilIdle = true;
            controller.acknowledge(ready.key);
          },
          onOpen: () {
            if (!mounted ||
                _noticeId != id ||
                !session.isCurrent ||
                !controller.canOpen(ready.key) ||
                ModalRoute.of(context)?.isCurrent == false) {
              return;
            }
            router.go(resultDetailLocation(ready.audioId, jobId: ready.jobId));
          },
        );
      }
    }
    return const SizedBox.shrink();
  }
}

String? _failureMessage(JobProgress? progress) {
  if (progress == null) return null;
  return progress.error?.message ??
      switch (progress.phase) {
        ProcessingPhase.waiting || ProcessingPhase.ready => null,
        ProcessingPhase.failed => 'Could not transcribe the recording.',
        ProcessingPhase.cancelled => 'Processing was cancelled.',
        ProcessingPhase.expired => 'The session timed out.',
        ProcessingPhase.unavailable => 'The result is temporarily unavailable.',
        ProcessingPhase.unsupported => 'This processing status is unsupported.',
      };
}
