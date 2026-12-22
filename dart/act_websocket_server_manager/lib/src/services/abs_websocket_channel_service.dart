// SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_dart_life_cycle/act_dart_life_cycle.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_http_logging_manager/act_http_logging_manager.dart';
import 'package:act_websocket_core/act_websocket_core.dart';
import 'package:meta/meta.dart';
import 'package:uuid/uuid.dart';
import 'package:web_socket_channel/status.dart' as status;
import 'package:web_socket_channel/web_socket_channel.dart';

/// This is the abstract class to manage a specific WebSocket channel
abstract class AbsWebsocketChannelService extends AbsWithLifeCycle
    with MixinWsMsgParserService, MixinWsMsgSenderService {
  /// Default message displayed in HTTP logs when the message isn't a string
  static const _defaultDisplayedMessage = "data";

  /// This is the unique UUID of the client linked to this WebSocket channel
  final String clientUuid;

  /// Indicates if the WebSocket channel is closed
  bool isClosed;

  /// This is the HTTP logging manager
  final HttpLoggingManager _httpLoggingManager;

  /// This is the WebSocket channel linked to a specific client
  final WebSocketChannel _webSocket;

  /// This is the callback called when the WebSocket channel is closed
  final void Function(String clientUuid) _onClose;

  /// On WebSocket message stream subscription
  StreamSubscription? _onMessageSub;

  /// Class constructor
  AbsWebsocketChannelService({
    required this._webSocket,
    required this._httpLoggingManager,
    required this._onClose,
  }) : clientUuid = const Uuid().v1(),
       isClosed = false;

  /// {@macro act_life_cycle.MixinWithLifeCycle.initLifeCycle}
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();

    _httpLoggingManager.addLog(
      HttpLog.now(
        requestId: clientUuid,
        route: "/",
        method: "/",
        logLevel: LogsLevel.debug,
        message: "WebSocket client: $clientUuid start listening",
      ),
    );
    _onMessageSub = _webSocket.stream.listen(
      onRawMessageReceived,
      onDone: _onWebSocketClosed,
      onError: _onWebSocketCloseError,
    );
  }

  /// {@macro act_websocket_core.MixinWsMsgParserService.sendRawMessage}
  @override
  // The message to send can be string or binaries
  // ignore: avoid_annotating_with_dynamic
  Future<bool> sendRawMessage(dynamic message) async {
    if (isClosed) {
      return false;
    }

    _httpLoggingManager.addLog(
      HttpLog.now(
        requestId: clientUuid,
        route: "/",
        method: _MessageLabel.sent.label,
        logLevel: LogsLevel.trace,
        message: (message is String) ? message : _defaultDisplayedMessage,
      ),
    );

    var isOk = true;
    try {
      _webSocket.sink.add(message);
    } catch (error) {
      _httpLoggingManager.addLog(
        HttpLog.now(
          requestId: clientUuid,
          route: "/",
          method: _MessageLabel.error.label,
          logLevel: LogsLevel.error,
          message:
              "An error occurred when tried to send a message to the WebSocket client: "
              "$clientUuid",
        ),
      );
      isOk = false;
    }

    return isOk;
  }

  /// {@macro act_websocket_core.MixinWsMsgParserService.onRawMessageReceived}
  ///
  /// Can be overridden in the derived class to react to the received messages.
  @protected
  @override
  // The message received can be string or binaries
  // ignore: avoid_annotating_with_dynamic
  Future<void> onRawMessageReceived(dynamic message) async {
    await super.onRawMessageReceived(message);

    _httpLoggingManager.addLog(
      HttpLog.now(
        requestId: clientUuid,
        route: "/",
        method: _MessageLabel.received.label,
        logLevel: LogsLevel.trace,
        message: (message is String) ? message : _defaultDisplayedMessage,
      ),
    );
  }

  /// Called when the WebSocket channel is closed, to dispose the service
  Future<void> _onWebSocketClosed() => disposeLifeCycle();

  /// Called when an error occurred on the WebSocket channel
  Future<void> _onWebSocketCloseError(Object error, StackTrace stackTrace) async {
    _httpLoggingManager.addLog(
      HttpLog.now(
        requestId: clientUuid,
        route: "/",
        method: _MessageLabel.error.label,
        logLevel: LogsLevel.warn,
        message: "WebSocket client: $clientUuid an error occurred $error",
      ),
    );

    return disposeLifeCycle();
  }

  /// Close the sink of the WebSocket channel.
  ///
  /// The WebSocket only accepts the normal closure and the codes an application defines itself:
  /// the ones the protocol reserves are refused, "going away" included.
  ///
  /// If the sink can't be closed, the error is logged and the method returns normally, so the
  /// service can go on with its disposal.
  Future<void> _closeSink() async {
    try {
      await _webSocket.sink.close(status.normalClosure);
    } catch (error) {
      _httpLoggingManager.addLog(
        HttpLog.now(
          requestId: clientUuid,
          route: "/",
          method: _MessageLabel.error.label,
          logLevel: LogsLevel.warn,
          message: "Failed to close the WebSocket of the client: $clientUuid, $error",
        ),
      );
    }
  }

  /// {@macro act_foundation.MixinWithLifeCycleDispose.disposeLifeCycle}
  @override
  Future<void> disposeLifeCycle() async {
    isClosed = true;
    _httpLoggingManager.addLog(
      HttpLog.now(
        requestId: clientUuid,
        route: "/",
        method: "/",
        logLevel: LogsLevel.debug,
        message: "WebSocket client: $clientUuid stop listening",
      ),
    );
    await _onMessageSub?.cancel();
    await _closeSink();
    _onClose(clientUuid);

    return super.disposeLifeCycle();
  }
}

/// The label which tells in the HTTP logs what happened to a message of a WebSocket channel.
enum _MessageLabel {
  /// A message received from the WebSocket client
  received("RECEIVED"),

  /// A message sent to the WebSocket client
  sent("SENT"),

  /// A problem occurred on the WebSocket channel
  error("ERROR");

  /// The text written in the HTTP logs
  final String label;

  /// Enum constructor
  const _MessageLabel(this.label);
}
