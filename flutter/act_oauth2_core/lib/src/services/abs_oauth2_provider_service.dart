// SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_dart_value_keeper/act_dart_value_keeper.dart';
import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_oauth2_core/act_oauth2_core.dart';
import 'package:act_shared_auth/act_shared_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_appauth/flutter_appauth.dart';
import 'package:mutex/mutex.dart';

/// This is an abstract class to define an OAuth2 provider service to use for authentication
abstract class AbsOAuth2ProviderService extends AbsWithLifeCycle with MixinAuthService {
  /// This is the separator used in the redirect scheme for separating the app part and OAuth suffix
  static const redirectUrlSeparator = ":/";

  /// This is the suffix to use in the redirection url
  static const redirectUrlSuffix = "${redirectUrlSeparator}oauthredirect";

  /// This is the [FlutterAppAuth] to use for this OAuth2 provider
  late final FlutterAppAuth _appAuth;

  /// This is the default OAuth2 config linked to the provider
  late final DefaultOAuth2Conf _conf;

  /// This is the logs helper linked to the provider
  ///
  /// It is a sub logger of [_parentLogsHelper], created in [initLifeCycle].
  late final LogsHelper _logsHelper;

  /// The logger the provider creates its own logger from, given to [initProvider]
  late final LogsHelper _parentLogsHelper;

  /// This is the logs category to use with the provider
  final String _logsCategory;

  /// The current [AuthStatus], and the stream of its changes
  final ValueKeeperWithStream<AuthStatus> _authStatusKeeper;

  /// The mutex is used to prevent multiple token getting at the same time
  final Mutex _mutex;

  /// The URL the provider sends the user back to after a sign in, when the application names it
  final String? _redirectUrl;

  /// The URL the provider sends the user back to after a sign out, when the application names it
  final String? _postLogoutRedirectUrl;

  /// Contains the current auth tokens
  AuthTokens _authTokens;

  /// This represents the storage service linked to the auth service
  MixinAuthStorageService? _storageService;

  /// {@macro act_shared_auth.MixinAuthService.storageService}
  @override
  MixinAuthStorageService? get storageService => _storageService;

  /// {@macro act_shared_auth.MixinAuthService.authStatus}
  @override
  AuthStatus get authStatus => _authStatusKeeper.value;

  /// {@macro act_shared_auth.MixinAuthService.authStatusStream}
  @override
  Stream<AuthStatus> get authStatusStream => _authStatusKeeper.valueStream;

  /// Getter of the flutter app auth service
  @protected
  FlutterAppAuth get appAuth => _appAuth;

  /// Getter of the logs helper
  @protected
  LogsHelper get logsHelper => _logsHelper;

  /// The browser the provider pages are opened in, as [DefaultOAuth2Conf.ephemeralSession] asks
  ExternalUserAgent get _externalUserAgent => _conf.ephemeralSession
      ? ExternalUserAgent.ephemeralAsWebAuthenticationSession
      : ExternalUserAgent.asWebAuthenticationSession;

  /// Class constructor
  ///
  /// [_redirectUrl] and [_postLogoutRedirectUrl] are the URLs the provider sends the user back to.
  /// When the application names none, they are built on the scheme of the configuration; a
  /// provider which checks them against the URLs it was registered with needs them named, and the
  /// one of the sign out then defaults to [_redirectUrl].
  AbsOAuth2ProviderService({
    required this._logsCategory,
    this._redirectUrl,
    this._postLogoutRedirectUrl,
  }) : _authStatusKeeper = ValueKeeperWithStream(value: AuthStatus.signedOut),
       _authTokens = const AuthTokens(),
       _mutex = Mutex();

  /// Initialize the provider.
  ///
  /// This method already calls [initLifeCycle]; therefore, don't call [initLifeCycle] but this
  /// method.
  Future<void> initProvider({
    required LogsHelper parentLogsHelper,
    required FlutterAppAuth appAuth,
  }) async {
    _parentLogsHelper = parentLogsHelper;
    _appAuth = appAuth;

    return initLifeCycle();
  }

