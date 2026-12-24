// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_websocket_client_manager/src/abs_websocket_client_manager.dart';
import 'package:act_websocket_client_manager/src/platform_deps/ws_channel_opener.dart';
import 'package:act_websocket_client_manager/src/utilities/bearer_header_utility.dart';
import 'package:meta/meta.dart';

/// This mixin can be used to authenticate the connection with a token
///
/// The application gives the token itself, or adds `MixinAuthServiceWsClientManager` after this
/// mixin to send the one of the user signed in with `act_shared_auth`.
mixin MixinTokenWsClientManager on AbsWebsocketClientManager {
  /// {@template act_websocket_client_manager.MixinTokenWsClientManager.getToken}
  /// Get the token to authenticate the connection with.
  ///
  /// It's called at each connection attempt. Return an error when there is no token: its status and
  /// its extra info are logged, and the attempt fails without reaching the server.
  /// {@endtemplate}
  @protected
  Future<ResultWithRequiredValue<MixinResultStatus, String>> getToken();

  /// {@template act_websocket_client_manager.MixinTokenWsClientManager.getTokenHeaders}
  /// Get the headers which carry the [token].
  ///
  /// It's only called where the headers can be sent: in a browser, the token is carried by
  /// [getTokenProtocols].
  /// {@endtemplate}
  ///
  /// By default, the token is sent as a bearer in the `Authorization` header. Override it to talk
  /// to a server which expects the token written another way.
  @protected
  Future<Map<String, String>> getTokenHeaders({required String token}) async =>
      BearerHeaderUtility.toHeader(token: token);

  /// {@macro act_websocket_client_manager.AbsWebsocketClientManager.getHeaders}
  ///
  /// Adds the token to the headers of the super class.
  @override
  Future<ResultWithRequiredValue<MixinResultStatus, Map<String, String>>> getHeaders() async {
    final headersResult = await super.getHeaders();
    if (headersResult.isError) {
      return headersResult;
    }

    final tokenResult = await getToken();
    final token = tokenResult.value;
    if (tokenResult.isError || token == null) {
      return ResultWithRequiredValue(
        status: tokenResult.status,
        extraInfo: tokenResult.extraInfo ?? "There is no token to authenticate the WebSocket with",
      );
    }

    // In a browser, [createChannel] reads the token in the bearer header to carry it in the sub
    // protocols
    final tokenHeaders = WsChannelOpener.areHeadersSupported
        ? await getTokenHeaders(token: token)
        : BearerHeaderUtility.toHeader(token: token);

    return BoolResultWithRequiredValue.fromValue(value: {...?headersResult.value, ...tokenHeaders});
  }
}
