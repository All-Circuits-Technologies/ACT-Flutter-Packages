// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_foundation/act_foundation.dart';
import 'package:act_http_core/act_http_core.dart';
import 'package:act_http_server_manager/act_http_server_manager.dart';
import 'package:act_websocket_core/act_websocket_core.dart';

/// This server handler moves the token a browser sends in the sub protocols to the `Authorization`
/// header, where [VerifyJwtAuthServerHandler] reads it
///
/// It has to be called before [VerifyJwtAuthServerHandler]. The sub protocols are the ones of
/// [WsTokenProtocolUtility].
class WsTokenProtocolServerHandler extends AbsServerHandler {
  /// This is the header key where the client gives its sub protocols
  static const _protocolsHeaderKey = "Sec-WebSocket-Protocol";

  /// This is the separator of the sub protocols in the header value
  static const _protocolsSeparator = ",";

  /// Class constructor
  const WsTokenProtocolServerHandler({required super.httpLoggingManager});

  /// {@macro act_http_server_manager.AbsServerHandler.beforeHandler}
  ///
  /// The token is removed from the sub protocols. When the client also sends an `Authorization`
  /// header, the header is kept.
  @override
  Future<({Response? forceResponse, Request? overrideRequest})> beforeHandler({
    required Request request,
  }) async {
    final protocols =
        request.headers[_protocolsHeaderKey]
            ?.split(_protocolsSeparator)
            .map((protocol) => protocol.trim())
            .toList() ??
        const <String>[];
    final (:token, :otherProtocols) = WsTokenProtocolUtility.extractToken(protocols);
    if (otherProtocols.length == protocols.length) {
      // The sub protocols carry no token
      return (forceResponse: null, overrideRequest: null);
    }

    if (token == null) {
      httpLoggingManager.addLog(
        HttpRequestLog.requestNow(
          requestId: RequestIdServerHandler.tryToExtractRequestIdWithDefaultValue(request),
          request: request,
          logLevel: LogsLevel.warn,
          message: "The token given in the sub protocols of the WebSocket can't be read",
        ),
      );
    }

    final hasAuthorization = request.headers.containsKey(HeaderConstants.authorizationHeaderKey);
    final newReq = request.change(
      headers: {
        _protocolsHeaderKey: otherProtocols.join("$_protocolsSeparator "),
        if (token != null && !hasAuthorization)
          HeaderConstants.authorizationHeaderKey: HeaderConstants.authBearer.replaceFirst(
            HeaderConstants.tokenBearerKey,
            token,
          ),
      },
    );
    return (forceResponse: null, overrideRequest: newReq);
  }
}
