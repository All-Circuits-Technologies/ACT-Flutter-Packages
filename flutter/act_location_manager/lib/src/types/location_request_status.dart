// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_result/act_dart_result.dart';

/// The result of a request of the position of the phone
enum LocationRequestStatus with MixinResultStatus {
  /// The request succeeded
  ok(isSuccess: true, canBeRetried: true),

  /// The request fails because the permissions of the location aren't granted
  permissionDenied(isSuccess: false, canBeRetried: false),

  /// The request fails because the location service is disabled
  serviceDisabled(isSuccess: false, canBeRetried: false),

  /// The request fails because the position hasn't been got in the expected time
  timeout(isSuccess: false, canBeRetried: true),

  /// The request fails with an error which isn't managed
  genericError(isSuccess: false, canBeRetried: true);

  /// {@macro act_dart_result.MixinResultStatus.isSuccess}
  ///
  /// This is true only for [ok]
  @override
  final bool isSuccess;

  /// {@macro act_dart_result.MixinResultStatus.canBeRetried}
  @override
  final bool canBeRetried;

  /// Class constructor
  const LocationRequestStatus({required this.isSuccess, required this.canBeRetried});
}
