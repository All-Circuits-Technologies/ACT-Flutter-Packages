// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_result/act_dart_result.dart';

/// Tells how the wait of a `ResponseWaiter` ended
enum ResponseWaiterStatus with MixinResultStatus {
  /// The waiter got its value
  ok(isSuccess: true, canBeRetried: false),

  /// The timeout raised before the waiter got its value
  timeout(isSuccess: false, canBeRetried: true),

  /// The wait was cancelled before the waiter got its value
  cancelled(isSuccess: false, canBeRetried: false);

  /// {@macro act_dart_result.MixinResultStatus.isSuccess}
  @override
  final bool isSuccess;

  /// {@macro act_dart_result.MixinResultStatus.canBeRetried}
  @override
  final bool canBeRetried;

  /// Class constructor
  const ResponseWaiterStatus({required this.isSuccess, required this.canBeRetried});
}
