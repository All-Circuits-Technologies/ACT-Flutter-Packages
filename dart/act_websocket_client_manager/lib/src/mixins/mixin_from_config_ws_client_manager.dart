// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_websocket_client_manager/src/abs_websocket_client_manager.dart';
import 'package:act_websocket_client_manager/src/mixins/mixin_websocket_client_config.dart';
import 'package:act_websocket_client_manager/src/models/ws_client_manager_config.dart';
import 'package:meta/meta.dart';

/// This mixin can be used to get the WebSocket client config from a config manager
mixin MixinFromConfigWsClientManager on AbsWebsocketClientManager {
  /// {@template act_websocket_client_manager.MixinFromConfigWsClientManager.configGetter}
  /// This is the getter of the config manager
  /// {@endtemplate}
  @protected
  MixinWebsocketClientConfig Function() get configGetter;

  /// {@macro act_websocket_client_manager.AbsWebsocketClientManager.getConfig}
  @override
  Future<WsClientManagerConfig> getConfig({required LogsHelper logsHelper}) async {
    final configManager = configGetter();
    return WsClientManagerConfig(
      uri: configManager.websocketClientUrl.load(),
      autoReconnectEnabled: configManager.websocketClientAutoRecoEnabled.load(),
      autoReconnectInitDuration: configManager.websocketClientAutoRecoInitDurationInMs.load(),
      autoReconnectMaxDuration: configManager.websocketClientAutoRecoMaxDurationInMs.load(),
      logReceivedMsg: configManager.websocketClientLogReceivedMsg.load(),
      connectTimeout: configManager.websocketClientConnectTimeoutInMs.load(),
    );
  }
}
