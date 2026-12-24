// SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_config_manager/act_dart_config_manager.dart';
import 'package:act_dart_utility/act_dart_utility.dart';
import 'package:act_websocket_client_manager/src/models/ws_client_manager_config.dart';

/// Extends the [AbsCoreConfigManager] to add config variables which will be used by the
/// WebSocketClientManager
mixin MixinWebsocketClientConfig on AbsCoreConfigManager {
  /// This is the server FDQN to use when we try to connect to the default WebSocket server
  final websocketClientUrl = const NotNullParserConfigVar<Uri, String>.crashIfNull(
    "webSocket.client.url",
    parser: Uri.tryParse,
  );

  /// When true, we log all the message received by the WebSocket as trace level
  final websocketClientLogReceivedMsg = const NotNullableConfigVar(
    "webSocket.client.logReceivedMsg",
    defaultValue: WsClientManagerConfig.defaultLogReceivedMsg,
  );

  /// This is used to enable the WebSocket auto reconnection
  final websocketClientAutoRecoEnabled = const NotNullableConfigVar<bool>(
    "webSocket.client.autoReconnect.enable",
    defaultValue: WsClientManagerConfig.defaultAutoReconnectEnabled,
  );

  /// This is the initial duration in milliseconds of the WebSocket auto reconnection
  final websocketClientAutoRecoInitDurationInMs = const NotNullParserConfigVar<Duration, int>(
    "webSocket.client.autoReconnect.initDuration",
    parser: DurationUtility.parseFromMilliseconds,
    defaultValue: WsClientManagerConfig.defaultAutoReconnectInitDuration,
  );

  /// This is the max duration in milliseconds of the WebSocket auto reconnection
  final websocketClientAutoRecoMaxDurationInMs = const NotNullParserConfigVar<Duration, int>(
    "webSocket.client.autoReconnect.maxDuration",
    parser: DurationUtility.parseFromMilliseconds,
    defaultValue: WsClientManagerConfig.defaultAutoReconnectMaxDuration,
  );

  /// This is the time in milliseconds a connection attempt has to succeed
  final websocketClientConnectTimeoutInMs = const NotNullParserConfigVar<Duration, int>(
    "webSocket.client.connectTimeout",
    parser: DurationUtility.parseFromMilliseconds,
    defaultValue: WsClientManagerConfig.defaultConnectTimeout,
  );
}
