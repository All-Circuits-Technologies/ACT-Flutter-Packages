// SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_dart_life_cycle/act_dart_life_cycle.dart';
import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_dart_timer/act_dart_timer.dart';
import 'package:act_dart_value_keeper/act_dart_value_keeper.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_websocket_client_manager/src/models/ws_client_manager_config.dart';
import 'package:act_websocket_client_manager/src/platform_deps/ws_channel_opener.dart';
import 'package:act_websocket_client_manager/src/types/ws_connection_status.dart';
import 'package:act_websocket_client_manager/src/utilities/bearer_header_utility.dart';
import 'package:act_websocket_core/act_websocket_core.dart';
import 'package:meta/meta.dart';
import 'package:mutex/mutex.dart';
import 'package:web_socket_channel/status.dart' as status;
import 'package:web_socket_channel/web_socket_channel.dart';

/// Builder of the [AbsWebsocketClientManager]
///
/// Derive one builder per WebSocket server the application talks to. When the manager reads another
/// manager in [AbsWebsocketClientManager.getConfig], add it to [dependsOn].
abstract class AbsWebsocketClientBuilder<T extends AbsWebsocketClientManager>
    extends AbsLifeCycleFactory<T> {
  /// Class constructor
  const AbsWebsocketClientBuilder(super.factory);

  /// {@macro act_life_cycle.AbsLifeCycleFactory.dependsOn}
  @override
  @mustCallSuper
  Iterable<Type> dependsOn() => [LoggerManager];
}

/// Manager of the WebSocket an application keeps open with a server
///
/// The derived class gives the configuration of the connection through [getConfig].
abstract class AbsWebsocketClientManager extends AbsWithLifeCycle {
  /// This is the default logger category
  static const _loggerCategory = "ws";

  /// This is the manager logger category
  ///
  /// It allows to have several WebSocket managers which log under their own category. It's `"ws"`
  /// by default.
  final String loggerCategory;

  /// This is the logs helper of the manager
  late final LogsHelper logsHelper;

  /// This is the mutex linked to the connection
  final Mutex _connectionMutex;

  /// This is the received message stream controller
  final StreamController<dynamic> _receivedMsgCtrl;

  /// This is the connection status, and the stream of its changes
  final ValueKeeperWithStream<WsConnectionStatus> _connectionStatusKeeper;

  /// This is the config of the manager
  late final WsClientManagerConfig _managerConfig;

  /// This is the timer used to auto reconnect to the WebSocket
  ProgressingRestartableTimer? _autoRecoTimer;

  /// This is the subscription to the channel stream
  StreamSubscription? _webSocketSubscription;

  /// This is the WebSocket channel
  WebSocketChannel? _channel;

  /// Getter of the connection status
  WsConnectionStatus get connectionStatus => _connectionStatusKeeper.value;

  /// This is the stream of received messages
  Stream<dynamic> get receivedMsgsStream => _receivedMsgCtrl.stream;

  /// This is the stream of the connection status
  Stream<WsConnectionStatus> get connectionStatusStream => _connectionStatusKeeper.valueStream;

  /// Class constructor
  AbsWebsocketClientManager({this.loggerCategory = _loggerCategory})
    : _connectionStatusKeeper = ValueKeeperWithStream(value: WsConnectionStatus.disconnected),
      _connectionMutex = Mutex(),
      _receivedMsgCtrl = StreamController.broadcast();

  /// {@macro act_life_cycle.MixinWithLifeCycle.initLifeCycle}
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();

    logsHelper = LogsHelper(category: loggerCategory);
    _managerConfig = await getConfig(logsHelper: logsHelper);

    await Future.wait(_managerConfig.msgParsers.map((parser) => parser.initLifeCycle()));

