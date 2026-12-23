// SPDX-FileCopyrightText: 2026 Dorian Benech <dorian.benech@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_dart_value_keeper/act_dart_value_keeper.dart';
import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_oauth2_core/act_oauth2_core.dart';
import 'package:act_shared_auth/act_shared_auth.dart';
import 'package:act_tb_extender_client/act_tb_extender_client.dart';
import 'package:act_thingsboard_client/act_thingsboard_client.dart';
import 'package:mutex/mutex.dart';

/// Signature of the function which refreshes the ThingsBoard tokens against ThingsBoard itself.
///
/// It receives the raw ThingsBoard refresh token and answers the refreshed [AuthTokens] with
/// [RequestStatus.ok], [RequestStatus.loginError] when ThingsBoard refused that refresh
/// token, or another error when ThingsBoard couldn't be reached.
typedef TbTokenRefresher = Future<ResultWithStatus<RequestStatus, AuthTokens>> Function(
  String tbRefreshToken,
);

/// Signature of the function which loads the Keycloak configuration the service reads to decide
/// whether the plain http fallback of a development stack has to be engaged.
typedef KeycloakConfLoader = DefaultOAuth2Conf? Function();

/// Signature of the function an application is told a session ended with.
///
/// Whatever an application holds which belongs to the account which is leaving, a paired device,
/// a cache or a route, is forgotten there: this package knows of none of it.
typedef OnSignOut = Future<void> Function();

/// The authentication service of an application whose users sign in with Keycloak and whose data
/// lives in ThingsBoard.
///
/// ThingsBoard validates no token but its own; therefore, the Keycloak access token is exchanged
/// at the tb-extender broker, which provisions the customer user and answers a pair of ThingsBoard
/// tokens.
///
/// ## Two sets of tokens
///
/// The tokens [getTokens] answers are the ThingsBoard ones, which is what the rest of an
/// application signs its calls with, and they are kept by the storage service the authentication
/// manager sets. The Keycloak ones are held by the Keycloak provider, and kept by the storage
/// which is handed to it, under another key: they are only ever read to call the broker and to
/// read the claims [getIdpAccessToken] hands out.
///
/// ## Sign in and refresh
///
///  - [redirectToExternalUserSignIn] runs the Keycloak PKCE flow, then exchanges its access token
///    at the broker.
///  - [getTokens] climbs a ladder of four steps: the cached ThingsBoard access token, a refresh
///    against ThingsBoard, a Keycloak refresh followed by a new broker login, and finally an
///    expired session.
///  - [signOut] ends the Keycloak session and drops both sets of tokens.
///  - [acceptTerms] writes the version of the terms the user accepted on the Keycloak account,
///    through the broker, then refreshes the Keycloak tokens so that the claim follows.
///
/// Every collaborator is given to the constructor, so this class reaches no service locator;
/// `KeycloakTbAuthServiceBuilder` is what assembles the ones an application runs with.
class KeycloakTbAuthService extends AbsWithLifeCycle with MixinAuthService {
  /// The age of the Keycloak sign in the broker deletes an account on, when the application
  /// names none: it mirrors the default of the broker.
  static const defaultDeletionMaxSignInAge = Duration(minutes: 5);

  /// This is the logs category linked to the auth service
  static const _loggerCategory = "keycloakTbAuth";

  /// The Keycloak provider, which runs the PKCE flow and owns the Keycloak tokens
  final AbsOAuth2ProviderService _provider;

  /// The client of the broker the Keycloak tokens are exchanged at
  final TbExtenderBrokerClient _brokerClient;

  /// The storage the [_provider] keeps the Keycloak tokens in, distinct from the ThingsBoard one
  final MixinAuthStorageService _keycloakStorageService;

  /// The function which refreshes the ThingsBoard tokens against ThingsBoard itself
  final TbTokenRefresher _tbTokenRefresher;

  /// The function which loads the Keycloak configuration read at init
  final KeycloakConfLoader _keycloakConfLoader;

  /// The library which speaks OAuth 2.0, the [_provider] is initialized with
  final FlutterAppAuth _appAuth;

