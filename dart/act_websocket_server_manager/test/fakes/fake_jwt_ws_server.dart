// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_jwt_utilities/act_jwt_utilities.dart';
import 'package:act_websocket_server_manager/act_websocket_server_manager.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';

import 'fake_ws_server.dart';

/// The handler of the tokens the clients of a server connect with.
class FakeJwtHandler extends AbstractJwtHandler {
  /// Class constructor
  FakeJwtHandler({required super.logsHelper}) : super(name: "a handler");

  /// {@macro act_jwt_utilities.AbstractJwtHandler.initHandlerImpl}
  @override
  Future<bool> initHandlerImpl() async {
    final key = SecretKey("a secret which is long enough for the algorithm");
    await initKeys(publicKey: key, privateKey: key);

    return true;
  }

  /// {@macro act_jwt_utilities.AbstractJwtHandler.getJwtOptions}
  @override
  Future<JwtOptions> getJwtOptions() async => JwtOptions(
    algorithm: JWTAlgorithm.HS256,
    audience: Audience.one("an audience"),
    issuer: "an issuer",
    subject: "a subject",
    expirationTime: const Duration(hours: 1),
  );

  /// {@macro act_jwt_utilities.AbstractJwtHandler.testSignAndVerify}
  @override
  Future<bool> testSignAndVerify() => testSignAndVerifyImpl(const {"aClaim": "a value"});

  /// Signs a token whose `aClaim` claim is [claim], the way the server signs the ones it hands out.
  Future<String> signToken(String claim) async {
    final result = await signImpl({"aClaim": claim});

    return result!.jwt;
  }
}

/// The server manager of an application which verifies the token of its clients.
class FakeJwtWsServerManager extends FakeWsServerManager with MixinJwtAuthWsServerManager {
  /// The handler which verifies the tokens.
  final FakeJwtHandler jwtHandler;

  /// Class constructor
  FakeJwtWsServerManager({
    required super.serverConfig,
    required super.logging,
    required super.service,
    required this.jwtHandler,
  });

  /// {@macro act_websocket_server_manager.MixinJwtAuthWsServerManager.getJwtHandler}
  @override
  Future<AbstractJwtHandler> getJwtHandler() async => jwtHandler;
}
