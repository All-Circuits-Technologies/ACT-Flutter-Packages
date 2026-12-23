// SPDX-FileCopyrightText: 2024 - 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_shared_auth/act_shared_auth.dart';
import 'package:meta/meta.dart';

/// This mixin has to be used by third party package when implementing shared authentication.
mixin MixinAuthService {
  /// {@template act_shared_auth.MixinAuthService.authStatus}
  /// This is the current [AuthStatus]
  /// {@endtemplate}
  AuthStatus get authStatus;

  /// {@template act_shared_auth.MixinAuthService.authStatusStream}
  /// This stream emits [AuthStatus] update
  /// {@endtemplate}
  Stream<AuthStatus> get authStatusStream;

  /// {@template act_shared_auth.MixinAuthService.storageService}
  /// This is the storage service used to load and store the user ids such as its password, username
  /// and tokens.
  ///
  /// If null, this means we don't want to store this data or a third party package we use already
  /// does it.
  ///
  /// Be careful, the storage service is set after the service creation and not given in its
  /// constructor.
  /// {@endtemplate}
  MixinAuthStorageService? get storageService => null;

  /// {@template act_shared_auth.MixinAuthService.setStorageService}
  /// Set the current storage service.
  ///
  /// If null, this means we don't want to store this data or a third party package we use already
  /// does it.
  ///
  /// Be careful, this method is called by the `AbsAuthManager` after the service creation and not
  /// given in its constructor. Therefore, you have to manage the loading of tokens or ids from
  /// memory in this method.
  /// {@endtemplate}
  Future<void> setStorageService(MixinAuthStorageService? storageService) async {}

  /// {@template act_shared_auth.MixinAuthService.signUp}
  /// User self-registration entry-point
  ///
  /// Depending on service, [accountId] is either an account identifier or an email address.
  /// It must be chosen uniquely among all accounts.
  ///
  /// [password] must match service requirements.
  ///
  /// [email] is often required by services as an anti-robot feature. Service may sent it a code
  /// to ensure user own this email address, in such case a subsequent call to [confirmSignUp]
  /// is required to complete account sign-up. Services requiring an email address for [accountId]
  /// will likely ignore this parameter or can just test it against [accountId] if provided.
  ///
  /// You are advised to read method implementation documentation for service-specific details.
  /// DO NOT USE THIS METHOD IF THE THIRD PARTY PACKAGE SERVICE DOESN'T OVERRIDE IT
  /// {@endtemplate}
  Future<AuthSignUpResult> signUp({
    required String accountId,
    required String password,
    String? email,
  }) => crashUnimplemented("signUp");

  /// {@template act_shared_auth.MixinAuthService.confirmSignUp}
  /// User self-registration second half
  ///
  /// [signUp] self-registration may require user to input a code received by mail or by phone.
  /// This is the purpose of this method.
  ///
  /// [accountId] identifies account to confirm. Some services may also accept user email or phone.
  /// [code] is the code sent to user by [signUp] procedure (likely into its mailbox)
  ///
  /// You are advised to read method implementation documentation for service-specific details.
  /// DO NOT USE THIS METHOD IF THE THIRD PARTY PACKAGE SERVICE DOESN'T OVERRIDE IT
  /// {@endtemplate}
  Future<AuthSignUpResult> confirmSignUp({required String accountId, required String code}) =>
      crashUnimplemented("confirmSignUp");

  /// {@template act_shared_auth.MixinAuthService.resendSignUpCode}
  /// Re-ask a sign-up confirmation code
  ///
  /// Confirmation code sent by [signUp] may not have reached its destination.
  /// This method can cope with a transient delivery failure by resending a code.
  ///
  /// [accountId] identifies account to confirm. Some services may also accept user email or phone.
  ///
  /// You are advised to read method implementation documentation for service-specific details.
  /// DO NOT USE THIS METHOD IF THE THIRD PARTY PACKAGE SERVICE DOESN'T OVERRIDE IT
  /// {@endtemplate}
  Future<AuthSignUpResult> resendSignUpCode({required String accountId}) =>
      crashUnimplemented("resendSignUpCode");

  /// {@template act_shared_auth.MixinAuthService.signInUser}
  /// Sign the user in the application
  ///
  /// [username] may also be an user email or anything else accepted as username by your third party
  /// service
  /// {@endtemplate}
  Future<AuthSignInResult> signInUser({required String username, required String password});

  /// {@template act_shared_auth.MixinAuthService.confirmSignIn}
  /// This method allows to confirm the sign in.
  /// In case, an admin creates an user with a temporary password, this method is used to send the
  /// new password.
  ///
  /// DO NOT USE THIS METHOD IF THE THIRD PARTY PACKAGE SERVICE DOESN'T OVERRIDE IT
  /// {@endtemplate}
  Future<AuthSignInResult> confirmSignIn({required String confirmationValue}) async =>
      crashUnimplemented("confirmSignIn");

  /// {@template act_shared_auth.MixinAuthService.redirectToExternalUserSignIn}
  /// This method allows to redirect the sign in to an external page.
  ///
  /// This can be used to manage OAuth2.0 authentication.
  ///
  /// DO NOT USE THIS METHOD IF THE THIRD PARTY PACKAGE SERVICE DOESN'T OVERRIDE IT
  /// {@endtemplate}
  Future<AuthSignInResult> redirectToExternalUserSignIn() async =>
      crashUnimplemented("redirectToExternalUserSignIn");

  /// {@template act_shared_auth.MixinAuthService.signOut}
  /// Log out the user from the application
  ///
  /// Return true if no problem occurred. When it returns false, the sign out may be incomplete: the
  /// user may still be signed in, the storage may still keep what signs them in again at the next
  /// start, or their session may still be open at the provider.
  /// {@endtemplate}
  Future<bool> signOut();

  /// {@template act_shared_auth.MixinAuthService.isUserSigned}
  /// Test if an user is signed to the app (or not)
  /// {@endtemplate}
  Future<bool> isUserSigned();

  /// {@template act_shared_auth.MixinAuthService.getCurrentUserId}
  /// Get the current user id
  ///
  /// On success, the value is the id of the current user, or `null` if no user is logged. The
  /// status is an error when the provider failed to answer (the value is then `null`).
  ///
  /// DO NOT USE THIS METHOD IF THE THIRD PARTY PACKAGE SERVICE DOESN'T OVERRIDE IT
  /// {@endtemplate}
  Future<ResultWithBoolStatus<String>> getCurrentUserId() async =>
      crashUnimplemented("getUserCurrentId");

  /// {@template act_shared_auth.MixinAuthService.getTokens}
  /// Get the tokens of the logged user. On success, the value is the tokens of the logged user,
  /// or `null` if no user is logged. The status is an error when the provider failed to answer
  /// (the value is then `null`). When the tokens are not null, the object:
  ///
  /// - must contain an `access token`,
  /// - could contain a `refresh token`,
  /// - could contain a `id token` (if the tokens are linked to OAuth process)
  ///
  /// The implementation of this method must try to get valid Tokens. This means if the
  /// auth service stores a refresh token and/or the username and password, the method will try to
  /// use them to get a valid access token when calling this method.
  ///
  /// DO NOT USE THIS METHOD IF THE THIRD PARTY PACKAGE SERVICE DOESN'T OVERRIDE IT
  /// {@endtemplate}
  Future<ResultWithBoolStatus<AuthTokens>> getTokens() async => crashUnimplemented("getTokens");

  /// {@template act_shared_auth.MixinAuthService.resetPassword}
  /// This method fires the password resets. A confirmation code could be sent.
  ///
  /// [username] may also be an user email or anything else accepted as username by your third party
  /// service
  ///
  /// DO NOT USE THIS METHOD IF THE THIRD PARTY PACKAGE SERVICE DOESN'T OVERRIDE IT
  /// {@endtemplate}
  Future<AuthResetPwdResult> resetPassword({required String username}) async =>
      crashUnimplemented("resetPassword");

  /// {@template act_shared_auth.MixinAuthService.confirmResetPassword}
  /// Confirm the password resetting. The [confirmationCode] is the one received by mail, SMS, etc.
  ///
  /// [username] may also be an user email or anything else accepted as username by your third party
  /// service
  ///
  /// DO NOT USE THIS METHOD IF THE THIRD PARTY PACKAGE SERVICE DOESN'T OVERRIDE IT
  /// {@endtemplate}
  Future<AuthResetPwdResult> confirmResetPassword({
    required String username,
    required String newPassword,
    required String confirmationCode,
  }) async => crashUnimplemented("confirmResetPassword");

  /// {@template act_shared_auth.MixinAuthService.updatePassword}
  /// Allows to update the user password.
  ///
  /// An user must be connected to call this method.
  ///
  /// DO NOT USE THIS METHOD IF THE THIRD PARTY PACKAGE SERVICE DOESN'T OVERRIDE IT
  /// {@endtemplate}
  Future<AuthResetPwdResult> updatePassword({
    required String oldPassword,
    required String newPassword,
  }) async => crashUnimplemented("updatePassword");

  /// {@template act_shared_auth.MixinAuthService.getEmailAddress}
  /// Get email address of currently logged user
  ///
  /// A user must be connected to call this method.
  /// Returns null if no users are logged in, if account has no known emails (unlikely)
  /// or if a problem occurred
  /// {@endtemplate}
  Future<String?> getEmailAddress() async => crashUnimplemented("getEmailAddress");

  /// {@template act_shared_auth.MixinAuthService.setEmailAddress}
  /// Change email address of currently logged user
  ///
  /// A user must be connected to call this method.
  /// [address] should be a valid email address.
  /// {@endtemplate}
  Future<AuthPropertyResult> setEmailAddress(String address) async =>
      crashUnimplemented("setEmailAddress");

  /// {@template act_shared_auth.MixinAuthService.confirmEmailAddressUpdate}
  /// Confirm email address change of currently logged user
  ///
  /// A user must be connected to call this method.
  /// You may need to call this method after [setEmailAddress] depending on its result.
  /// {@endtemplate}
  Future<AuthPropertyResult> confirmEmailAddressUpdate({required String code}) async =>
      crashUnimplemented("confirmEmailAddressUpdate");

  /// {@template act_shared_auth.MixinAuthService.deleteAccount}
  /// Delete currently logged-in account
  ///
  /// A user must be connected to call this method.
  ///
  /// DO NOT USE THIS METHOD IF THE THIRD PARTY PACKAGE SERVICE DOESN'T OVERRIDE IT
  /// {@endtemplate}
  Future<AuthDeleteResult> deleteAccount() async => crashUnimplemented("deleteAccount");

  /// This trap forcibly crashes the app when unsupported methods are reached
  ///
  /// Service either misses this method implementation or it does not support it at all.
  /// If a service can support missing method but do not implement it yet, developer may want to
  /// implement it and return notSupportedYet error (which exists in all auth statuses).
  @protected
  Never crashUnimplemented(String method) =>
      ActMethodNotImplementedError.crash(caller: this, method: method);
}
