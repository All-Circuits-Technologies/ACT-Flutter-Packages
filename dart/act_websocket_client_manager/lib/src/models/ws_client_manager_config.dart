// SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_websocket_core/act_websocket_core.dart';
import 'package:equatable/equatable.dart';

/// This is the config of the WebSocket client manager
class WsClientManagerConfig extends Equatable {
  /// This is the default value of [autoReconnectEnabled]
  static const defaultAutoReconnectEnabled = true;

  /// This is the default value of [autoReconnectInitDuration]
  static const defaultAutoReconnectInitDuration = Duration(milliseconds: 500);

  /// This is the default value of [autoReconnectMaxDuration]
  static const defaultAutoReconnectMaxDuration = Duration(seconds: 3);

  /// This is the default value of [logReceivedMsg]
  static const defaultLogReceivedMsg = false;

  /// This is the default value of [connectTimeout]
  static const defaultConnectTimeout = Duration(seconds: 10);

  /// This is the url of the WebSocket server
  final Uri uri;

  /// Says if the auto reconnection of the WebSocket is enabled or not.
  final bool autoReconnectEnabled;

  /// This is the init duration of the the WebSocket auto reconnection
  final Duration autoReconnectInitDuration;

  /// This is the max duration of the the WebSocket auto reconnection
  final Duration autoReconnectMaxDuration;

  /// If true, we try to connect the WebSocket at the manager init
  final bool startWsAtManagerInit;

  /// Get a list of msg parsers
  final List<MixinWsMsgParserService> msgParsers;

  /// This is the list of the protocols to use with the WebSocket
  final List<String> protocols;

  /// If true, we log all the message received by the WebSocket as trace level
  final bool logReceivedMsg;

  /// This is the time a connection attempt has to succeed, all that comes before the opening of the
  /// WebSocket included, such as the reading of a token
  final Duration connectTimeout;

  /// Class constructor
  const WsClientManagerConfig({
    required this.uri,
    this.autoReconnectEnabled = defaultAutoReconnectEnabled,
    this.autoReconnectInitDuration = defaultAutoReconnectInitDuration,
    this.autoReconnectMaxDuration = defaultAutoReconnectMaxDuration,
    this.startWsAtManagerInit = true,
    this.msgParsers = const [],
    this.protocols = const [],
    this.logReceivedMsg = defaultLogReceivedMsg,
    this.connectTimeout = defaultConnectTimeout,
  });

  /// Create a copy of the current config with some new values
  WsClientManagerConfig copyWith({
    Uri? uri,
    bool? autoReconnectEnabled,
    Duration? autoReconnectInitDuration,
    Duration? autoReconnectMaxDuration,
    bool? startWsAtManagerInit,
    List<MixinWsMsgParserService>? msgParsers,
    List<String>? protocols,
    bool? logReceivedMsg,
    Duration? connectTimeout,
  }) => WsClientManagerConfig(
    uri: uri ?? this.uri,
    autoReconnectEnabled: autoReconnectEnabled ?? this.autoReconnectEnabled,
    autoReconnectInitDuration: autoReconnectInitDuration ?? this.autoReconnectInitDuration,
    autoReconnectMaxDuration: autoReconnectMaxDuration ?? this.autoReconnectMaxDuration,
    startWsAtManagerInit: startWsAtManagerInit ?? this.startWsAtManagerInit,
    msgParsers: msgParsers ?? this.msgParsers,
    protocols: protocols ?? this.protocols,
    logReceivedMsg: logReceivedMsg ?? this.logReceivedMsg,
    connectTimeout: connectTimeout ?? this.connectTimeout,
  );

  /// Class properties
  @override
  List<Object?> get props => [
    uri,
    autoReconnectEnabled,
    autoReconnectInitDuration,
    autoReconnectMaxDuration,
    startWsAtManagerInit,
    msgParsers,
    protocols,
    logReceivedMsg,
    connectTimeout,
  ];
}
