// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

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
  static Future<T> waitForStatus<T>({
    required FutureOr<bool> Function(T status) isExpectedStatus,
    required FutureOr<T> Function() valueGetter,
    required Stream<T> statusEmitter,
    FutureOr<bool> Function()? doAction,
    Duration? timeout,
  }) async {
    final result = await nullableWaitForStatus<T>(
      isExpectedStatus: isExpectedStatus,
      valueGetter: valueGetter,
      statusEmitter: statusEmitter,
      doAction: doAction,
      timeout: timeout,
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
  static Future<T?> nullableWaitForStatus<T>({
    required FutureOr<bool> Function(T status) isExpectedStatus,
    required Stream<T> statusEmitter,
    FutureOr<T?> Function()? valueGetter,
    FutureOr<bool> Function()? doAction,
    Duration? timeout,
  }) async {
    // Completer is useful to block a method until an expected data is received
    final completer = Completer<T>();

    // This wraps the [valueGetter] method to not be forced to test the [valueGetter] nullity each
    // time. In that case, it simply returns null
    Future<T?> safeValueGetter() async => (valueGetter != null) ? valueGetter() : null;

    // Before doing action, we verify that the value isn't at the expected status
    var tmpGetValue = await safeValueGetter();

    if (tmpGetValue != null) {
      await _onStatusReceived(tmpGetValue, isExpectedStatus, completer);

      if (completer.isCompleted) {
        // The value has the right value, no need to go further
        return tmpGetValue;
      }
    }

    final statusSub = statusEmitter.listen(
      (status) => _onStatusReceived(status, isExpectedStatus, completer),
    );

    if (doAction != null && !(await doAction())) {
      // A problem occurred when doing action
      // Useless to wait, we leave the method
      await statusSub.cancel();
      return safeValueGetter();
    }

    tmpGetValue = await safeValueGetter();

    if (tmpGetValue != null) {
      await _onStatusReceived(tmpGetValue, isExpectedStatus, completer);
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

  /// Complete the awaiting [completer] with the received [status], when it is the one expected by
  /// [isExpectedStatus] and the [completer] isn't already completed.
  static Future<void> _onStatusReceived<T>(
    T status,
    FutureOr<bool> Function(T status) isExpectedStatus,
    Completer<T> completer,
  ) async {
    if ((await isExpectedStatus(status)) && !completer.isCompleted) {
      completer.complete(status);
    }
  }
}
