// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_dart_test_utility/act_dart_test_utility.dart';
import 'package:act_dart_utility/act_dart_utility.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:test/test.dart';

/// A source which holds a status and emits the changes.
class _StatusSource {
  /// The stream which emits the changes of the status.
  final StreamController<String> controller;

  /// The status the source holds at the moment.
  String status;

  /// Class constructor
  _StatusSource() : controller = StreamController<String>.broadcast(), status = "idle";

  /// Moves the source to [newStatus], and emits it.
  void emit(String newStatus) {
    status = newStatus;
    controller.add(newStatus);
  }

  /// Closes the stream of the changes.
  Future<void> close() => controller.close();
}

void main() {
  late _StatusSource source;

  setUp(() => source = _StatusSource());
  tearDown(() => source.close());

  group("WaitUtility.waitForStatus", () {
    test("returns at once when the status is already the expected one", () async {
      source.status = "ready";

      final status = await WaitUtility.waitForStatus<String>(
        isExpectedStatus: (status) => status == "ready",
        valueGetter: () => source.status,
        statusEmitter: source.controller.stream,
        logger: const SilentLogger(),
      );

      expect(status, "ready");
    });

    test("waits for the stream to bring the expected status", () async {
      final future = WaitUtility.waitForStatus<String>(
        isExpectedStatus: (status) => status == "ready",
        valueGetter: () => source.status,
        statusEmitter: source.controller.stream,
        logger: const SilentLogger(),
      );

      await pumpEventQueue();
      source.emit("ready");

      final status = await future;
      expect(status, "ready");
    });

    test("ignores the statuses which are not the expected one", () async {
      final future = WaitUtility.waitForStatus<String>(
        isExpectedStatus: (status) => status == "ready",
        valueGetter: () => source.status,
        statusEmitter: source.controller.stream,
        logger: const SilentLogger(),
      );

      await pumpEventQueue();
      source
        ..emit("starting")
        ..emit("ready");

      final status = await future;
      expect(status, "ready");
    });

    test("runs the action while it listens to the statuses", () async {
      final status = await WaitUtility.waitForStatus<String>(
        isExpectedStatus: (status) => status == "ready",
        valueGetter: () => source.status,
        statusEmitter: source.controller.stream,
        doAction: () {
          source.emit("ready");
          return true;
        },
        logger: const SilentLogger(),
      );

      expect(status, "ready");
    });

    test("returns the current status when the action reports a problem", () async {
      final status = await WaitUtility.waitForStatus<String>(
        isExpectedStatus: (status) => status == "ready",
        valueGetter: () => source.status,
        statusEmitter: source.controller.stream,
        doAction: () => false,
        logger: const SilentLogger(),
      );

      expect(status, "idle");
    });

    test("returns the current status when the timeout is reached", () async {
      final status = await WaitUtility.waitForStatus<String>(
        isExpectedStatus: (status) => status == "ready",
        valueGetter: () => source.status,
        statusEmitter: source.controller.stream,
        timeout: const Duration(milliseconds: 20),
        logger: const SilentLogger(),
      );

      expect(status, "idle");
    });

    test("returns the current status when the stream emits an error", () async {
      final future = WaitUtility.waitForStatus<String>(
        isExpectedStatus: (status) => status == "ready",
        valueGetter: () => source.status,
        statusEmitter: source.controller.stream,
        logger: const SilentLogger(),
      );

      await pumpEventQueue();
      source.controller.addError(StateError("the plugin failed"));

      final status = await future;
      expect(status, "idle");
    });

    test("returns the current status when the stream fails during the action", () async {
      final status = await WaitUtility.waitForStatus<String>(
        isExpectedStatus: (status) => status == "ready",
        valueGetter: () => source.status,
        statusEmitter: source.controller.stream,
        doAction: () async {
          source.controller.addError(StateError("the plugin failed"));
          await pumpEventQueue();

          return true;
        },
        logger: const SilentLogger(),
      );

      expect(status, "idle");
    });

    test("warns through the logger when the stream emits an error", () async {
      final logger = FakeLogger();
      final future = WaitUtility.waitForStatus<String>(
        isExpectedStatus: (status) => status == "ready",
        valueGetter: () => source.status,
        statusEmitter: source.controller.stream,
        logger: logger,
      );

      await pumpEventQueue();
      source.controller.addError(StateError("the plugin failed"));
      await future;

      expect(
        logger.recordsAtLevel(LogsLevel.warn).single.message.toString(),
        contains("the plugin failed"),
      );
    });

    test("accepts an asynchronous test of the status", () async {
      final future = WaitUtility.waitForStatus<String>(
        isExpectedStatus: (status) async => status == "ready",
        valueGetter: () async => source.status,
        statusEmitter: source.controller.stream,
        logger: const SilentLogger(),
      );

      await pumpEventQueue();
      source.emit("ready");

      final status = await future;
      expect(status, "ready");
    });
  });

  group("WaitUtility.nullableWaitForStatus", () {
    test("waits for the expected status without any value getter", () async {
      final future = WaitUtility.nullableWaitForStatus<String>(
        isExpectedStatus: (status) => status == "ready",
        statusEmitter: source.controller.stream,
        logger: const SilentLogger(),
      );

      await pumpEventQueue();
      source.emit("ready");

      final status = await future;
      expect(status, "ready");
    });

    test("returns null when the timeout is reached and there is no value getter", () async {
      final status = await WaitUtility.nullableWaitForStatus<String>(
        isExpectedStatus: (status) => status == "ready",
        statusEmitter: source.controller.stream,
        timeout: const Duration(milliseconds: 20),
        logger: const SilentLogger(),
      );

      expect(status, isNull);
    });

    test("returns null when the action reports a problem and there is no value getter", () async {
      final status = await WaitUtility.nullableWaitForStatus<String>(
        isExpectedStatus: (status) => status == "ready",
        statusEmitter: source.controller.stream,
        doAction: () => false,
        logger: const SilentLogger(),
      );

      expect(status, isNull);
    });

    test("stops listening to the stream once it has answered", () async {
      await WaitUtility.nullableWaitForStatus<String>(
        isExpectedStatus: (status) => status == "ready",
        statusEmitter: source.controller.stream,
        doAction: () {
          source.emit("ready");
          return true;
        },
        logger: const SilentLogger(),
      );

      expect(source.controller.hasListener, isFalse);
    });
  });
}
