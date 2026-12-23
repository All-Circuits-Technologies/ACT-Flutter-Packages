// SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_global_manager/act_dart_global_manager.dart';
import 'package:act_websocket_client_manager/src/abs_websocket_client_manager.dart';
import 'package:act_websocket_client_manager/src/mixins/mixin_from_config_ws_client_manager.dart';
import 'package:act_websocket_client_manager/src/mixins/mixin_websocket_client_config.dart';
import 'package:meta/meta.dart';

/// Builder for creating the WebSocketManager
class WebsocketClientDerivedBuilder<C extends MixinWebsocketClientConfig>
    extends AbsWebsocketClientBuilder<WebsocketClientManager> {
  /// Class constructor
  WebsocketClientDerivedBuilder()
    : super(() => WebsocketClientManager(configGetter: globalGetIt().get<C>));

  /// {@macro act_life_cycle.AbsLifeCycleFactory.dependsOn}
  ///
  /// The manager reads the config manager [C] when it's initialized.
  @override
  Iterable<Type> dependsOn() => [...super.dependsOn(), C];
}

/// This is the WebSocket manager which reads its config from a config manager
///
/// If you want to create multiple managers, or to give the config another way, derive from
/// [AbsWebsocketClientManager].
class WebsocketClientManager extends AbsWebsocketClientManager with MixinFromConfigWsClientManager {
  /// {@macro act_websocket_client_manager.MixinFromConfigWsClientManager.configGetter}
  @override
  @protected
  final MixinWebsocketClientConfig Function() configGetter;

  /// Class constructor
  WebsocketClientManager({required this.configGetter, super.loggerCategory});
}
