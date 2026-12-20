import 'dart:async';

import 'package:dio/dio.dart';

/// A pending response is an acknowledgement to repeat DELETE, never success.
final class DeletionResponse {
  const DeletionResponse.confirmed() : retryAfter = null;
  const DeletionResponse.pending(Duration delay) : retryAfter = delay;
  final Duration? retryAfter;
  bool get confirmed => retryAfter == null;
}

final class DeletionWaitExpired implements Exception {}

/// One bounded, serial DELETE window. Stopping only stops the client wait.
final class DeletionWait {
  DeletionWait({
    this.maximumWait = const Duration(minutes: 2),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final Duration maximumWait;
  final DateTime Function() _now;
  Timer? _deadlineTimer, _retryTimer;
  Completer<void>? _wake;
  CancelToken? _request;
  bool _stopped = false;
  bool _expired = false;
  bool _running = false;
  DateTime? _nextAttemptAt;

  Future<bool> run(
    Future<DeletionResponse> Function(CancelToken) request, {
    required bool Function() isCurrent,
    void Function()? onPending,
  }) async {
    if (_running || _stopped) return false;
    _running = true;
    _expired = false;
    final end = _now().add(maximumWait);
    _request = CancelToken();
    _deadlineTimer = Timer(maximumWait, () {
      _expired = true;
      _request?.cancel();
      _wake?.complete();
      _wake = null;
    });
    try {
      while (!_stopped && isCurrent()) {
        if (_expired || !_now().isBefore(end)) throw DeletionWaitExpired();
        final next = _nextAttemptAt;
        if (next != null && _now().isBefore(next)) {
          final wake = Completer<void>();
          _wake = wake;
          final delay = next.difference(_now());
          final remaining = end.difference(_now());
          // Also avoids oversized native/browser timers for a long header.
          _retryTimer = Timer(delay < remaining ? delay : remaining, () {
            if (!wake.isCompleted) wake.complete();
            if (identical(_wake, wake)) _wake = null;
          });
          await wake.future;
          _retryTimer?.cancel();
          continue;
        }
        final response = await request(_request!);
        if (_stopped || !isCurrent()) return false;
        if (_expired || !_now().isBefore(end)) throw DeletionWaitExpired();
        if (response.confirmed) return true;
        onPending?.call();
        // Retained across manual windows so long Retry-After is never bypassed.
        final delay = response.retryAfter! < const Duration(seconds: 1)
            ? const Duration(seconds: 1)
            : response.retryAfter!;
        _nextAttemptAt = _now().add(delay);
      }
      return false;
    } catch (_) {
      if (_stopped || !isCurrent()) return false;
      if (_expired) throw DeletionWaitExpired();
      rethrow;
    } finally {
      _deadlineTimer?.cancel();
      _retryTimer?.cancel();
      _wake = null;
      _request = null;
      _running = false;
    }
  }

  void stop() {
    _stopped = true;
    _deadlineTimer?.cancel();
    _retryTimer?.cancel();
    _request?.cancel();
    _wake?.complete();
    _wake = null;
  }
}