  /// Init the service
  ///
  /// DON'T CALL THIS METHOD, CALL [initProvider] INSTEAD
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    _logsHelper = _parentLogsHelper.createSubLogger(subCategory: _logsCategory);

    _conf = await getDefaultOAuth2Conf();

    final isSigned = await isUserSigned();
    if (isSigned) {
      _authStatusKeeper.value = AuthStatus.signedIn;
    }
  }

  /// {@macro act_shared_auth.MixinAuthService.setStorageService}
  @override
  Future<void> setStorageService(MixinAuthStorageService? storageService) async {
    if (storageService == _storageService) {
      // Nothing to do
      return;
    }

    _storageService = storageService;

    if (storageService == null) {
      // Nothing more to do
      return;
    }

    await _loadAndSetTokensFromMemoryIfRelevant(storageService);
  }

  /// {@macro act_shared_auth.MixinAuthService.signInUser}
  @override
  Future<AuthSignInResult> signInUser({required String username, required String password}) async =>
      crashUnimplemented("signInUser");

  /// {@macro act_shared_auth.MixinAuthService.redirectToExternalUserSignIn}
  ///
  /// [additionalParameters] are added to the authorization request as they are, for what the
  /// provider reads there and the service does not know of: the `max_age` of OpenID Connect, for
  /// an application which needs a recent sign-in before an operation, is one.
  @override
  Future<AuthSignInResult> redirectToExternalUserSignIn({
    Map<String, String>? additionalParameters,
  }) => _mutex.protect(() async {
    final redirectUrl = await buildRedirectUrl();
    AuthSignInStatus? errorStatus;
    AuthorizationTokenResponse? response;
    try {
      response = await appAuth.authorizeAndExchangeCode(
        AuthorizationTokenRequest(
          _conf.clientId,
          redirectUrl,
          issuer: _conf.issuer,
          discoveryUrl: _conf.discoveryUrl,
          serviceConfiguration: _conf.providerUrlConf?.toServiceConf(),
          scopes: _conf.scopes,
          additionalParameters: additionalParameters,
          externalUserAgent: _externalUserAgent,
        ),
      );
    } on FlutterAppAuthUserCancelledException catch (_) {
      // Handle user cancellation
      errorStatus = AuthSignInStatus.sessionExpired;
      logsHelper.i("User has cancelled the OAuth2 authentication");
    } catch (error) {
      errorStatus = AuthSignInStatus.genericError;
      logsHelper.e("An error occurred when tried to sign in the user: $error");
    }

    if (errorStatus != null) {
      return AuthSignInResult(status: errorStatus);
    }

    final isTokenResponseParsed = await _parseTokenResponseAndRefreshTokenIfNeeded(response!);
    if (!isTokenResponseParsed) {
      return const AuthSignInResult(status: AuthSignInStatus.genericError);
    }

    setAuthStatus(AuthStatus.signedIn);
    return AuthSignInResult(status: AuthSignInStatus.done, extra: _authTokens);
  });

  /// {@macro act_shared_auth.MixinAuthService.signOut}
  ///
  /// The tokens are forgotten and the user is signed out whatever the provider answers: a session
  /// which couldn't be ended at the provider, because the page of the browser was closed or the
  /// network is down, must not leave tokens behind, otherwise the next call would sign the user in
  /// again without asking.
  ///
  /// Answers false when the provider didn't end its session, which may then still be open there, or
  /// when the storage couldn't clear the tokens, which can then sign the user in at the next start.
  @override
  Future<bool> signOut() => _mutex.protect(() async {
    final redirectUrl = await buildPostLogoutRedirectUrl();
    var result = false;
    try {
      await appAuth.endSession(
        EndSessionRequest(
          idTokenHint: _authTokens.idToken,
          postLogoutRedirectUrl: redirectUrl,
          issuer: _conf.issuer,
          discoveryUrl: _conf.discoveryUrl,
          serviceConfiguration: _conf.providerUrlConf?.toServiceConf(),
          externalUserAgent: _externalUserAgent,
        ),
      );
      result = true;
    } catch (error) {
      logsHelper.e("An error occurred when tried to end the session at the provider: $error");
    }

    // Clean the auth info, whatever the provider answered
    final areTokensCleared = await _setOAuthTokens(null);

    setAuthStatus(AuthStatus.signedOut);

    return result && areTokensCleared;
  });

  /// {@macro act_shared_auth.MixinAuthService.isUserSigned}
  @override
  Future<bool> isUserSigned() => _mutex.protect(() async {
    final isUserSigned =
        (_authTokens.accessToken?.isValid() ?? false) ||
        (_authTokens.refreshToken?.isValid() ?? false);
    if (!isUserSigned) {
      // If the token and the refresh token are expired, we consider that we are signed out
      setAuthStatus(AuthStatus.signedOut);
    }

    return isUserSigned;
  });

  /// {@macro act_shared_auth.MixinAuthService.getTokens}
  ///
  /// The value is `null`, with a success, when there is no valid access token and no valid refresh
  /// token: the user is signed out. The status is an error when the provider failed to refresh the
  /// tokens.
  ///
  /// When [forceRefresh] is true, fresh tokens are asked to the provider even if the access token
  /// is still valid: an application asks it when the account changed on the provider side and the
  /// claims of the token in hand are known to be behind, the acceptance of the terms for instance.
  @override
  Future<ResultWithBoolStatus<AuthTokens>> getTokens({bool forceRefresh = false}) =>
      _mutex.protect(() async {
        if (!forceRefresh && (_authTokens.accessToken?.isValid() ?? false)) {
          return ResultWithBoolStatus(status: BoolResultStatus.success, value: _authTokens);
        }

        final refreshToken = _authTokens.refreshToken;
        if (refreshToken == null || !refreshToken.isValid()) {
          // There is no valid access and refresh token
          return const ResultWithBoolStatus(status: BoolResultStatus.success);
        }

        final isRefreshed = await _getTokenFromRefresh(refreshToken: refreshToken.raw);
        if (!isRefreshed) {
          return const ResultWithBoolStatus(status: BoolResultStatus.error);
        }

        return ResultWithBoolStatus(status: BoolResultStatus.success, value: _authTokens);
      });

  /// {@template act_oauth2_google.AbsOAuth2ProviderService.getDefaultOAuth2Conf}
  /// Get the OAuth2 configuration to use with this provider
  /// {@endtemplate}
  @protected
  Future<DefaultOAuth2Conf> getDefaultOAuth2Conf();

  /// To call in order to the set the [AuthStatus] and send an event to the [AuthStatus] stream
  @protected
  void setAuthStatus(AuthStatus value) {
    if (value == authStatus) {
      // Nothing to do
      return;
    }

    _logsHelper.d("New auth value: $value");
    _authStatusKeeper.value = value;
  }

  /// Build the URL used by the provider to redirect to the app after a sign in
  @protected
  Future<String> buildRedirectUrl() async =>
      _redirectUrl ?? "${_conf.appAuthRedirectScheme}$redirectUrlSuffix";

  /// Build the URL used by the provider to redirect to the app after a sign out
  @protected
  Future<String> buildPostLogoutRedirectUrl() async =>
      _postLogoutRedirectUrl ??
      _redirectUrl ??
      "${_conf.appAuthRedirectScheme}$redirectUrlSeparator";

  /// The method loads the token from memory and set the local [_authTokens].
  ///
  /// Because the storage service can be set in the service life (and not only at start), the
  /// method also checks if the [_authTokens] aren't null and in that case, it will erase the
  /// tokens in memory (to avoid to have wrong tokens stored in memory).
  Future<void> _loadAndSetTokensFromMemoryIfRelevant(MixinAuthStorageService storageService) async {
    final tokensFromMemory = await storageService.loadTokens();
    if (tokensFromMemory == null ||
        (tokensFromMemory.accessToken == null && tokensFromMemory.refreshToken == null)) {
      // Nothing to set
      return;
    }

    if (tokensFromMemory != _authTokens &&
        (_authTokens.accessToken != null || _authTokens.refreshToken != null)) {
      // We already have information in the app memory, we don't want to erase them with those which
      // are stored in cold memory.
      // But we also want to store the current one; therefore, we erase the cold memory with the
      // current.
      await storageService.storeTokens(tokens: _authTokens);
      return;
    }

    _authTokens = tokensFromMemory;
  }

  /// Set the OAuth2 tokens
  ///
  /// If [newTokens] is null, we also clear the memory
  ///
  /// Return false when the storage couldn't store or clear the tokens.
  Future<bool> _setOAuthTokens(AuthTokens? newTokens) async {
    if (_authTokens == newTokens) {
      // Nothing to do
      return true;
    }

    final storageService = _storageService;

    if (newTokens == null) {
      _authTokens = const AuthTokens();
      if (storageService == null) {
        return true;
      }

      return storageService.clearTokens();
    }

    _authTokens = newTokens;
    if (storageService == null) {
      return true;
    }

    return storageService.storeTokens(tokens: newTokens);
  }

  /// Get the token from the provider thanks to the given [refreshToken].
  ///
  /// The method sets the token got to the [_authTokens] member.
  ///
  /// Return true if no problem occurred.
  Future<bool> _getTokenFromRefresh({required String refreshToken}) async {
    final response = await _getTokenResponseFromRefresh(refreshToken: refreshToken);
    if (response == null) {
      return false;
    }

    return _parseTokenResponse(response);
  }

  /// Get the token response from the provider thanks to the given [refreshToken]
  ///
  /// Return null if a problem occurred.
  Future<TokenResponse?> _getTokenResponseFromRefresh({required String refreshToken}) async {
    final redirectUrl = await buildRedirectUrl();
    TokenResponse? response;
    try {
      response = await appAuth.token(
        TokenRequest(
          _conf.clientId,
          redirectUrl,
          issuer: _conf.issuer,
          discoveryUrl: _conf.discoveryUrl,
          serviceConfiguration: _conf.providerUrlConf?.toServiceConf(),
          refreshToken: refreshToken,
          scopes: _conf.scopes,
        ),
      );
    } catch (error) {
      logsHelper.e("An error occurred when tried to get a token from the refresh token: $error");
    }

    return response;
  }

  /// Parse the [response] and ask a token thanks to the refresh token, if needed. Also sets the
  /// token to the [_authTokens] member.
  ///
  /// Return true if no problem occurred.
  Future<bool> _parseTokenResponseAndRefreshTokenIfNeeded(TokenResponse response) async {
    TokenResponse? tmpResponse = response;
    if (response.accessToken == null && response.refreshToken != null) {
      logsHelper.d(
        "We receive a refresh token and no access token. We use the refresh token to "
        "get the access",
      );

      tmpResponse = await _getTokenResponseFromRefresh(refreshToken: response.refreshToken!);
      if (tmpResponse == null) {
        return false;
      }
    }

    return _parseTokenResponse(tmpResponse);
  }

  /// Parse the [response] and sets the token to the [_authTokens] member.
  ///
  /// Return true if no problem occurred.
  Future<bool> _parseTokenResponse(TokenResponse response) async {
    if (response.accessToken == null) {
      logsHelper.e("The access token is null, we can't parse the token response");
      return false;
    }

    final newTokens = _authTokens.copyWith(
      accessToken: AuthToken(
        raw: response.accessToken!,
        expiration: response.accessTokenExpirationDateTime,
      ),
      refreshToken: (response.refreshToken != null) ? AuthToken(raw: response.refreshToken!) : null,
      idToken: response.idToken,
    );
    await _setOAuthTokens(newTokens);

    return true;
  }

  /// {@macro act_foundation.MixinWithLifeCycleDispose.disposeLifeCycle}
  @override
  Future<void> disposeLifeCycle() async {
    await _authStatusKeeper.disposeLifeCycle();
    return super.disposeLifeCycle();
  }
}
