// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_dart_utility/src/models/response_waiter.dart';
import 'package:act_dart_utility/src/types/response_waiter_status.dart';

/// Manages the pending [ResponseWaiter] of a source which gives values one at a time
///
/// The class which uses this mixin creates a waiter before it acts, gives the value it receives to
/// all the pending waiters, and cancels them when the value can't come anymore:
///
/// 1. [createResponseWaiter] registers a waiter, before the action which triggers the value;
/// 2. the action is done;
/// 3. the caller waits with [ResponseWaiter.waitResponse];
/// 4. [completeResponseWaiters] gives the value to every waiter which is still pending, or
///    [cancelResponseWaiters] ends their wait with the [ResponseWaiterStatus.cancelled] status.
///
/// A waiter which is created before the action doesn't miss a value which comes right after it.
///
/// It is a mixin class: a class mixes it in, or keeps an instance of it when the waiters are only
/// an implementation detail.
mixin class MixinResponseWaiters<T> {
  /// The waiters which still wait for a value
  final _pendingWaiters = <_ResponseWaiter<T>>[];

  /// Create a [ResponseWaiter] and register it as pending, until it gets a value, is cancelled or
  /// times out
  ///
  /// [onTimeout] is called when the timeout of [ResponseWaiter.waitResponse] raises before the
  /// waiter got its value, and before the wait is cancelled.
  ResponseWaiter<T> createResponseWaiter({void Function()? onTimeout}) {
    final waiter = _ResponseWaiter<T>(this, onTimeout: onTimeout);
    _pendingWaiters.add(waiter);

    return waiter;
  }

  /// Give [value] to all the pending waiters, which are then over
  void completeResponseWaiters(T value) =>
      _finishResponseWaiters(ResultWithStatus(status: ResponseWaiterStatus.ok, value: value));

  /// End the wait of all the pending waiters with the [ResponseWaiterStatus.cancelled] status
  void cancelResponseWaiters() =>
      _finishResponseWaiters(ResultWithStatus(status: ResponseWaiterStatus.cancelled));

  /// Finish all the pending waiters with [result], and forget them
  void _finishResponseWaiters(ResultWithStatus<ResponseWaiterStatus, T> result) {
    // The list is copied: finishing a waiter takes it out of the pending ones
    for (final waiter in List.of(_pendingWaiters)) {
      waiter._finish(result);
    }
  }
}

/// The implementation of the [ResponseWaiter], created by the [MixinResponseWaiters]
class _ResponseWaiter<T> implements ResponseWaiter<T> {
  /// The owner which registers the waiter as pending
  final MixinResponseWaiters<T> _owner;

  /// This is called when the timeout raises before the waiter got its value
  final void Function()? _onTimeout;

  /// The completer which gives the result of the waiter
  final Completer<ResultWithStatus<ResponseWaiterStatus, T>> _completer;

  /// The timer of the timeout, null when there is none running
  Timer? _timer;

  /// Class constructor, which doesn't register the waiter: the owner does
  _ResponseWaiter(this._owner, {this._onTimeout})
    : _completer = Completer<ResultWithStatus<ResponseWaiterStatus, T>>();

  /// {@macro act_dart_utility.ResponseWaiter.cancel}
  @override
  Future<void> cancel() async => _finish(ResultWithStatus(status: ResponseWaiterStatus.cancelled));

  /// {@macro act_dart_utility.ResponseWaiter.waitResponse}
  @override
  Future<ResultWithStatus<ResponseWaiterStatus, T>> waitResponse({
    Duration? timeout = ResponseWaiter.defaultTimeout,
  }) {
    if (timeout != null && !_completer.isCompleted) {
      _timer?.cancel();
      _timer = Timer(timeout, _onTimeoutRaised);
    }

    return _completer.future;
  }

  /// Called when the timeout raises before the waiter got its value
  void _onTimeoutRaised() {
    if (_completer.isCompleted) {
      // Nothing to do
      return;
    }

    _onTimeout?.call();
    _finish(ResultWithStatus(status: ResponseWaiterStatus.timeout));
  }

  /// End the wait with [result]
  ///
  /// The timer of the timeout is cancelled and the waiter isn't pending anymore. Nothing happens
  /// when the wait is already over.
  void _finish(ResultWithStatus<ResponseWaiterStatus, T> result) {
    if (_completer.isCompleted) {
      // Nothing to do
      return;
    }

    _timer?.cancel();
    _timer = null;
    _owner._pendingWaiters.remove(this);
    _completer.complete(result);
  }
}
