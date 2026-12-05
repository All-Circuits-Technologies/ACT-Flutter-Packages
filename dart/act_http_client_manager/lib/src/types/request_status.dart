// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_result/act_dart_result.dart';

/// The result of the request
enum RequestStatus with MixinResultStatus {
  /// The request succeeded
  ok(isSuccess: true, canBeRetried: true),

  /// The request fails with a login error
  loginError(isSuccess: false, canBeRetried: false),

  /// The request fails because the user isn't allowed to do it
  forbiddenError(isSuccess: false, canBeRetried: false),

  /// The request fails with a timeout error
  timeoutError(isSuccess: false, canBeRetried: true),

  /// The request fails because we failed to fetch the server
  failedToFetchError(isSuccess: false, canBeRetried: true),

  /// The request fails with a global error
  globalError(isSuccess: false, canBeRetried: false);

  /// {@macro act_dart_result.MixinResultStatus.isSuccess}
  ///
  /// This is true only for [ok]
  @override
  final bool isSuccess;

  /// {@macro act_dart_result.MixinResultStatus.canBeRetried}
  @override
  final bool canBeRetried;

  /// Class constructor
  const RequestStatus({required this.isSuccess, required this.canBeRetried});
}
