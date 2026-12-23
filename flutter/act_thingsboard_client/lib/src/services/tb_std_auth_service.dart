// SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_dart_value_keeper/act_dart_value_keeper.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_http_client_manager/act_http_client_manager.dart';
import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_shared_auth/act_shared_auth.dart';
import 'package:act_thingsboard_client/src/managers/tb_no_auth_server_req_manager.dart';
import 'package:mutex/mutex.dart';
import 'package:thingsboard_client/thingsboard_client.dart';

/// This is the service used to authenticate the user with the standard Thingsboard authentications
class TbStdAuthService extends AbsWithLifeCycle with MixinAuthService {
  /// This is the log category linked to the auth service
  static const _loggerCategory = "tbAuth";

  /// The current authentication status, and the stream of its changes
  final ValueKeeperWithStream<AuthStatus> _authStatusKeeper;

  /// This is the [TbNoAuthServerReqManager] used to request the server
  late final TbNoAuthServerReqManager _noAuthReqManager;

  /// The mutex is used to prevent to authenticate the server in parallel
  final Mutex _mutex;

  /// The logger the service creates its own logger from, null when it has no parent
  final LogsHelper? _parentLogsHelper;

  /// This is the logs helper
  ///
  /// It is a sub logger of the parent logger given to the constructor, or a logger on its own when
  /// there is no parent logger. It is created in [initLifeCycle].
  late final LogsHelper _logsHelper;

  /// The service used to store the authentication info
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

  /// Class constructor
  ///
  /// `parentLogsHelper` is the logger the service creates its own logger from, usually the one of
  /// the auth manager which owns it. When it's null, the service logs with a logger which hasn't
  /// any parent.
  TbStdAuthService({this._parentLogsHelper})
    : _authStatusKeeper = ValueKeeperWithStream(value: AuthStatus.signedOut),
      _mutex = Mutex();

  /// Init the service
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    _logsHelper =
        _parentLogsHelper?.createSubLogger(subCategory: _loggerCategory) ??
        LogsHelper(category: _loggerCategory);

    _noAuthReqManager = globalGetIt().get<TbNoAuthServerReqManager>();

    if (_storageService == null) {
      // Nothing more to do
      return;
    }