  /// The function which tells the application that a session ended, if it asked to be told
  final OnSignOut? _onSignOut;

  /// The current authentication status, and the stream of its changes
  final ValueKeeperWithStream<AuthStatus> _authStatusKeeper;

  /// The mutex which guards the public entry points against the concurrent calls
  final Mutex _mutex;

  /// The logs helper linked to the service
  ///
  /// It is a sub logger of the parent logger given to the constructor, or a logger on its own when
  /// there is no parent logger. It is created in the constructor, and not in [initLifeCycle]:
  /// [setStorageService] logs the status of the user, and an application may call it before the
  /// service is initialized.
  final LogsHelper _logsHelper;

  /// The ThingsBoard tokens held in memory, which [_storageService] mirrors
  AuthTokens? _tbTokens;

  /// The user the broker named at the last login
  BrokerUser? _brokerUser;

  /// The storage the ThingsBoard tokens are kept in, which the authentication manager sets
  MixinAuthStorageService? _storageService;

  /// True once the [_brokerClient] is initialized, which is when it can be disposed of
  bool _brokerClientInitialized;

  /// {@macro act_shared_auth.MixinAuthService.storageService}
  @override
  MixinAuthStorageService? get storageService => _storageService;

  /// {@macro act_shared_auth.MixinAuthService.authStatus}
  @override
  AuthStatus get authStatus => _authStatusKeeper.value;

  /// {@macro act_shared_auth.MixinAuthService.authStatusStream}
  @override
  Stream<AuthStatus> get authStatusStream => _authStatusKeeper.valueStream;

  /// Class constructor
  ///
  /// [keycloakProvider] runs the PKCE flow, [_brokerClient] speaks to the broker,
  /// [_keycloakStorageService] is where the Keycloak tokens are kept, [_tbTokenRefresher] refreshes
  /// the ThingsBoard ones and [_keycloakConfLoader] answers the Keycloak configuration.
  ///
  /// [appAuth] defaults to a plain [FlutterAppAuth], and [_onSignOut] is what an application is
  /// told a session ended with.
  ///
  /// [parentLogsHelper] is the logger the service creates its own logger from, usually the one of
  /// the authentication manager which owns it. When it's null, the service logs with a logger
  /// which hasn't any parent.
  KeycloakTbAuthService({
    required AbsOAuth2ProviderService keycloakProvider,
    required this._brokerClient,
    required this._keycloakStorageService,
    required this._tbTokenRefresher,
    required this._keycloakConfLoader,
    FlutterAppAuth? appAuth,
    this._onSignOut,
    LogsHelper? parentLogsHelper,
  }) : _provider = keycloakProvider,
       _appAuth = appAuth ?? const FlutterAppAuth(),
       _authStatusKeeper = ValueKeeperWithStream(value: AuthStatus.signedOut),
       _mutex = Mutex(),
       _brokerClientInitialized = false,
       _logsHelper =
           parentLogsHelper?.createSubLogger(subCategory: _loggerCategory) ??
           LogsHelper(category: _loggerCategory);

  /// Init the service, which initializes the broker client and hands the provider the storage of
  /// the Keycloak tokens and the library it speaks OAuth 2.0 with.
  ///
  /// Throw an `ActMissingConfigException` when the URL of the broker isn't configured.
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();

    await _brokerClient.initLifeCycle();
    _brokerClientInitialized = true;

    await _provider.setStorageService(_keycloakStorageService);
    await _provider.initProvider(parentLogsHelper: _logsHelper, appAuth: _resolveAppAuth());

