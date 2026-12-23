// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_foundation/act_foundation.dart';

/// Utility class which contains methods to wait specific events
sealed class WaitUtility {
  /// The method waits for an expected status (thanks to the method [isExpectedStatus]).
  ///
  /// The method waits forever unless you give a [timeout].
  ///
  /// If you want to call a method while the status is listened, you can give a [doAction] method.
  /// If [doAction] returns false, it means that a problem occurred and we do no more need to wait
  /// for a status. In that case, the method returns the current value (retrieved with
  /// [valueGetter]).
  ///
  /// The timeout (if given) is not operational while [doAction] is called.
  ///
  /// If [statusEmitter] emits an error, the method stops waiting and returns the current value
  /// (retrieved with [valueGetter]), and the error is logged with [logger].
  static Future<T> waitForStatus<T>({
    required FutureOr<bool> Function(T status) isExpectedStatus,
    required FutureOr<T> Function() valueGetter,
    required Stream<T> statusEmitter,
    FutureOr<bool> Function()? doAction,
    Duration? timeout,
    required MixinActLogger logger,
  }) async {
    final result = await nullableWaitForStatus<T>(
      isExpectedStatus: isExpectedStatus,
      valueGetter: valueGetter,
      statusEmitter: statusEmitter,
      doAction: doAction,
      timeout: timeout,
      logger: logger,
    );

    // The result can't be null because we give a value getter which returns a non null value
    return result!;
  }

  /// The method waits for an expected status (thanks to the method [isExpectedStatus]).
  ///
  /// The method waits forever unless you give a [timeout].
  ///
  /// If you want to call a method while the status is listened, you can give a [doAction] method.
  /// If [doAction] returns false, it means that a problem occurred and we do no more need to wait
  /// for a status. In that case, the method returns the current value (retrieved with
  /// [valueGetter]).
  ///
  /// The timeout (if given) is not operational while [doAction] is called.
  ///
  /// If [valueGetter] is null or if the value returned may be null, the method may return null.
  /// Otherwise, the method always returns a non null value.
  ///
  /// If [statusEmitter] emits an error, the method stops waiting and returns the current value
  /// (retrieved with [valueGetter]), and the error is logged with [logger].
  static Future<T?> nullableWaitForStatus<T>({
    required FutureOr<bool> Function(T status) isExpectedStatus,
    required Stream<T> statusEmitter,
    FutureOr<T?> Function()? valueGetter,
    FutureOr<bool> Function()? doAction,
    Duration? timeout,
    required MixinActLogger logger,
  }) async {
    // Completer is useful to block a method until an expected data is received
    final completer = Completer<T>();

    // The completer may be completed with an error (the stream failed) before it is awaited, we
    // read this error later, so it is not an unhandled one
    completer.future.ignore();

    // This wraps the [valueGetter] method to not be forced to test the [valueGetter] nullity each
    // time. In that case, it simply returns null
    Future<T?> safeValueGetter() async => (valueGetter != null) ? valueGetter() : null;

    // Before doing action, we verify that the value isn't at the expected status
    var tmpGetValue = await safeValueGetter();

    final listener = _StatusListener<T>(
      isExpectedStatus: isExpectedStatus,
      completer: completer,
      logger: logger,
    );

    if (tmpGetValue != null) {
      await listener.checkStatus(tmpGetValue);

      if (completer.isCompleted) {
        // The value has the right value, no need to go further
        return tmpGetValue;
      }
    }

    final statusSub = listener.listenTo(statusEmitter);

    if (doAction != null) {
      final isActionDone = await doAction();
      if (!isActionDone) {
        // A problem occurred when doing action
        // Useless to wait, we leave the method
        await statusSub.cancel();
        return safeValueGetter();
      }
    }

    tmpGetValue = await safeValueGetter();

    if (tmpGetValue != null) {
      await listener.checkStatus(tmpGetValue);
    }

    // We wait to receive a status equals to the expected one, if not we return the current status
    // known
    var futureStatus = completer.future;

    if (timeout != null) {
      futureStatus = futureStatus.timeout(timeout);
    }

    T? tmpStatus;
    try {
      tmpStatus = await futureStatus;
    } catch (error) {
      tmpStatus = await safeValueGetter();
    }

    await statusSub.cancel();

    return tmpStatus;
  }
}

/// Listens to the statuses emitted while a status is waited, and completes the awaiting completer
/// when the expected one is received or when the stream fails.
class _StatusListener<T> {
  /// Says if a received status is the expected one.
  final FutureOr<bool> Function(T status) isExpectedStatus;

  /// The completer awaited by the waiting method.
  final Completer<T> completer;

  /// The logger used to report a stream error.
  final MixinActLogger logger;

  /// Class constructor
  _StatusListener({required this.isExpectedStatus, required this.completer, required this.logger});

  /// Complete the awaiting [completer] with the received [status], when it is the one expected by
  /// [isExpectedStatus] and the [completer] isn't already completed.
  Future<void> checkStatus(T status) async {
    final isExpected = await isExpectedStatus(status);
    if (isExpected && !completer.isCompleted) {
      completer.complete(status);
    }
  }

  /// Listen to the statuses emitted by [statusEmitter], and to its errors.
  StreamSubscription<T> listenTo(Stream<T> statusEmitter) =>
      statusEmitter.listen(_onStatus, onError: _onError);

  /// Called when the status emitter emits a [status], see [checkStatus].
  Future<void> _onStatus(T status) => checkStatus(status);

  /// Complete the awaiting [completer] with the [error] emitted by the stream, if it isn't already
  /// completed. The waiting method then falls back on the current value.
  void _onError(Object error, StackTrace stackTrace) {
    logger.w("The stream of statuses emitted an error, we stop waiting for the status: $error");

    if (!completer.isCompleted) {
      completer.completeError(error, stackTrace);
    }
  }
}
