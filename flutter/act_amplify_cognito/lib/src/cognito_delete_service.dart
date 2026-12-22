// SPDX-FileCopyrightText: 2024 Anthony Loiseau <anthony.loiseau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_shared_auth/act_shared_auth.dart';
import 'package:amplify_auth_cognito/amplify_auth_cognito.dart';
import 'package:amplify_flutter/amplify_flutter.dart';

/// This service manages the Cognito account deletion methods
class CognitoDeleteService extends AbsWithLifeCycle {
  /// The logger category of the service, a sub category of the Cognito service one
  static const _loggerCategory = "delete";

  /// This is the Cognito service logs helper
  ///
  /// It is a sub logger of the logger given to the constructor, created in [initLifeCycle].
  late final LogsHelper logsHelper;

  /// The logger the service creates its own logger from, the one of the Cognito service
  final LogsHelper _parentLogsHelper;

  /// Class constructor
  ///
  /// `parentLogsHelper` is the logger of the Cognito service which owns this service.
  CognitoDeleteService({required this._parentLogsHelper}) : super();

  /// {@macro act_life_cycle.MixinWithLifeCycle.initLifeCycle}
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    logsHelper = _parentLogsHelper.createSubLogger(subCategory: _loggerCategory);
  }

  /// User account deletion entry-point
  ///
  /// Cognito will delete currently logged-in account.
  ///
  /// This may fail for several reason, especially in case of network error.
  Future<AuthDeleteResult> deleteAccount() async {
    AuthDeleteResult result;
    try {
      await Amplify.Auth.deleteUser();
      result = const AuthDeleteResult(status: AuthDeleteStatus.done);
    } on AuthException catch (e) {
      logsHelper.e('Error deletion: ${e.message}');
      result = AuthDeleteResult(status: _parseException(e), extra: e);
    }

    return result;
  }

  /// AWS API throw upon any error. This method converts those errors into an enum.
  static AuthDeleteStatus _parseException(AuthException exception) => switch (exception) {
    NetworkException _ =>
      // Message example: "The request failed due to a network error."
      // Recovery suggestion example: "Ensure that you have an active network connection"
      AuthDeleteStatus.networkError,
    NotAuthorizedServiceException _ =>
      // ex: "User is disabled"
      // (no recovery suggestion)
      AuthDeleteStatus.genericError,
    UserNotFoundException _ =>
      // ex: "User does not exist"
      // (no recovery suggestion)
      AuthDeleteStatus.genericError,
    _ => AuthDeleteStatus.genericError,
  };
}