    if (_hasUsableTbTokens()) {
      _setAuthStatus(AuthStatus.signedIn);
    }
  }

  /// {@macro act_shared_auth.MixinAuthService.setStorageService}
  @override
  Future<void> setStorageService(MixinAuthStorageService? storageService) async {
    _storageService = storageService;

    if (storageService == null) {
      return;
    }

    // Read the ThingsBoard tokens a previous run left behind.
    _tbTokens = await storageService.loadTokens();

    // The broker named the user at the login of a previous run; its token names it too
    final rawAccessToken = _tbTokens?.accessToken?.raw;
    _brokerUser = (rawAccessToken == null) ? null : BrokerUser.tryFromTbToken(rawAccessToken);

    if (_hasUsableTbTokens()) {
      _setAuthStatus(AuthStatus.signedIn);
    }
  }

  /// {@macro act_shared_auth.MixinAuthService.signInUser}
  ///
  /// This service only signs a user in through Keycloak: there is no username and no password to
  /// give it, and [redirectToExternalUserSignIn] is what an application calls instead.
  @override
  Future<AuthSignInResult> signInUser({required String username, required String password}) async {
    _logsHelper.w(
      "signInUser isn't supported by this service, call redirectToExternalUserSignIn "
      "instead",
    );

    return const AuthSignInResult(status: AuthSignInStatus.notSupportedYet);
  }

  /// {@macro act_shared_auth.MixinAuthService.redirectToExternalUserSignIn}
  ///
  /// Runs the Keycloak PKCE flow, then exchanges the Keycloak access token at the broker.
  ///
  /// [additionalParameters] are handed to Keycloak with the authorization request: `max_age`, for
  /// the recent sign-in the broker asks before it deletes an account, is one.
  @override
  Future<AuthSignInResult> redirectToExternalUserSignIn({
    Map<String, String>? additionalParameters,
  }) => _mutex.protect(() => _unsafeRedirectToExternalUserSignIn(additionalParameters));

  /// {@macro act_shared_auth.MixinAuthService.getTokens}
  ///
  /// The value is `null`, with a success, when the session is over: no refresh is possible any more
  /// and the status becomes [AuthStatus.sessionExpired]. The status of the result is an error when
  /// a refresh failed for a reason which may not last (ThingsBoard, the broker or Keycloak could
  /// not be reached or failed).
  @override
  Future<ResultWithBoolStatus<AuthTokens>> getTokens() => _mutex.protect(_unsafeGetTokens);

  /// Get the raw access token delivered by the identity provider.
  ///
  /// Returns null when no user is signed in, or when the token can't be obtained.
  ///
  /// [getTokens] answers the ThingsBoard tokens, which is what the rest of an application talks
  /// with. This one is the Keycloak token, which only what Keycloak itself owns needs: the
  /// deletion of an account, and the claims an application reads, such as the date its terms were
  /// accepted on.
  Future<String?> getIdpAccessToken() async {
    final tokensResult = await _provider.getTokens();
    final accessToken = tokensResult.value?.accessToken;

    return (accessToken?.isValid() ?? false) ? accessToken!.raw : null;
  }

  /// Record that the user accepted the [version] of the terms.
  ///
  /// Answers true once the account carries it, false when it couldn't be recorded.
  ///
  /// The broker writes the version on the Keycloak account, then the Keycloak tokens are
  /// refreshed so that the claim in hand says the same. A refresh which fails isn't an error:
  /// the account is right, and the next refresh will carry the claim.
  Future<bool> acceptTerms({required String version}) => _mutex.protect(() async {
    final kcTokenResult = await _validKeycloakAccessToken();
    final kcAccessToken = kcTokenResult.value;
    if (kcAccessToken == null) {
      _logsHelper.w("No valid Keycloak session in hand, the terms can't be recorded");
      return false;
    }

    final status = await _brokerClient.acceptTerms(kcAccessToken, version: version);
    if (status.isError) {
      _logsHelper.w("The broker didn't record the terms acceptance: $status");
      return false;
    }

    final refreshedTokens = await _provider.getTokens(forceRefresh: true);
    if (refreshedTokens.value == null) {
      _logsHelper.i(
        "The terms are recorded but the tokens couldn't be refreshed yet, the claim "
        "will follow at the next refresh",
      );
    }

    return true;
  });

  /// {@macro act_shared_auth.MixinAuthService.signOut}
  ///
  /// Answers false when the ThingsBoard tokens or the Keycloak ones couldn't be cleared from their
  /// storage. A Keycloak session which couldn't be ended is only logged.
  @override
  Future<bool> signOut() => _mutex.protect(() async {
    await _endKeycloakSession();

    // The answer of the provider doesn't tell a Keycloak session which is still open from tokens
    // which are still stored; therefore, their storage is cleared from here
    var isStorageCleared = await _keycloakStorageService.clearTokens();

    _tbTokens = null;
    _brokerUser = null;

    final storageService = _storageService;
    if (storageService != null) {
      final areTbTokensCleared = await storageService.clearTokens();
      isStorageCleared = isStorageCleared && areTbTokensCleared;
    }

    // Whatever the application holds which belongs to the account which is leaving is forgotten
    // here, and it is the application which knows what that is.
    await _onSignOut?.call();

    _setAuthStatus(AuthStatus.signedOut);

    return isStorageCleared;
  });

  /// {@macro act_shared_auth.MixinAuthService.deleteAccount}
  ///
  /// Erases the account behind the current Keycloak session, the ThingsBoard customer, the
  /// telemetry of its devices and the Keycloak identity, then signs the user out.
  ///
  /// The sign out is deliberately outside of the protected section: [signOut] takes the same
  /// mutex, and it only runs once the account is actually gone, at which point the tokens in hand
  /// point at nothing.
  @override
  Future<AuthDeleteResult> deleteAccount() async {
    final status = await _mutex.protect(_unsafeDeleteAccount);

    if (status.isSuccess) {
      await signOut();
      return const AuthDeleteResult(status: AuthDeleteStatus.done);
    }

    return AuthDeleteResult(
      status: (status == BrokerAuthError.network)
          ? AuthDeleteStatus.networkError
          : AuthDeleteStatus.genericError,
      extra: status,
    );
  }

  /// Delete the account behind the session, once the user signed in recently enough for the
  /// broker.
  ///
  /// A session lasts thirty days, while the broker only deletes an account on a sign in younger
  /// than [maxSignInAge]: the user goes through Keycloak again first, with `max_age`, which
  /// Keycloak answers at once when its own session is that young. When the broker still answers
  /// [BrokerAuthError.reauthRequired], the sign in and the deletion are run once more, and no
  /// more.
  ///
  /// Returns null when the user left the sign in page without signing in: nothing was deleted,
  /// and there is nothing to report.
  ///
  /// The Keycloak form lets the user sign in as somebody else. When the account behind the new
  /// sign in is not the one which asked, nothing is deleted and the user is signed out: the
  /// session would otherwise go on under that other account, with what the first one left in the
  /// application. The failure then carries [BrokerAuthError.invalidToken].
  ///
  /// Not under the mutex: the methods it chains take it, and the mutex is not reentrant.
  Future<AuthDeleteResult?> deleteAccountAfterRecentSignIn({
    Duration maxSignInAge = defaultDeletionMaxSignInAge,
  }) async {
    final userResult = await getCurrentUserId();
    final user = userResult.value;
    AuthDeleteResult? result;

    for (var attempt = 0; attempt < 2; attempt++) {
      final signIn = await redirectToExternalUserSignIn(
        additionalParameters: {"max_age": "${maxSignInAge.inSeconds}"},
      );

      if (signIn.status == AuthSignInStatus.sessionExpired) {
        // This is how act_oauth2_core answers a sign in page the user closed
        return null;
      }

      if (!signIn.status.isSuccess) {
        return AuthDeleteResult(
          status: (signIn.status == AuthSignInStatus.networkError)
              ? AuthDeleteStatus.networkError
              : AuthDeleteStatus.genericError,
        );
      }

      final currentUserResult = await getCurrentUserId();
      if (currentUserResult.value != user) {
        await signOut();
        return const AuthDeleteResult(
          status: AuthDeleteStatus.genericError,
          extra: BrokerAuthError.invalidToken,
        );
      }

      result = await deleteAccount();

      if (result.extra != BrokerAuthError.reauthRequired) {
        // Only a sign in the broker still found too old is worth a second attempt
        break;
      }
    }

    return result;
  }

  /// Change the password of the account behind the session, on the Keycloak pages of the
  /// application.
  ///
  /// This is a Keycloak application-initiated action: the sign in is run again with
  /// `kc_action=UPDATE_PASSWORD`, and Keycloak asks for the new password once the user signed in.
  /// No `login_hint` is passed: AppAuth on Android throws on it as an additional parameter. The
  /// tokens of the sign in replace those of the session, as any sign in does.
  ///
  /// Returns null when the user closed the page: there is nothing to report. A password change the
  /// user cancelled on the Keycloak form is still a sign in which went through, and is answered as
  /// done. When another account signed in on the form, the user is signed out, as for
  /// [deleteAccountAfterRecentSignIn], and a generic error is answered.
  ///
  /// Not under the mutex: the methods it chains take it, and the mutex is not reentrant.
  Future<AuthSignInStatus?> redirectToExternalPasswordUpdate() async {
    final userResult = await getCurrentUserId();
    final user = userResult.value;

    final signIn = await redirectToExternalUserSignIn(
      additionalParameters: {"kc_action": "UPDATE_PASSWORD"},
    );

    if (signIn.status == AuthSignInStatus.sessionExpired) {
      // This is how act_oauth2_core answers a sign in page the user closed
      return null;
    }

    if (signIn.status.isSuccess) {
      final currentUserResult = await getCurrentUserId();
      if (currentUserResult.value != user) {
        await signOut();
        return AuthSignInStatus.genericError;
      }
    }

    return signIn.status;
  }

  /// {@macro act_shared_auth.MixinAuthService.isUserSigned}
  @override
  Future<bool> isUserSigned() => _mutex.protect(() async => _hasUsableTbTokens());

  /// {@macro act_shared_auth.MixinAuthService.getCurrentUserId}
  ///
  /// The identifier is the one the broker named at the last login, so this never fails: the
  /// status is always a success.
  @override
  Future<ResultWithBoolStatus<String>> getCurrentUserId() async =>
      ResultWithBoolStatus(status: BoolResultStatus.success, value: _brokerUser?.tbUserId);

  /// {@macro act_shared_auth.MixinAuthService.getEmailAddress}
  @override
  Future<String?> getEmailAddress() async => _brokerUser?.email;

  /// Get the user the broker named at the last login, with the names it gave; null while nobody
  /// is signed in.
  ///
  /// A session restored from the tokens of a previous run only knows what the ThingsBoard token
  /// names: the ids and the email address, not the names.
  Future<BrokerUser?> getBrokerUser() async => _brokerUser;

  /// End the Keycloak session; the provider forgets the Keycloak tokens whatever Keycloak answers.
  ///
  /// An error is logged and not rethrown: the caller is signing the user out, and nothing it could
  /// do with the error would keep the user signed in.
  Future<void> _endKeycloakSession() async {
    try {
      final isSessionEnded = await _provider.signOut();
      if (!isSessionEnded) {
        _logsHelper.w("Keycloak didn't end its session; the tokens are forgotten all the same");
      }
    } catch (error) {
      _logsHelper.w("An error occurred when ending the Keycloak session: $error");
    }
  }

  /// Answer the library the provider speaks OAuth 2.0 with.
  ///
  /// A Keycloak configuration which is served over plain http is a local development stack, and
  /// the native library refuses it unless it is told to allow the insecure connections; therefore,
  /// [_appAuth] is wrapped in an [InsecureDevAppAuth] for that case only. A realm served over
  /// https, and a configuration which can't be read at all, are handed the library untouched.
  FlutterAppAuth _resolveAppAuth() {
    final conf = _keycloakConfLoader();
    if (conf != null && InsecureConnectionsUtility.shouldAllowInsecureAppAuthConnections(conf)) {
      _logsHelper.w(
        "The Keycloak configuration names a plain http endpoint: the insecure "
        "connections are allowed, which is meant for a local development stack only and must "
        "never happen against a https realm",
      );

      return InsecureDevAppAuth(_appAuth);
    }

    return _appAuth;
  }

  /// Ask the broker to erase the account, without the protection of the mutex.
  ///
  /// Return [BrokerAuthError.success] when the account is gone, or the error which stopped the
  /// deletion.
  Future<BrokerAuthError> _unsafeDeleteAccount() async {
    final kcTokenResult = await _validKeycloakAccessToken();
    final kcAccessToken = kcTokenResult.value;
    if (kcAccessToken == null) {
      _logsHelper.w("No valid Keycloak session in hand, the account can't be deleted");
      return BrokerAuthError.invalidToken;
    }

    return _brokerClient.deleteAccount(kcAccessToken);
  }

  /// Run the sign in flow without the protection of the mutex.
  Future<AuthSignInResult> _unsafeRedirectToExternalUserSignIn(
    Map<String, String>? additionalParameters,
  ) async {
    final providerResult = await _provider.redirectToExternalUserSignIn(
      additionalParameters: additionalParameters,
    );
    if (providerResult.status != AuthSignInStatus.done) {
      // A cancellation and an error of the provider are answered as they are.
      return providerResult;
    }

    final kcTokenResult = await _validKeycloakAccessToken();
    final kcAccessToken = kcTokenResult.value;
    if (kcAccessToken == null) {
      _logsHelper.e("The Keycloak sign in succeeded but answered no valid access token");
      return const AuthSignInResult(status: AuthSignInStatus.genericError);
    }

    final loginResult = await _brokerClient.login(kcAccessToken);
    final response = loginResult.value;
    if (loginResult.isError || response == null) {
      _logsHelper.w("The broker login failed during the sign in: ${loginResult.status}");
      // The Keycloak session is ended: otherwise the browser would sign the user in silently
      // at the next attempt, and the broker would refuse the very same account again
      await _endKeycloakSession();
      return AuthSignInResult(
        status: (loginResult.status == BrokerAuthError.network)
            ? AuthSignInStatus.networkError
            : AuthSignInStatus.genericError,
        extra: loginResult,
      );
    }

    await _applyBrokerSuccess(response);
    _setAuthStatus(AuthStatus.signedIn);
    return AuthSignInResult(status: AuthSignInStatus.done, extra: response.user);
  }

  /// Get valid ThingsBoard tokens without the protection of the mutex, climbing the four steps of
  /// the refresh ladder.
  ///
  /// The value is null, with a success, when the session is over. The status is an error when a
  /// step failed for a reason which may not last: ThingsBoard couldn't be reached, or the Keycloak
  /// provider failed or the broker answered a failure which can be retried.
  Future<ResultWithBoolStatus<AuthTokens>> _unsafeGetTokens() async {
    // 1. A ThingsBoard access token which is still valid is answered as it is.
    final current = _tbTokens;
    if (current != null && (current.accessToken?.isValid() ?? false)) {
      return ResultWithBoolStatus(status: BoolResultStatus.success, value: current);
    }

    // 2. The refresh is asked of ThingsBoard itself, with the ThingsBoard refresh token.
    final tbRefreshToken = current?.refreshToken;
    if (tbRefreshToken != null && tbRefreshToken.isValid()) {
      final response = await _tbTokenRefresher(tbRefreshToken.raw);
      final refreshed = response.value;
      if (refreshed != null && (refreshed.accessToken?.isValid() ?? false)) {
        _tbTokens = refreshed;
        await _storageService?.storeTokens(tokens: refreshed);
        _setAuthStatus(AuthStatus.signedIn);
        return ResultWithBoolStatus(status: BoolResultStatus.success, value: refreshed);
      }

      if (response.status != RequestStatus.loginError) {
        // ThingsBoard couldn't be reached, the network is likely down: the session isn't over,
        // and the next call will try again.
        // The Keycloak step below still reads a network error as an expired session; it is only
        // reached once the ThingsBoard refresh token expired or was refused.
        _logsHelper.w("The ThingsBoard refresh failed (${response.status}), the session is kept");
        return const ResultWithBoolStatus(status: BoolResultStatus.error);
      }

      _logsHelper.i("ThingsBoard refused the refresh token, falling back to the Keycloak one");
    }

    // 3. The Keycloak token is refreshed, and the broker is called again: it holds no state, so
    //    the call is the very same one the sign in made.
    var failureMayNotLast = false;
    final kcResult = await _validKeycloakAccessToken();
    final kcAccessToken = kcResult.value;
    if (kcResult.isError) {
      failureMayNotLast = true;
    } else if (kcAccessToken != null) {
      final loginResult = await _brokerClient.login(kcAccessToken);
      final response = loginResult.value;
      if (loginResult.isSuccess && response != null) {
        final tokens = await _applyBrokerSuccess(response);
        _setAuthStatus(AuthStatus.signedIn);
        return ResultWithBoolStatus(status: BoolResultStatus.success, value: tokens);
      }

      _logsHelper.w("The broker login failed after the Keycloak refresh: ${loginResult.status}");
      failureMayNotLast = loginResult.status.canBeRetried;
    }

    // 4. Nothing is left to refresh with, the session has expired.
    _setAuthStatus(AuthStatus.sessionExpired);

    return ResultWithBoolStatus(
      status: failureMayNotLast ? BoolResultStatus.error : BoolResultStatus.success,
    );
  }

  /// Get the raw Keycloak access token of the provider, refreshed when it needed to be.
  ///
  /// The value is null, with a success, when the Keycloak session is gone. The status is an error
  /// when the provider failed to answer.
  Future<ResultWithBoolStatus<String>> _validKeycloakAccessToken() async {
    final kcResult = await _provider.getTokens();
    if (kcResult.isError) {
      _logsHelper.w("The Keycloak provider failed to answer its tokens");
      return const ResultWithBoolStatus(status: BoolResultStatus.error);
    }

    final accessToken = kcResult.value?.accessToken;
    final validToken = (accessToken != null && accessToken.isValid()) ? accessToken.raw : null;

    return ResultWithBoolStatus(status: BoolResultStatus.success, value: validToken);
  }

  /// Build the [AuthTokens] out of a [response] of the broker, keep them and remember the user.
  Future<AuthTokens> _applyBrokerSuccess(BrokerLoginResponse response) async {
    // A token which isn't a JWT carries no expiry of its own: both are given the lifetime the
    // broker answered, so that none of them lives forever. A refresh token which expires early
    // only costs a new broker login, the third step of the ladder.
    final fallbackExpiration = DateTime.now().toUtc().add(Duration(seconds: response.expiresIn));
    final accessToken =
        AuthToken.fromJwtToken(response.tbToken) ??
        AuthToken(raw: response.tbToken, expiration: fallbackExpiration);
    final refreshToken =
        AuthToken.fromJwtToken(response.tbRefreshToken) ??
        AuthToken(raw: response.tbRefreshToken, expiration: fallbackExpiration);

    final tokens = AuthTokens(accessToken: accessToken, refreshToken: refreshToken);
    _tbTokens = tokens;
    _brokerUser = response.user;
    await _storageService?.storeTokens(tokens: tokens);

    return tokens;
  }

  /// Say whether the ThingsBoard tokens held in memory are usable, which one valid token of the
  /// two is enough for.
  bool _hasUsableTbTokens() {
    final tokens = _tbTokens;
    if (tokens == null) {
      return false;
    }

    return (tokens.accessToken?.isValid() ?? false) || (tokens.refreshToken?.isValid() ?? false);
  }

  /// Set the [AuthStatus] and tell the stream when it changed.
  void _setAuthStatus(AuthStatus value) {
    if (value == authStatus) {
      // Nothing to do
      return;
    }

    _logsHelper.d("New auth value: $value");
    _authStatusKeeper.value = value;
  }

  /// {@macro act_foundation.MixinWithLifeCycleDispose.disposeLifeCycle}
  @override
  Future<void> disposeLifeCycle() async {
    await _provider.disposeLifeCycle();
    if (_brokerClientInitialized) {
      await _brokerClient.disposeLifeCycle();
    }
    await _authStatusKeeper.disposeLifeCycle();

    return super.disposeLifeCycle();
  }
}
