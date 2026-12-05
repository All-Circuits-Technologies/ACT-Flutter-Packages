// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_result/act_dart_result.dart';

/// The result of a request sent to a REST API through Amplify
enum AmplifyApiStatus with MixinResultStatus {
  /// The request succeeded: the server answered with a status of the 2xx family
  ok(isSuccess: true, canBeRetried: true),

  /// The request fails because the server couldn't be reached, or because the request timed out
  networkError(isSuccess: false, canBeRetried: true),

  /// The request fails because the credentials of the user are missing, expired or refused
  authError(isSuccess: false, canBeRetried: false),

  /// The request fails because the server answered with a status which isn't of the 2xx family
  httpError(isSuccess: false, canBeRetried: false),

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
  const AmplifyApiStatus({required this.isSuccess, required this.canBeRetried});
}
