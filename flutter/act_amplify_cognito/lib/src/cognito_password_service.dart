// SPDX-FileCopyrightText: 2024 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_shared_auth/act_shared_auth.dart';
import 'package:amplify_auth_cognito/amplify_auth_cognito.dart';
import 'package:amplify_flutter/amplify_flutter.dart';

/// This service manages the password mechanisms such as: update, reset password, etc.
class CognitoPasswordService extends AbsWithLifeCycle {
  /// The logger category of the service, a sub category of the Cognito service one
  static const _loggerCategory = "password";

  /// This is the Cognito service logs helper
  ///
  /// It is a sub logger of the logger given to the constructor, created in [initLifeCycle].
  late final LogsHelper logsHelper;

  /// The logger the service creates its own logger from, the one of the Cognito service
  final LogsHelper _parentLogsHelper;

  /// Class constructor
  ///
  /// `parentLogsHelper` is the logger of the Cognito service which owns this service.
  CognitoPasswordService({required this._parentLogsHelper}) : super();

  /// {@macro act_life_cycle.MixinWithLifeCycle.initLifeCycle}
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    logsHelper = _parentLogsHelper.createSubLogger(subCategory: _loggerCategory);
  }

  /// This method fires the password resets. A confirmation code should be sent.
  ///
  /// If an exception has to be managed particularly, do it in [_parseException]
  Future<AuthResetPwdResult> resetPassword({required String username}) async {
    AuthResetPwdResult result;
    try {
      final amplifyResult = await Amplify.Auth.resetPassword(username: username);
      if (amplifyResult.isPasswordReset) {
        logsHelper.e(
          "We ask for password reset but we aren't in the right step (it said that "
          "everything is done)",
        );
        result = const AuthResetPwdResult(status: AuthResetPwdStatus.genericError);
      } else {
        result = const AuthResetPwdResult(status: AuthResetPwdStatus.done);
      }
    } on AuthException catch (e) {
      logsHelper.e('Error resetting password: ${e.message}');
      result = AuthResetPwdResult(status: _parseException(e), extra: e);
    }

    return result;
  }

  /// Confirm the password resetting. The [confirmationCode] is the one received by mail, SMS, etc.
  ///
  /// If an exception has to be managed particularly, do it in [_parseException]
  Future<AuthResetPwdResult> confirmResetPassword({
    required String username,
    required String newPassword,
    required String confirmationCode,
  }) async {
    AuthResetPwdResult result;
    try {
      final amplifyResult = await Amplify.Auth.confirmResetPassword(
        username: username,
        newPassword: newPassword,
        confirmationCode: confirmationCode,
      );
      if (!amplifyResult.isPasswordReset) {
        logsHelper.e(
          "We try to confirm the password resetting but it hasn't been acknowledged: "
          "$amplifyResult",
        );
        result = const AuthResetPwdResult(status: AuthResetPwdStatus.genericError);
      } else {
        result = const AuthResetPwdResult(status: AuthResetPwdStatus.done);
      }
    } on AuthException catch (e) {
      logsHelper.e('Error resetting password: ${e.message}');
      result = AuthResetPwdResult(status: _parseException(e), extra: e);
    }

    return result;
  }

  /// Allows to update the user password.
  ///
  /// An user must be connected to call this method.
  ///
  /// If an exception has to be managed particularly, do it in [_parseException]
  Future<AuthResetPwdResult> updatePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    AuthResetPwdResult result;
    try {
      await Amplify.Auth.updatePassword(oldPassword: oldPassword, newPassword: newPassword);
      result = const AuthResetPwdResult(status: AuthResetPwdStatus.done);
    } on AuthException catch (e) {
      logsHelper.e('Error updating password: ${e.message}');
      result = AuthResetPwdResult(status: _parseException(e), extra: e);
    }

    return result;
  }

  /// This parses the received error to a [AuthResetPwdStatus]
  static AuthResetPwdStatus _parseException(AuthException exception) => switch (exception) {
    CodeMismatchException _ => AuthResetPwdStatus.wrongConfirmationCode,
    InvalidPasswordException _ => AuthResetPwdStatus.newPasswordNotConform,
    NetworkException _ => AuthResetPwdStatus.networkError,
    NotAuthorizedServiceException _ => AuthResetPwdStatus.wrongUsernameOrPwd,
    _ => AuthResetPwdStatus.genericError,
  };
}
