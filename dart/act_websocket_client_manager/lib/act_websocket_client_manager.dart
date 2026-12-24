// SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

library;

export 'package:act_dart_result/act_dart_result.dart'
    show BoolResultStatus, BoolResultWithRequiredValue, MixinResultStatus, ResultWithRequiredValue;
export 'package:act_websocket_core/act_websocket_core.dart' show MixinWsMsgParserService;
export 'package:web_socket_channel/web_socket_channel.dart' show WebSocketChannel;

export "src/abs_websocket_client_manager.dart";
export "src/mixins/mixin_auth_service_ws_client_manager.dart";
export "src/mixins/mixin_from_config_ws_client_manager.dart";
export "src/mixins/mixin_token_ws_client_manager.dart";
export "src/mixins/mixin_websocket_client_config.dart";
export "src/models/ws_client_manager_config.dart";
export "src/services/abs_ws_event_msg_parser.dart";
export "src/types/ws_connection_status.dart";
export "src/websocket_client_manager.dart";
