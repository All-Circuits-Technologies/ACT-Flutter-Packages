// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_dart_utility/act_dart_utility.dart';
import 'package:fake_async/fake_async.dart';
import 'package:meta/meta.dart';
import 'package:test/test.dart';

/// A watcher which records when it woke up and when it went back to sleep.
class _RecordingWatcher extends SharedWatcher<_Handler> {
  /// The steps the watcher went through, in the order it went through them.
  final List<String> steps;

  /// Class constructor
  _RecordingWatcher({super.thresholdDuration}) : steps = [];

  /// {@macro act_dart_utility.SharedWatcher.generateHandler}
  ///
  /// Hands out a handler which belongs to the recording watcher.
  @override
  _Handler generateHandler() => _Handler(this);

  /// {@macro act_dart_utility.SharedWatcher.atFirstHandler}
  ///
  /// Records the "awake" step.
  @override
  Future<void> atFirstHandler() async => steps.add("awake");

  /// {@macro act_dart_utility.SharedWatcher.whenNoMoreHandler}
  ///
  /// Records the "asleep" step.
  @override
  Future<void> whenNoMoreHandler() async => steps.add("asleep");
}

/// The handler the recording watcher hands out.
class _Handler extends SharedHandler {
  /// Class constructor, with the watcher which handed it out
  _Handler(super.watcher);
}

/// A handler which considers all its instances as equal.
@immutable
class _EqualHandler extends SharedHandler {
  /// Every instance has the same hash code.
  @override
  int get hashCode => 1;

  /// Class constructor, with the watcher which handed it out
  _EqualHandler(super.watcher);

  /// Every instance is equal to the others.
  @override
  bool operator ==(Object other) => other is _EqualHandler;
}

void main() {
  group("SharedWatcher", () {
    test("wakes up when its first handler is created", () async {
      final watcher = _RecordingWatcher();

      watcher.generateHandler();
      await pumpEventQueue();

      expect(watcher.steps, ["awake"]);
    });

    test("only wakes up once whatever the number of handlers", () async {
      final watcher = _RecordingWatcher();

      watcher
        ..generateHandler()
        ..generateHandler();
      await pumpEventQueue();

      expect(watcher.steps, ["awake"]);
    });

    test("goes back to sleep when its last handler is closed", () async {
      final watcher = _RecordingWatcher();
      final handler = watcher.generateHandler();

      await handler.disposeLifeCycle();

      expect(watcher.steps, ["awake", "asleep"]);
    });

    test("stays awake while one handler is left", () async {
      final watcher = _RecordingWatcher();
      final handler = watcher.generateHandler();
      watcher.generateHandler();
      await pumpEventQueue();

      await handler.disposeLifeCycle();

      expect(watcher.steps, ["awake"]);
    });

    test("wakes up again when a handler is created after the last one was closed", () async {
      final watcher = _RecordingWatcher();
      final handler = watcher.generateHandler();
      await handler.disposeLifeCycle();

      watcher.generateHandler();
      await pumpEventQueue();

      expect(watcher.steps, ["awake", "asleep", "awake"]);
    });

    test("stays awake when a handler is closed twice while another one is left", () async {
      final watcher = _RecordingWatcher();
      final handler = watcher.generateHandler();
      watcher.generateHandler();
      await pumpEventQueue();

      await handler.disposeLifeCycle();
      await handler.disposeLifeCycle();

      expect(watcher.steps, ["awake"]);
    });

    test("goes back to sleep only once when its last handler is closed twice", () async {
      final watcher = _RecordingWatcher();
      final handler = watcher.generateHandler();

      await handler.disposeLifeCycle();
      await handler.disposeLifeCycle();

      expect(watcher.steps, ["awake", "asleep"]);
    });

    test("counts two handlers which are equal as two handlers", () async {
      final watcher = _RecordingWatcher();
      final first = _EqualHandler(watcher);
      _EqualHandler(watcher);
      await pumpEventQueue();

      await first.disposeLifeCycle();

      expect(watcher.steps, ["awake"]);
    });

    test("attaching a handler which is already attached has no effect", () async {
      final watcher = _RecordingWatcher();
      final handler = watcher.generateHandler();
      await pumpEventQueue();

      await watcher.attach(handler);
      await handler.disposeLifeCycle();

      expect(watcher.steps, ["awake", "asleep"]);
    });

    test("detaching a handler which is not attached has no effect", () async {
      final watcher = _RecordingWatcher();
      final other = _RecordingWatcher();
      final handler = watcher.generateHandler();
      await pumpEventQueue();

      await watcher.detach(other.generateHandler());

      expect(watcher.steps, ["awake"]);
      await handler.disposeLifeCycle();
    });

    test("does nothing when it has never had any handler", () async {
      final watcher = _RecordingWatcher();

      await pumpEventQueue();

      expect(watcher.steps, isEmpty);
    });

    test("completes its disposal even when it has nothing to stop", () async {
      final watcher = _RecordingWatcher();

      await expectLater(watcher.disposeLifeCycle(), completes);
    });
  });

  group("SharedWatcher.disposeLifeCycle", () {
    test("cancels the pending threshold timer", () {
      fakeAsync((async) {
        final watcher = _RecordingWatcher(thresholdDuration: const Duration(seconds: 10));
        final handler = watcher.generateHandler();
        async.flushMicrotasks();
        unawaited(handler.disposeLifeCycle());
        async.flushMicrotasks();

        unawaited(watcher.disposeLifeCycle());
        async.elapse(const Duration(seconds: 10));

        expect(watcher.steps, ["awake"]);
      });
    });
  });

  group("SharedWatcher threshold", () {
    test("waits the threshold before going back to sleep", () {
      fakeAsync((async) {
        final watcher = _RecordingWatcher(thresholdDuration: const Duration(seconds: 10));
        final handler = watcher.generateHandler();
        async.flushMicrotasks();

        unawaited(handler.disposeLifeCycle());
        async.flushMicrotasks();

        expect(watcher.steps, ["awake"]);

        async.elapse(const Duration(seconds: 10));

        expect(watcher.steps, ["awake", "asleep"]);
      });
    });

    test("stays awake when a handler comes back before the threshold", () {
      fakeAsync((async) {
        final watcher = _RecordingWatcher(thresholdDuration: const Duration(seconds: 10));
        final handler = watcher.generateHandler();
        async.flushMicrotasks();
        unawaited(handler.disposeLifeCycle());

        async.elapse(const Duration(seconds: 5));
        watcher.generateHandler();
        async.elapse(const Duration(seconds: 10));

        expect(watcher.steps, ["awake"]);
      });
    });
  });
}
