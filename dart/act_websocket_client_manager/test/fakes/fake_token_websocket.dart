// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_shared_auth/act_shared_auth.dart';
import 'package:act_websocket_client_manager/act_websocket_client_manager.dart';

import 'fake_websocket.dart';

/// The authentication service of an application, which answers with the tokens the test decided.
class FakeAuthService with MixinAuthService {
  /// The tokens the service answers with, or null when no user is signed in.
  AuthTokens? tokens;

  /// Whether the service fails to answer when it is asked for the tokens.
  bool providerFails;

  /// {@macro act_shared_auth.MixinAuthService.authStatus}
  @override
  AuthStatus get authStatus => tokens == null ? AuthStatus.signedOut : AuthStatus.signedIn;

  /// {@macro act_shared_auth.MixinAuthService.authStatusStream}
  @override
  Stream<AuthStatus> get authStatusStream => const Stream.empty();

  /// Class constructor
  FakeAuthService({this.tokens, this.providerFails = false});

  /// {@macro act_shared_auth.MixinAuthService.signInUser}
  @override
  Future<AuthSignInResult> signInUser({required String username, required String password}) async =>
      const AuthSignInResult(status: AuthSignInStatus.done);

  /// {@macro act_shared_auth.MixinAuthService.signOut}
  @override
  Future<bool> signOut() async => true;

  /// {@macro act_shared_auth.MixinAuthService.isUserSigned}
  @override
  Future<bool> isUserSigned() async => tokens != null;

  /// {@macro act_shared_auth.MixinAuthService.getTokens}
  @override
  Future<ResultWithBoolStatus<AuthTokens>> getTokens() async => providerFails
      ? const ResultWithBoolStatus(status: BoolResultStatus.error, extraInfo: "a provider failure")
      : ResultWithBoolStatus(status: BoolResultStatus.success, value: tokens);
}

/// The authentication manager of an application.
class FakeAuthManager extends AbsAuthManager {
  /// The service the manager gives.
  final FakeAuthService service;

  /// Class constructor
  FakeAuthManager({required this.service});

  /// {@macro act_shared_auth.AbsAuthManager.getAuthService}
  @override
  Future<MixinAuthService> getAuthService() async => service;
}

/// The WebSocket manager of an application which reads its token itself.
class FakeTokenWsManager extends FakeWsManager with MixinTokenWsClientManager {
  /// What the application answers when it is asked for its token.
  ResultWithRequiredValue<MixinResultStatus, String> tokenResult;

  /// Class constructor
  FakeTokenWsManager({required super.managerConfig, required this.tokenResult});

  /// {@macro act_websocket_client_manager.MixinTokenWsClientManager.getToken}
  @override
  Future<ResultWithRequiredValue<MixinResultStatus, String>> getToken() async => tokenResult;
}

/// The WebSocket manager of an application whose server reads the token in a header of its own.
class FakeKeyHeaderWsManager extends FakeTokenWsManager {
  /// The header the server reads the token in.
  static const headerKey = "X-Api-Key";

  /// Class constructor
  FakeKeyHeaderWsManager({required super.managerConfig, required super.tokenResult});

  /// {@macro act_websocket_client_manager.MixinTokenWsClientManager.getTokenHeaders}
  @override
  Future<Map<String, String>> getTokenHeaders({required String token}) async => {headerKey: token};
}

/// The WebSocket manager of an application whose server reads the token in the address.
class FakeAddressTokenWsManager extends FakeTokenWsManager {
  /// Class constructor
  FakeAddressTokenWsManager({required super.managerConfig, required super.tokenResult});

  /// {@macro act_websocket_client_manager.MixinTokenWsClientManager.getTokenHeaders}
  @override
  Future<Map<String, String>> getTokenHeaders({required String token}) async => {};

  /// {@macro act_websocket_client_manager.AbsWebsocketClientManager.getTokenProtocols}
  @override
  Future<List<String>> getTokenProtocols({required String token}) async => [];

  /// {@macro act_websocket_client_manager.AbsWebsocketClientManager.createChannel}
  @override
  Future<ResultWithRequiredValue<MixinResultStatus, WebSocketChannel>> createChannel({
    required Uri uri,
    required Map<String, String> headers,
    Iterable<String>? protocols,
  }) async {
    final tokenResult = await getToken();

    return super.createChannel(
      uri: uri.replace(queryParameters: {"token": tokenResult.value}),
      headers: headers,
      protocols: protocols,
    );
  }
}

/// The WebSocket manager of an application which sends the token of the signed in user.
class FakeAuthWsManager extends FakeWsManager
    with MixinTokenWsClientManager, MixinAuthServiceWsClientManager {
  /// {@macro act_websocket_client_manager.MixinAuthServiceWsClientManager.authGetter}
  @override
  final AbsAuthManager Function() authGetter;

  /// Class constructor
  FakeAuthWsManager({required super.managerConfig, required this.authGetter});
}
