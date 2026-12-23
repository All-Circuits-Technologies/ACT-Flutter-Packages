// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_dart_utility/act_dart_utility.dart';
import 'package:fake_async/fake_async.dart';
import 'package:test/test.dart';

/// A source of integers which manages its waiters with the mixin.
class _FakeSource with MixinResponseWaiters<int>;

/// A source of nullable integers which manages its waiters with the mixin.
class _FakeNullableSource with MixinResponseWaiters<int?>;

/// The result a waiter of the [_FakeSource] ends with
typedef _Answer = ResultWithStatus<ResponseWaiterStatus, int>;

/// The result of a waiter which got the value 4
const _received4 = _Answer(status: ResponseWaiterStatus.ok, value: 4);

/// The result of a waiter whose wait was cancelled
const _cancelled = _Answer(status: ResponseWaiterStatus.cancelled);

/// The result of a waiter whose timeout raised
const _timedOut = _Answer(status: ResponseWaiterStatus.timeout);

/// A short timeout, to leave the wait of a test by it.
const _aShortTimeout = Duration(seconds: 2);

/// Tests the waiters a [MixinResponseWaiters] creates, and what it does with the pending ones.
void main() {
  late _FakeSource source;

  setUp(() => source = _FakeSource());

  group("MixinResponseWaiters.completeResponseWaiters", () {
    test("gives the value to the waiter which is waiting", () async {
      final waiter = source.createResponseWaiter();
      final answer = waiter.waitResponse();

      source.completeResponseWaiters(4);

      final received = await answer;
      expect(received, _received4);
    });

    test("gives the value to all the pending waiters", () async {
      final first = source.createResponseWaiter();
      final second = source.createResponseWaiter();
      final answers = Future.wait([first.waitResponse(), second.waitResponse()]);

      source.completeResponseWaiters(4);

      final received = await answers;
      expect(received, [_received4, _received4]);
    });

    test("gives the value to a waiter which is created before it waits", () async {
      final waiter = source.createResponseWaiter();

      source.completeResponseWaiters(4);

      final received = await waiter.waitResponse();
      expect(received, _received4);
    });

    test("leaves out the waiters which were over before the value comes", () async {
      final cancelled = source.createResponseWaiter();
      final kept = source.createResponseWaiter();
      await cancelled.cancel();
      final answer = kept.waitResponse();

      source.completeResponseWaiters(4);

      final cancelledResult = await cancelled.waitResponse();
      expect(cancelledResult, _cancelled);
      final receivedResult = await answer;
      expect(receivedResult, _received4);
    });

    test("doesn't give the value to a waiter created after it", () {
      fakeAsync((fake) {
        source.completeResponseWaiters(4);
        _Answer? answer;
        var isOver = false;

        unawaited(
          source.createResponseWaiter().waitResponse().then((value) {
            answer = value;
            isOver = true;
          }),
        );
        fake.flushMicrotasks();

        expect(isOver, isFalse);
        expect(answer, isNull);

        source.cancelResponseWaiters();
      });
    });
  });

  group("MixinResponseWaiters.completeResponseWaiters with a nullable value", () {
    test("gives a null value as a received one", () async {
      final nullableSource = _FakeNullableSource();
      final answer = nullableSource.createResponseWaiter().waitResponse();

      nullableSource.completeResponseWaiters(null);

      final received = await answer;
      expect(
        received,
        const ResultWithStatus<ResponseWaiterStatus, int?>(status: ResponseWaiterStatus.ok),
      );
    });
  });

  group("MixinResponseWaiters.cancelResponseWaiters", () {
    test("ends the wait of all the pending waiters with the cancelled status", () async {
      final first = source.createResponseWaiter();
      final second = source.createResponseWaiter();
      final answers = Future.wait([first.waitResponse(), second.waitResponse()]);

      source.cancelResponseWaiters();

      final cancelledResults = await answers;
      expect(cancelledResults, [_cancelled, _cancelled]);
    });

    test("does nothing when no waiter is pending", () {
      expect(source.cancelResponseWaiters, returnsNormally);
    });
  });

  group("ResponseWaiter.cancel", () {
    test("ends the wait with the cancelled status", () async {
      final waiter = source.createResponseWaiter();
      final answer = waiter.waitResponse();

      await waiter.cancel();

      final cancelledResult = await answer;
      expect(cancelledResult, _cancelled);
    });

    test("keeps the other waiters waiting", () async {
      final cancelled = source.createResponseWaiter();
      final kept = source.createResponseWaiter();
      final answer = kept.waitResponse();

      await cancelled.cancel();
      source.completeResponseWaiters(4);

      final receivedResult = await answer;
      expect(receivedResult, _received4);
    });

    test("keeps the value of a waiter which already got it", () async {
      final waiter = source.createResponseWaiter();
      source.completeResponseWaiters(4);

      await waiter.cancel();

      final received = await waiter.waitResponse();
      expect(received, _received4);
    });
  });

  group("ResponseWaiter.waitResponse", () {
    test("ends with the timeout status when the timeout raises, and tells it", () {
      fakeAsync((fake) {
        var timeouts = 0;
        final waiter = source.createResponseWaiter(onTimeout: () => timeouts++);
        var isOver = false;
        _Answer? answer;
        unawaited(
          waiter.waitResponse(timeout: _aShortTimeout).then((value) {
            answer = value;
            isOver = true;
          }),
        );

        fake.elapse(_aShortTimeout - const Duration(milliseconds: 1));

        expect(isOver, isFalse);
        expect(timeouts, 0);

        fake.elapse(const Duration(milliseconds: 1));

        expect(isOver, isTrue);
        expect(answer, _timedOut);
        expect(timeouts, 1);
      });
    });

    test("waits for ten seconds when it is given no timeout", () {
      fakeAsync((fake) {
        final waiter = source.createResponseWaiter();
        var isOver = false;
        unawaited(waiter.waitResponse().then((_) => isOver = true));

        fake.elapse(ResponseWaiter.defaultTimeout - const Duration(milliseconds: 1));

        expect(isOver, isFalse);

        fake.elapse(const Duration(milliseconds: 1));

        expect(isOver, isTrue);
      });
    });

    test("waits for ever when the timeout is null", () {
      fakeAsync((fake) {
        final waiter = source.createResponseWaiter();
        var isOver = false;
        unawaited(waiter.waitResponse(timeout: null).then((_) => isOver = true));

        fake.elapse(const Duration(days: 1));

        expect(isOver, isFalse);

        source.completeResponseWaiters(4);
        fake.flushMicrotasks();

        expect(isOver, isTrue);
      });
    });

    test("cancels the timer when the value comes before the timeout", () {
      fakeAsync((fake) {
        var timeouts = 0;
        final waiter = source.createResponseWaiter(onTimeout: () => timeouts++);
        _Answer? answer;
        unawaited(waiter.waitResponse(timeout: _aShortTimeout).then((value) => answer = value));

        source.completeResponseWaiters(4);
        fake.flushMicrotasks();

        expect(fake.pendingTimers, isEmpty);
        expect(answer, _received4);

        fake.elapse(_aShortTimeout);

        expect(timeouts, 0);
      });
    });

    test("cancels the timer when the wait is cancelled", () {
      fakeAsync((fake) {
        final waiter = source.createResponseWaiter();
        unawaited(waiter.waitResponse(timeout: _aShortTimeout));

        unawaited(waiter.cancel());
        fake.flushMicrotasks();

        expect(fake.pendingTimers, isEmpty);
      });
    });

    test("doesn't take a waiter which timed out for a pending one", () {
      fakeAsync((fake) {
        final timedOut = source.createResponseWaiter();
        unawaited(timedOut.waitResponse(timeout: _aShortTimeout));
        fake.elapse(_aShortTimeout);
        _Answer? answer;
        unawaited(source.createResponseWaiter().waitResponse().then((value) => answer = value));

        source.completeResponseWaiters(4);
        fake.flushMicrotasks();

        expect(answer, _received4);
      });
    });
  });
}
