import 'package:dict_ai/core/network/deletion_wait.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../support/deletion_fixtures.dart';

void main() {
  testWidgets(
    'wall-clock deadline is rechecked after a background/resume jump',
    (tester) async {
      var now = DateTime.utc(2026, 12, 7);
      final wait = DeletionWait(now: () => now);
      var calls = 0;
      final result = wait.run((_) async {
        calls++;
        return const DeletionResponse.pending(Duration(seconds: 5));
      }, isCurrent: () => true);
      final failed = expectLater(result, throwsA(isA<DeletionWaitExpired>()));
      await flush(tester);
      now = now.add(const Duration(minutes: 3));
      await tester.pump(const Duration(seconds: 5));
      await failed;
      expect(calls, 1);
    },
  );
  testWidgets(
    'serial pending retries respect delays and stop on confirmation',
    (tester) async {
      final wait = DeletionWait(now: tester.binding.clock.now);
      var calls = 0;
      final result = wait.run(
        (_) async => ++calls < 3
            ? const DeletionResponse.pending(Duration(seconds: 5))
            : const DeletionResponse.confirmed(),
        isCurrent: () => true,
      );
      await flush(tester);
      expect(calls, 1);
      await tester.pump(const Duration(seconds: 4));
      expect(calls, 1);
      await tester.pump(const Duration(seconds: 1));
      await flush(tester);
      expect(calls, 2);
      await tester.pump(const Duration(seconds: 5));
      expect(await result, isTrue);
      expect(calls, 3);
      await tester.pump(const Duration(minutes: 5));
      expect(calls, 3);
    },
  );

  testWidgets('deadline includes in-flight request and cancels it', (
    tester,
  ) async {
    final wait = DeletionWait(now: tester.binding.clock.now);
    CancelToken? token;
    final result = wait.run((cancel) async {
      token = cancel;
      await cancel.whenCancel;
      throw StateError('transport cancelled');
    }, isCurrent: () => true);
    final expectation = expectLater(
      result,
      throwsA(isA<DeletionWaitExpired>()),
    );
    await tester.pump(const Duration(minutes: 2));
    await expectation;
    expect(token!.isCancelled, isTrue);
  });

  testWidgets('manual window retains long Retry-After from previous window', (
    tester,
  ) async {
    final wait = DeletionWait(now: tester.binding.clock.now);
    var calls = 0;
    Future<DeletionResponse> request(CancelToken _) async => ++calls == 1
        ? const DeletionResponse.pending(Duration(seconds: 150))
        : const DeletionResponse.confirmed();
    final first = wait.run(request, isCurrent: () => true);
    final failed = expectLater(first, throwsA(isA<DeletionWaitExpired>()));
    await flush(tester);
    await tester.pump(const Duration(minutes: 2));
    await failed;
    final manual = wait.run(request, isCurrent: () => true);
    await flush(tester);
    expect(calls, 1);
    await tester.pump(const Duration(seconds: 29));
    expect(calls, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(await manual, isTrue);
    expect(calls, 2);
  });

  for (final stop in [true, false]) {
    testWidgets('stop/current fence ends waiting without a new DELETE: $stop', (
      tester,
    ) async {
      final wait = DeletionWait(now: tester.binding.clock.now);
      var current = true, calls = 0;
      final result = wait.run((_) async {
        calls++;
        return const DeletionResponse.pending(Duration(seconds: 5));
      }, isCurrent: () => current);
      await flush(tester);
      if (stop) {
        wait.stop();
      } else {
        current = false;
      }
      await tester.pump(const Duration(seconds: 5));
      expect(await result, isFalse);
      await tester.pump(const Duration(minutes: 3));
      expect(calls, 1);
    });
  }

  testWidgets('zero delay is bounded and transport failure is never retried', (
    tester,
  ) async {
    final wait = DeletionWait(now: tester.binding.clock.now);
    var calls = 0;
    final result = wait.run((_) async {
      if (++calls == 1) return const DeletionResponse.pending(Duration.zero);
      throw StateError('lost response');
    }, isCurrent: () => true);
    final failed = expectLater(result, throwsStateError);
    await flush(tester);
    expect(calls, 1);
    await tester.pump(const Duration(seconds: 1));
    await failed;
    await tester.pump(const Duration(minutes: 3));
    expect(calls, 2);
  });
}