    await _unSafeGetTokens(initTokensLoading: _storageService!.loadTokens);
  }

  /// {@macro act_shared_auth.MixinAuthService.setStorageService}
  @override
  Future<void> setStorageService(MixinAuthStorageService? storageService) async =>
      _storageService = storageService;

  /// {@macro act_shared_auth.MixinAuthService.signInUser}
  @override
  Future<AuthSignInResult> signInUser({required String username, required String password}) =>
      _mutex.protect(() async => _unSafeSignInUser(username: username, password: password));

  /// {@macro act_shared_auth.MixinAuthService.signOut}
  ///
  /// Answers false when the tokens or the user ids couldn't be cleared from the storage. A logout
  /// request which failed is only logged.
  @override
  Future<bool> signOut() => _mutex.protect(() async {
    final logoutResult = await _noAuthReqManager.request((tbClient) async => tbClient.logout());
    if (logoutResult.isError) {
      _logsHelper.w(
        "The logout request to Thingsboard failed (${logoutResult.status}), we only sign out "
        "locally",
      );
    }

    var isStorageCleared = true;
    final storageService = _storageService;
    if (storageService != null) {
      // The client clears its tokens when it logs out, but it doesn't tell when it couldn't
      isStorageCleared = await storageService.clearTokens();

      final isUserIdsStorageSupported = await storageService.isUserIdsStorageSupported();
      if (isUserIdsStorageSupported) {
        final areUserIdsCleared = await storageService.clearUserIds();
        isStorageCleared = isStorageCleared && areUserIdsCleared;
      }
    }

    _setAuthStatus(AuthStatus.signedOut);

    return isStorageCleared;
  });

  /// {@macro act_shared_auth.MixinAuthService.isUserSigned}
  @override
  Future<bool> isUserSigned() => _mutex.protect(() async => authStatus == AuthStatus.signedIn);

  /// {@macro act_shared_auth.MixinAuthService.getTokens}
  @override
  Future<ResultWithBoolStatus<AuthTokens>> getTokens() => _mutex.protect(
    () async => _unSafeGetTokens(initTokensLoading: _noAuthReqManager.readTokensFromClient),
  );

  /// This method is useful to update, if needed, the [AuthStatus] by calling [_setAuthStatus].
  ///
  /// It wraps a [request] and tests the result of request with method [testResult] to know if we
  /// need to call [_setAuthStatus] method.
  ///
  /// If [testResult] method returns null, it means that we have nothing to set.
  ///
  /// Return what the [request] method has returned
  Future<T> _wrapSetAuthUser<T>(
    Future<T> Function() request, {
    required AuthStatus? Function(T result) testResult,
  }) async {
    final result = await request();
    final authStatus = testResult(result);

    if (authStatus != null) {
      _setAuthStatus(authStatus);
    }

    return result;
  }

  /// {@macro act_shared_auth.MixinAuthService.signInUser}
  ///
  /// Sign in the user without the mutex protection
  Future<AuthSignInResult> _unSafeSignInUser({
    required String username,
    required String password,
  }) => _wrapSetAuthUser(
    () async {
      final loginResponse = await _noAuthReqManager.request(
        (tbClient) async => tbClient.login(LoginRequest(username, password)),
      );

      if (loginResponse.status != RequestStatus.ok) {
        _logsHelper.w(
          "A problem occurred when tried to sign in the user thanks to the identifiers "
          "given",
        );
        return AuthSignInResult(status: loginResponse.status.signInStatus);
      }

      final isStorageSupported = await _storageService?.isUserIdsStorageSupported();
      if (isStorageSupported ?? false) {
        await _storageService?.storeUserIds(username: username, password: password);
      }

      return const AuthSignInResult(status: AuthSignInStatus.done);
    },
    testResult: (result) {
      if (result.status == AuthSignInStatus.done) {
        return AuthStatus.signedIn;
      }

      if (result.status == AuthSignInStatus.sessionExpired) {
        return AuthStatus.sessionExpired;
      }

      return null;
    },
  );

  /// {@macro act_shared_auth.MixinAuthService.getTokens}
  ///
  /// Get the tokens without the mutex protection.
  ///
  /// The value is null (with a success) when there is nothing to log the user from (no tokens and
  /// no user ids). The status is an error when the user could not be logged from what we have (the
  /// refresh of the tokens or the sign in failed) or when the client doesn't hold the tokens after
  /// a successful login.
  ///
  /// [initTokensLoading] is used to get the tokens from memory at start
  Future<ResultWithBoolStatus<AuthTokens>> _unSafeGetTokens({
    required FutureOr<AuthTokens?> Function() initTokensLoading,
  }) => _wrapSetAuthUser(
    () async {
      final tokensOutcome = await _tryToLogInFromTokens(loadTokens: initTokensLoading);
      if (tokensOutcome == _LogInOutcome.loggedIn) {
        final tokens = _noAuthReqManager.readTokensFromClient();
        if (tokens == null) {
          _logsHelper.e(
            "We try to log in from tokens, it succeeds but there is no value stored in "
            "tb client (which can't happen)",
          );
          return const ResultWithBoolStatus(status: BoolResultStatus.error);
        }

        _setAuthStatus(AuthStatus.signedIn);
        return ResultWithBoolStatus(status: BoolResultStatus.success, value: tokens);
      }

      // What the tokens tell when nothing can log the user from the user ids
      final noUserResult = ResultWithBoolStatus<AuthTokens>(
        status: tokensOutcome == _LogInOutcome.failed
            ? BoolResultStatus.error
            : BoolResultStatus.success,
      );

      final storageService = _storageService;
      if (storageService == null) {
        // The storage service doesn't exist
        return noUserResult;
      }

      final isStorageSupported = await storageService.isUserIdsStorageSupported();
      if (!isStorageSupported) {
        // We don't support the user ids storage
        return noUserResult;
      }

      final idsOutcome = await _tryToLogInFromUsersInMemory(storageService: storageService);
      if (idsOutcome == _LogInOutcome.failed) {
        return const ResultWithBoolStatus(status: BoolResultStatus.error);
      }

      if (idsOutcome == _LogInOutcome.noCredentials) {
        // There are no ids in memory
        return noUserResult;
      }

      final tokens = _noAuthReqManager.readTokensFromClient();
      if (tokens == null) {
        _logsHelper.e(
          "We try to log in from user ids, it succeeds but there is no value stored in "
          "tb client (which can't happen)",
        );
        return const ResultWithBoolStatus(status: BoolResultStatus.error);
      }

      return ResultWithBoolStatus(status: BoolResultStatus.success, value: tokens);
    },
    testResult: (result) {
      if (result.isError) {
        // The server may only be unreachable for a while: nothing tells that the session expired
        return null;
      }

      return result.value != null ? AuthStatus.signedIn : AuthStatus.sessionExpired;
    },
  );

  /// To call in order to the set the [AuthStatus] and send an event to the [AuthStatus] stream
  void _setAuthStatus(AuthStatus value) {
    if (value == authStatus) {
      // Nothing to do
      return;
    }

    _logsHelper.d("New auth value: $value");
    _authStatusKeeper.value = value;
  }

  /// Try to sign in the user from the tokens returned by [loadTokens] method
  ///
  /// Return [_LogInOutcome.loggedIn] if the tokens can be used, [_LogInOutcome.noCredentials] if
  /// there is no valid tokens to use (or if Thingsboard refuses the refresh token) and
  /// [_LogInOutcome.failed] if the refresh of the tokens failed
  Future<_LogInOutcome> _tryToLogInFromTokens({
    required FutureOr<AuthTokens?> Function() loadTokens,
  }) async {
    final tokens = await loadTokens();
    if (tokens == null) {
      // We can't log the user, there is no tokens to use
      return _LogInOutcome.noCredentials;
    }

    String? validToken;
    String? validRefreshToken;
    if (tokens.accessToken != null && tokens.accessToken!.isValid()) {
      validToken = tokens.accessToken!.raw;
    }

    if (tokens.refreshToken != null && tokens.refreshToken!.isValid()) {
      validRefreshToken = tokens.refreshToken!.raw;
    }

    if (validToken == null && validRefreshToken == null) {
      // The tokens are not valid, nothing to do
      return _LogInOutcome.noCredentials;
    }

    if (validToken != null) {
      // The token is valid no need to test refresh token
      return _LogInOutcome.loggedIn;
    }

    // If we are here the refresh token can't be null
    final refreshResult = await _refreshToken(tokens.refreshToken!);

    // The token refreshing also update the stored Thingsboard tokens
    if (refreshResult.value != null) {
      return _LogInOutcome.loggedIn;
    }

    // When Thingsboard refuses the refresh token, the tokens can't be used, but it is not a failure
    return refreshResult.status == RequestStatus.loginError
        ? _LogInOutcome.noCredentials
        : _LogInOutcome.failed;
  }

  /// Try to sign in the user from the user ids stored in memory
  ///
  /// Return [_LogInOutcome.loggedIn] if the user is signed in, [_LogInOutcome.noCredentials] if
  /// there are no user ids in memory (or if Thingsboard refuses them) and
  /// [_LogInOutcome.failed] if the sign in failed
  ///
  /// The user ids are cleared from memory only when Thingsboard refuses them
  Future<_LogInOutcome> _tryToLogInFromUsersInMemory({
    required MixinAuthStorageService storageService,
  }) async {
    final isStorageSupported = await storageService.isUserIdsStorageSupported();
    if (!isStorageSupported) {
      // We don't support the user ids storage, we can't sign in from memory
      return _LogInOutcome.noCredentials;
    }

    final userIds = await storageService.loadUserIds();
    if (userIds == null) {
      // No user ids in memory
      return _LogInOutcome.noCredentials;
    }

    final signInResult = await _unSafeSignInUser(
      username: userIds.username,
      password: userIds.password,
    );
    if (signInResult.status != AuthSignInStatus.done) {
      if (signInResult.status != AuthSignInStatus.sessionExpired) {
        // The server may not have been reached: the user ids may still be right, we keep them
        return _LogInOutcome.failed;
      }

      // Thingsboard refuses the user ids, they can't be used anymore: we clear the storage. The
      // user can't be signed in, but it is not a failure
      await storageService.clearUserIds();
      return _LogInOutcome.noCredentials;
    }

    return _LogInOutcome.loggedIn;
  }

  /// This method is called to refresh a token thanks to the given [refreshToken]
  ///
  /// The value of the result is the refreshed tokens, or null if a problem occurred
  Future<ResultWithStatus<RequestStatus, AuthTokens>> _refreshToken(AuthToken refreshToken) async {
    final result = await _noAuthReqManager.refreshTokens(refreshToken.raw);
    if (result.value == null) {
      _logsHelper.w("A problem occurred when tried to refresh the tb token");
    }

    return result;
  }

  /// {@macro act_foundation.MixinWithLifeCycleDispose.disposeLifeCycle}
  @override
  Future<void> disposeLifeCycle() async {
    await _authStatusKeeper.disposeLifeCycle();

    await super.disposeLifeCycle();
  }
}

/// This is the outcome of an attempt to log the user in
enum _LogInOutcome {
  /// The user is logged in
  loggedIn,

  /// There is nothing to log the user from (no tokens, no user ids)
  noCredentials,

  /// The attempt failed (the refresh of the tokens or the sign in)
  failed,
}
