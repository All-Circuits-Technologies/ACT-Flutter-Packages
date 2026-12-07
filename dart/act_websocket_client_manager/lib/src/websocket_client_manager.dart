// SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_dart_global_manager/act_dart_global_manager.dart';
import 'package:act_dart_life_cycle/act_dart_life_cycle.dart';
import 'package:act_dart_timer/act_dart_timer.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_websocket_client_manager/src/mixins/mixin_websocket_client_config.dart';
import 'package:act_websocket_client_manager/src/models/ws_client_manager_config.dart';
import 'package:act_websocket_client_manager/src/types/ws_connection_status.dart';
import 'package:meta/meta.dart';
import 'package:mutex/mutex.dart';
import 'package:web_socket_channel/status.dart' as status;
import 'package:web_socket_channel/web_socket_channel.dart';

/// Builder to use with derived class in order to create a WebSocketManager with the right type.
///
/// This is useful if you want to create another [WebsocketClientManager] to contact another
/// WebSocket server.
abstract class AbstractWebsocketClientDerivedBuilder<T extends WebsocketClientManager>
    extends AbsLifeCycleFactory<T> {
  /// Class constructor with the class construction
  const AbstractWebsocketClientDerivedBuilder({required ClassFactory<T> factory}) : super(factory);

  /// {@macro act_life_cycle.AbsLifeCycleFactory.dependsOn}
  @override
  @mustCallSuper
  Iterable<Type> dependsOn() => [LoggerManager];
}

/// Builder for creating the WebSocketManager
class WebsocketClientDerivedBuilder<C extends MixinWebsocketClientConfig>
    extends AbstractWebsocketClientDerivedBuilder<WebsocketClientManager> {
  /// Class constructor
  WebsocketClientDerivedBuilder()
    : super(factory: () => WebsocketClientManager(configGetter: globalGetIt().get<C>));

  /// {@macro act_life_cycle.AbsLifeCycleFactory.dependsOn}
  ///
  /// The manager reads the config manager [C] when it's initialized.
  @override
  Iterable<Type> dependsOn() => [...super.dependsOn(), C];
}

/// This is the WebSocket manager
///
/// If you want to create multiple managers, use [AbstractWebsocketClientDerivedBuilder].
class WebsocketClientManager extends AbsWithLifeCycle {
  /// This is the default logger category
  static const _loggerCategory = "ws";

  /// This is the default value of the start WebSocket at manager init
  static const _startWsAtManagerInitDefaultValue = true;

  /// This is the manager logger category
  ///
  /// It allows to have several WebSocket managers which log under their own category. It's `"ws"`
  /// by default.
  final String loggerCategory;

  /// This is the logs helper of the manager
  late final LogsHelper logsHelper;

  /// This is the getter of the config manager
  final MixinWebsocketClientConfig Function() _configGetter;

  /// This is the mutex linked to the connection
  final Mutex _connectionMutex;

  /// This is the received message stream controller
  final StreamController<dynamic> _receivedMsgCtrl;

  /// This is the connection status stream controller
  final StreamController<WsConnectionStatus> _connectionStatusCtrl;

  /// This is the config of the manager
  late final WsClientManagerConfig _managerConfig;

  /// This is the timer used to auto reconnect to the WebSocket
  ProgressingRestartableTimer? _autoRecoTimer;

  /// This is the subscription to the channel stream
  StreamSubscription? _webSocketSubscription;

  /// This is the connection status
  WsConnectionStatus _connectionStatus;

  /// This is the WebSocket channel
  WebSocketChannel? _channel;

  /// Getter of the connection status
  WsConnectionStatus get connectionStatus => _connectionStatus;

  /// This is the stream of received messages
  Stream<dynamic> get receivedMsgsStream => _receivedMsgCtrl.stream;

  /// This is the stream of the connection status
  Stream<WsConnectionStatus> get connectionStatusStream => _connectionStatusCtrl.stream;

  /// Class constructor
  WebsocketClientManager({required this._configGetter, this.loggerCategory = _loggerCategory})
    : _connectionStatus = WsConnectionStatus.disconnected,
      _connectionMutex = Mutex(),
      _connectionStatusCtrl = StreamController.broadcast(),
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

  /// {@macro act_websocket_client_manager.WebsocketClientManager.tryToConnect}
  ///
  /// If [enableAutoReconnect] is different of null, it will enable (or not) the auto reconnect
  Future<bool> tryToConnect({bool? enableAutoReconnect}) => _connectionMutex.protect(() async {
    await _manageAutoReconnect(enableAutoReconnect: enableAutoReconnect);
    return _tryToConnectProcess();
  });

  /// {@template act_websocket_client_manager.WebsocketClientManager.sendMessage}
  /// Send message through the WebSocket.
  ///
  /// Return false, if the WebSocket isn't connected
  /// {@endtemplate}
  Future<bool> sendMessage(
    // The message sent can be string or binaries
    // ignore: avoid_annotating_with_dynamic
    dynamic message,
  ) => _connectionMutex.protect(() async {
    if (_connectionStatus != WsConnectionStatus.connected || _channel == null) {
      logsHelper.w("The WebSocket isn't connected, we can't send the message");
      return false;
    }

    _channel!.sink.add(message);
    return true;
  });