    if (_managerConfig.startWsAtManagerInit) {
      // We don't wait for the WebSocket connection success
      unawaited(tryToConnect());
    }
  }

  /// {@macro act_websocket_client_manager.AbsWebsocketClientManager.tryToConnect}
  ///
  /// If [enableAutoReconnect] is different of null, it will enable (or not) the auto reconnect
  Future<bool> tryToConnect({bool? enableAutoReconnect}) => _connectionMutex.protect(() async {
    await _manageAutoReconnect(enableAutoReconnect: enableAutoReconnect);
    return _tryToConnectProcess();
  });

  /// {@template act_websocket_client_manager.AbsWebsocketClientManager.sendMessage}
  /// Send message through the WebSocket.
  ///
  /// Return false, if the WebSocket isn't connected
  /// {@endtemplate}
  Future<bool> sendMessage(
    // The message sent can be string or binaries
    // ignore: avoid_annotating_with_dynamic
    dynamic message,
  ) => _connectionMutex.protect(() async {
    if (connectionStatus != WsConnectionStatus.connected || _channel == null) {
      logsHelper.w("The WebSocket isn't connected, we can't send the message");
      return false;
    }

    _channel!.sink.add(message);
    return true;
  });

  /// {@template act_websocket_client_manager.AbsWebsocketClientManager.close}
  /// This closes the current WebSocket and disable all the auto reconnection
  ///
  /// If the WebSocket can't be closed, the error is logged and the manager is disconnected anyway.
  /// {@endtemplate}
  Future<void> close() => _connectionMutex.protect(() async {
    _stopAutoReconnection();
    await _closeSink(_channel);
    await _manageWebSocketDisconnect();
  });

  /// {@template act_websocket_client_manager.AbsWebsocketClientManager.getConfig}
  /// Get the config of the manager.
  ///
  /// It's called once, when the manager is initialized.
  /// {@endtemplate}
  @protected
  Future<WsClientManagerConfig> getConfig({required LogsHelper logsHelper});

  /// {@template act_websocket_client_manager.AbsWebsocketClientManager.getHeaders}
  /// Get the headers to send in the opening handshake.
  ///
  /// It's called at each connection attempt, the automatic reconnections included. Return an error
  /// when the attempt can't be made for now, for instance because no user is signed in: its status
  /// and its extra info are logged, the attempt fails and the automatic reconnection goes on.
  ///
  /// A browser only sends a bearer token, through [getTokenProtocols]: any other header fails the
  /// attempt.
  /// {@endtemplate}
  ///
  /// By default, there is no header.
  @protected
  Future<ResultWithRequiredValue<MixinResultStatus, Map<String, String>>> getHeaders() async =>
      const BoolResultWithRequiredValue(status: BoolResultStatus.success, value: {});

  /// {@template act_websocket_client_manager.AbsWebsocketClientManager.getTokenProtocols}
  /// Get the sub protocols which carry the [token], where the headers can't be sent.
  ///
  /// It's only called in a browser. The server has to answer with one of the sub protocols it is
  /// asked for, otherwise the browser closes the connection.
  /// {@endtemplate}
  ///
  /// By default, they are the ones the WebSocket server of ACT reads. Override it to talk to a
  /// server which expects the token written another way.
  @protected
  Future<List<String>> getTokenProtocols({required String token}) async =>
      WsTokenProtocolUtility.toProtocols(token: token);

  /// {@template act_websocket_client_manager.AbsWebsocketClientManager.createChannel}
  /// Create the channel to the WebSocket server at [uri].
  ///
  /// It's called at each connection attempt, the automatic reconnections included. The [headers]
  /// are the ones of [getHeaders], and the [protocols] are null when the configuration has none.
  ///
  /// Return an error when the channel can't be created: its status and its extra info are logged,
  /// the attempt fails and the automatic reconnection goes on.
  /// {@endtemplate}
  ///
  /// Override it only when [getHeaders] and [getTokenProtocols] aren't enough. The manager waits
  /// for the channel to be ready by itself.
  @protected
  Future<ResultWithRequiredValue<MixinResultStatus, WebSocketChannel>> createChannel({
    required Uri uri,
    required Map<String, String> headers,
    Iterable<String>? protocols,
  }) async {
    if (WsChannelOpener.areHeadersSupported || headers.isEmpty) {
      return _openChannel(uri: uri, headers: headers, protocols: protocols);
    }

    final token = BearerHeaderUtility.extractOnlyToken(headers);
    if (token == null) {
      return BoolResultWithRequiredValue.error(
        extraInfo:
            "A browser can't send the headers: ${headers.keys.join(", ")}, only a bearer token",
      );
    }

    final tokenProtocols = await getTokenProtocols(token: token);
    return _openChannel(uri: uri, headers: const {}, protocols: [...?protocols, ...tokenProtocols]);
  }

  /// Open the channel to the WebSocket server at [uri] the way the platform allows it.
  ///
  /// What the opening throws is the extra info of the error returned.
  BoolResultWithRequiredValue<WebSocketChannel> _openChannel({
    required Uri uri,
    required Map<String, String> headers,
    required Iterable<String>? protocols,
  }) {
    WebSocketChannel? channel;
    Object? openingError;
    try {
      channel = WsChannelOpener.open(uri: uri, headers: headers, protocols: protocols);
    } catch (error) {
      openingError = error;
    }

    return BoolResultWithRequiredValue.fromValue(value: channel, extraInfo: openingError);
  }

  /// Close the sink of the [channel], if there is one.
  ///
  /// The WebSocket only accepts the normal closure and the codes an application defines itself:
  /// the ones the protocol reserves for a server are refused when a client sends them.
  ///
  /// If the sink can't be closed, the error is logged and the method returns normally, so the
  /// manager can go on with the disconnection.
  Future<void> _closeSink(WebSocketChannel? channel) async {
    try {
      await channel?.sink.close(status.normalClosure);
    } catch (error) {
      logsHelper.w("Failed to close the WebSocket: $error");
    }
  }

  /// This is callback called when the auto reconnect is triggered
  Future<bool> _autoReconnectCallback() => _connectionMutex.protect(() async {
    await _tryToConnectProcess();

    // Because the timer doesn't auto restart the value returned by this method doesn't matter.
    // But we return false by precaution
    return false;
  });

  /// {@template act_websocket_client_manager.AbsWebsocketClientManager.tryToConnect}
  /// Try to connect to the WebSocket server
  ///
  /// If we are already connected, the method does nothing
  /// {@endtemplate}
  Future<bool> _tryToConnectProcess() async {
    if (connectionStatus != WsConnectionStatus.disconnected) {
      // Nothing more to do
      // We shouldn't be in the connecting state here because we wait the success, or not, of the
      // connection in this method. Therefore, the mutex will block the call until we reach the
      // disconnected or connected state
      return true;
    }

    _connectionStatusKeeper.value = WsConnectionStatus.connecting;

    final attempt = _ConnectionAttempt();

    try {
      await _openConnection(attempt).timeout(_managerConfig.connectTimeout);
    } catch (error, stack) {
      attempt.isOver = true;
      logsHelper.e("An error occurred when trying to connect to the WebSocket: $error");
      await _onConnectionError(error, stack, attempt);
    }

    if (attempt.anErrorOccurred) {
      final failedChannel = _channel;
      await _manageWebSocketDisconnect();
      // The sink of a channel which isn't connected yet is only closed once it is, which may never
      // happen
      unawaited(_closeSink(failedChannel));
      return false;
    }

    _connectionStatusKeeper.value = WsConnectionStatus.connected;

    return true;
  }

  /// Open the connection of the [attempt], and wait for it to be ready.
  ///
  /// When the [attempt] is over before the channel is created, the method leaves no channel open.
  Future<void> _openConnection(_ConnectionAttempt attempt) async {
    final headersResult = await getHeaders();
    if (attempt.isOver) {
      return;
    }

    final headers = headersResult.value;
    if (headersResult.isError || headers == null) {
      logsHelper.w(
        "Can't get the headers to connect to the WebSocket with: ${headersResult.status}, "
        "${headersResult.extraInfo}",
      );
      attempt.anErrorOccurred = true;
      return;
    }

    final protocols = _managerConfig.protocols;
    final channelResult = await createChannel(
      uri: _managerConfig.uri,
      headers: headers,
      protocols: protocols.isNotEmpty ? protocols : null,
    );
    final channel = channelResult.value;
    if (attempt.isOver) {
      await _closeSink(channel);
      return;
    }

    if (channelResult.isError || channel == null) {
      logsHelper.w(
        "Can't create the channel to the WebSocket: ${channelResult.status}, "
        "${channelResult.extraInfo}",
      );
      attempt.anErrorOccurred = true;
      return;
    }

    _channel = channel;
    _webSocketSubscription = channel.stream.listen(
      _onMessageReceived,
      onError: (Object error, StackTrace stackTrace) =>
          _onConnectionError(error, stackTrace, attempt),
      onDone: _onWsDone,
    );
    await channel.ready;
  }

  /// Called when a message is received on the WebSocket
  // The message received can be dynamic because it can be string or binaries
  // ignore: avoid_annotating_with_dynamic
  Future<void> _onMessageReceived(dynamic message) async {
    if (_managerConfig.logReceivedMsg) {
      logsHelper.t(message);
    }

    await Future.wait(
      _managerConfig.msgParsers.map((parser) => parser.onRawMessageReceived(message)),
    );
    _receivedMsgCtrl.add(message);
  }

  /// Called when an error occurs on the connection opened by the [attempt]
  ///
  /// The error is kept in the [attempt] when it occurs while we are still connecting.
  Future<void> _onConnectionError(
    Object error,
    StackTrace stackTrace,
    _ConnectionAttempt attempt,
  ) async {
    if (connectionStatus == WsConnectionStatus.connecting) {
      attempt.anErrorOccurred = true;
    }

    await _onWsError(error, stackTrace);
  }

  /// Called when an error is received from the WebSocket
  Future<void> _onWsError(Object error, StackTrace stackTrace) async {
    if (connectionStatus == WsConnectionStatus.disconnected) {
      // Nothing to do
      return;
    }

    logsHelper.w(
      "An error occurred in the WebSocket stream message: $error, stack trace: $stackTrace",
    );

    if (connectionStatus == WsConnectionStatus.connecting) {
      // We are connecting to the WebSocket, this is directly managed by the [tryToConnect] method
      return;
    }

    await _manageWebSocketDisconnect();
  }

  /// Called when the WebSocket is closed
  Future<void> _onWsDone() async {
    if (connectionStatus == WsConnectionStatus.disconnected ||
        connectionStatus == WsConnectionStatus.connecting) {
      // Nothing to do, something else has managed or is managing the case
      return;
    }

    await _manageWebSocketDisconnect();
  }

  /// Manage the WebSocket disconnection
  ///
  /// This is used to free all the elements which needs to be
  Future<void> _manageWebSocketDisconnect() async {
    await _webSocketSubscription?.cancel();
    _webSocketSubscription = null;
    _channel = null;
    _connectionStatusKeeper.value = WsConnectionStatus.disconnected;

    // If the auto reconnection is enabled, we restart the process
    _autoRecoTimer?.restart();
  }

  /// Manage the enabling of the WebSocket auto reconnection
  ///
  /// If [enableAutoReconnect] is different of null, it will enable (or not) the auto reconnect.
  /// If [enableAutoReconnect] is equal to null, it will use the value returned by
  /// [_managerConfig] autoReconnectEnabled property.
  ///
  /// The call to this method will reset the [_autoRecoTimer].
  Future<void> _manageAutoReconnect({bool? enableAutoReconnect}) async {
    final isAutoRecoEnabled = enableAutoReconnect ?? _managerConfig.autoReconnectEnabled;
    if (isAutoRecoEnabled && _autoRecoTimer != null) {
      // Nothing more to do, except the reset of the timer
      _autoRecoTimer!.reset();
    } else if (!isAutoRecoEnabled && _autoRecoTimer == null) {
      // Nothing to do
    } else if (!isAutoRecoEnabled) {
      _stopAutoReconnection();
    } else {
      _autoRecoTimer = ProgressingRestartableTimer.logFactor(
        _managerConfig.autoReconnectInitDuration,
        _autoReconnectCallback,
        waitNextRestartToStart: true,
        maxDuration: _managerConfig.autoReconnectMaxDuration,
      );
    }
  }

  /// This stop the auto reconnection
  void _stopAutoReconnection() {
    _autoRecoTimer?.reset();
    _autoRecoTimer = null;
  }

  /// {@macro act_foundation.MixinWithLifeCycleDispose.disposeLifeCycle}
  @override
  Future<void> disposeLifeCycle() async {
    // The connection, the reconnection timer and the subscription are released before the
    // controllers they feed
    await close();

    await Future.wait(_managerConfig.msgParsers.map((parser) => parser.disposeLifeCycle()));
    await _receivedMsgCtrl.close();
    await _connectionStatusKeeper.disposeLifeCycle();

    await super.disposeLifeCycle();
  }
}

/// Hold what a connection attempt has shown so far.
class _ConnectionAttempt {
  /// Tell whether an error occurred while we were connecting.
  bool anErrorOccurred;

  /// Tell whether the manager no longer waits for the attempt, because it failed or took too long.
  bool isOver;

  /// Class constructor
  _ConnectionAttempt() : anErrorOccurred = false, isOver = false;
}
