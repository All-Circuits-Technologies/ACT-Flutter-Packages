// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_http_logging_manager/act_http_logging_manager.dart';
import 'package:act_http_server_manager/act_http_server_manager.dart';
import 'package:act_jwt_utilities/act_jwt_utilities.dart';
import 'package:act_websocket_server_manager/src/abs_websocket_server_manager.dart';
import 'package:act_websocket_server_manager/src/services/handlers/ws_token_protocol_server_handler.dart';
import 'package:meta/meta.dart';

/// This mixin can be used to only accept the clients which connect with a valid JWT
///
/// The other clients are answered `401`, and no WebSocket is opened. The JWT is only verified when
/// the client connects: a WebSocket which is open stays open once the JWT has expired.
mixin MixinJwtAuthWsServerManager on AbsWebsocketServerManager {
  /// {@template act_websocket_server_manager.MixinJwtAuthWsServerManager.getJwtHandler}
  /// Get the handler which verifies the JWT of the clients. It has to be initialized.
  ///
  /// It's called once, when the manager is initialized.
  /// {@endtemplate}
  @protected
  Future<AbstractJwtHandler> getJwtHandler();

  /// {@macro act_http_server_manager.HttpServerManager.getGlobalHandlers}
  ///
  /// Adds the ones which verify the JWT before the ones of the super class.
  @override
  Future<List<AbsServerHandler>> getGlobalHandlers({
    required HttpServerConfig config,
    required HttpLoggingManager httpLoggingManager,
    required List<AbsApiService> apiServices,
  }) async {
    final jwtHandler = await getJwtHandler();
    final superHandlers = await super.getGlobalHandlers(
      config: config,
      httpLoggingManager: httpLoggingManager,
      apiServices: apiServices,
    );

    return [
      RequestIdServerHandler(httpLoggingManager: httpLoggingManager),
      WsTokenProtocolServerHandler(httpLoggingManager: httpLoggingManager),
      VerifyJwtAuthServerHandler(httpLoggingManager: httpLoggingManager, jwtHandler: jwtHandler),
      ...superHandlers,
    ];
  }
}