  /// {@template act_websocket_client_manager.WebsocketClientManager.close}
  /// This closes the current WebSocket and disable all the auto reconnection
  ///
  /// If the WebSocket can't be closed, the error is logged and the manager is disconnected anyway.
  /// {@endtemplate}
  Future<void> close() => _connectionMutex.protect(() async {
    _stopAutoReconnection();
    await _closeSink();
    await _manageWebSocketDisconnect();
  });

  /// {@template act_websocket_client_manager.WebsocketClientManager.getConfig}
  /// Get the manager config, use value by default
  /// {@endtemplate}
  @protected
  Future<WsClientManagerConfig> getConfig({required LogsHelper logsHelper}) async =>
      WsClientManagerConfig(
        uri: _configGetter().websocketClientUrl.load(),
        autoReconnectEnabled: _configGetter().websocketClientAutoRecoEnabled.load(),
        autoReconnectInitDuration: _configGetter().websocketClientAutoRecoInitDurationInMs.load(),
        autoReconnectMaxDuration: _configGetter().websocketClientAutoRecoMaxDurationInMs.load(),
        startWsAtManagerInit: _startWsAtManagerInitDefaultValue,
        msgParsers: const [],
        protocols: const [],
        logReceivedMsg: _configGetter().websocketClientLogReceivedMsg.load(),
      );

  /// Close the sink of the current WebSocket channel, if there is one.
  ///
  /// The WebSocket only accepts the normal closure and the codes an application defines itself:
  /// the ones the protocol reserves for a server are refused when a client sends them.
  ///
  /// If the sink can't be closed, the error is logged and the method returns normally, so the
  /// manager can go on with the disconnection.
  Future<void> _closeSink() async {
    try {
      await _channel?.sink.close(status.normalClosure);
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

  /// {@template act_websocket_client_manager.WebsocketClientManager.tryToConnect}
  /// Try to connect to the WebSocket server
  ///
  /// If we are already connected, the method does nothing
  /// {@endtemplate}
  Future<bool> _tryToConnectProcess() async {
    if (_connectionStatus != WsConnectionStatus.disconnected) {
      // Nothing more to do
      // We shouldn't be in the connecting state here because we wait the success, or not, of the
      // connection in this method. Therefore, the mutex will block the call until we reach the
      // disconnected or connected state
      return true;
    }

    _setConnectionStatus(WsConnectionStatus.connecting);

    final attempt = _ConnectionAttempt();

    try {
      final protocols = _managerConfig.protocols;
      _channel = WebSocketChannel.connect(
        _managerConfig.uri,
        protocols: protocols.isNotEmpty ? protocols : null,
      );
      _webSocketSubscription = _channel!.stream.listen(
        _onMessageReceived,
        onError: (Object error, StackTrace stackTrace) =>
            _onConnectionError(error, stackTrace, attempt),
        onDone: _onWsDone,
      );
      await _channel!.ready;
    } catch (error, stack) {
      logsHelper.e("An error occurred when trying to connect to the WebSocket: $error");
      await _onConnectionError(error, stack, attempt);
    }

    if (attempt.anErrorOccurred) {
      await _manageWebSocketDisconnect();
      return false;
    }

    _setConnectionStatus(WsConnectionStatus.connected);

    return true;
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
    if (_connectionStatus == WsConnectionStatus.connecting) {
      attempt.anErrorOccurred = true;
    }

    await _onWsError(error, stackTrace);
  }

  /// Called when an error is received from the WebSocket
  Future<void> _onWsError(Object error, StackTrace stackTrace) async {
    if (_connectionStatus == WsConnectionStatus.disconnected) {
      // Nothing to do
      return;
    }

    logsHelper.w(
      "An error occurred in the WebSocket stream message: $error, stack trace: $stackTrace",
    );

    if (_connectionStatus == WsConnectionStatus.connecting) {
      // We are connecting to the WebSocket, this is directly managed by the [tryToConnect] method
      return;
    }

    await _manageWebSocketDisconnect();
  }

  /// Called when the WebSocket is closed
  Future<void> _onWsDone() async {
    if (_connectionStatus == WsConnectionStatus.disconnected ||
        _connectionStatus == WsConnectionStatus.connecting) {
      // Nothing to do, something else has managed or is managing the case
      return;
    }

    await _manageWebSocketDisconnect();
  }

  /// Set the connection status and emit an event if it has been updated
  void _setConnectionStatus(WsConnectionStatus status) {
    if (status != _connectionStatus) {
      _connectionStatus = status;
      _connectionStatusCtrl.add(status);
    }
  }

  /// Manage the WebSocket disconnection
  ///
  /// This is used to free all the elements which needs to be
  Future<void> _manageWebSocketDisconnect() async {
    await _webSocketSubscription?.cancel();
    _webSocketSubscription = null;
    _channel = null;
    _setConnectionStatus(WsConnectionStatus.disconnected);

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
    await _connectionStatusCtrl.close();

    await super.disposeLifeCycle();
  }
}

/// Hold what a connection attempt has shown so far.
class _ConnectionAttempt {
  /// Tell whether an error occurred while we were connecting.
  bool anErrorOccurred;

  /// Class constructor
  _ConnectionAttempt() : anErrorOccurred = false;
}
