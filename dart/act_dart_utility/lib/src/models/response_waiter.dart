// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_dart_utility/src/types/response_waiter_status.dart';

/// Wait for one value of type [T], which something else gives later on
///
/// A [ResponseWaiter] is created by a class which uses the `MixinResponseWaiters` mixin. This
/// interface allows to cancel the waiting, if something bad happens meantime.
abstract interface class ResponseWaiter<T> {
  /// The time a waiter waits for its value when [waitResponse] is not given another one
  static const defaultTimeout = Duration(seconds: 10);

  /// {@template act_dart_utility.ResponseWaiter.cancel}
  /// This allows to cancel a current waiting
  ///
  /// The wait ends with the [ResponseWaiterStatus.cancelled] status. Nothing happens when the wait
  /// is already over.
  /// {@endtemplate}
  Future<void> cancel();

  /// {@template act_dart_utility.ResponseWaiter.waitResponse}
  /// Wait for the value
  ///
  /// The status of the result tells how the wait ended; the value is only meaningful with the
  /// [ResponseWaiterStatus.ok] status, and may be null when [T] is nullable. The ways to
  /// leave this method are:
  /// - The value is given to the waiter: [ResponseWaiterStatus.ok]
  /// - The [timeout] has raised before we received a value: [ResponseWaiterStatus.timeout]; there
  ///   is no timeout when it is null
  /// - Something else has cancelled the waiting: [ResponseWaiterStatus.cancelled]
  /// {@endtemplate}
  Future<ResultWithStatus<ResponseWaiterStatus, T>> waitResponse({
    Duration? timeout = defaultTimeout,
  });
}
