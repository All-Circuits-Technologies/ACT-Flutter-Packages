// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_dart_test_utility/act_dart_test_utility.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_websocket_client_manager/act_websocket_client_manager.dart';
import 'package:test/test.dart';

import 'fakes/fake_logs.dart';
import 'fakes/fake_websocket.dart';

/// The time the manager waits before it tries to connect again.
///
/// The tests wait for what the manager tells them rather than for this delay, but a manager which
/// waited the seconds a real one waits would hold the tests for as long.
const _reconnectDelay = Duration(milliseconds: 10);

/// The time an attempt has to connect, in the tests where it can't.
const _shortTimeout = Duration(milliseconds: 100);

void main() {
  late FakeWsServer server;

  setUp(() async {
    FakeGlobalManager.install();
    server = await FakeWsServer.start();
  });

  tearDown(() => server.stop());

  /// Builds the WebSocket manager of an application, and initializes it.
  Future<FakeWsManager> aManager({
    Uri? uri,
    bool startWsAtManagerInit = true,
    bool autoReconnectEnabled = false,
    List<MixinWsMsgParserService> msgParsers = const [],
    List<String> protocols = const [],
    bool logReceivedMsg = false,
    Duration connectTimeout = WsClientManagerConfig.defaultConnectTimeout,
    FakeHeadersGetter? headersGetter,
    FakeChannelFactory? channelFactory,
  }) async {
    final managerConfig = WsClientManagerConfig(
      uri: uri ?? server.uri,
      autoReconnectEnabled: autoReconnectEnabled,
      autoReconnectInitDuration: _reconnectDelay,
      autoReconnectMaxDuration: _reconnectDelay,
      startWsAtManagerInit: startWsAtManagerInit,
      msgParsers: msgParsers,
      protocols: protocols,
      logReceivedMsg: logReceivedMsg,
      connectTimeout: connectTimeout,
    );
    final manager = FakeCustomWsManager(
      managerConfig: managerConfig,
      headersGetter: headersGetter,
      channelFactory: channelFactory,
    );
    await manager.initLifeCycle();
    // The manager is closed before it is disposed, the way an application closes it: a socket
    // which is still open would tell a manager which no longer listens that it went down.
    addTearDown(() async {
      await manager.close();
      await manager.disposeLifeCycle();
    });

    return manager;
  }

  /// Builds a manager which is connected to the server.
  Future<FakeWsManager> aConnectedManager({
    bool autoReconnectEnabled = false,
    List<MixinWsMsgParserService> msgParsers = const [],
  }) async {
    final manager = await aManager(
      startWsAtManagerInit: false,
      autoReconnectEnabled: autoReconnectEnabled,
      msgParsers: msgParsers,
    );
    await manager.tryToConnect();

    return manager;
  }

  group("AbsWebsocketClientBuilder", () {
    test("depends on the logger manager only", () {
      expect(const FakeWsBuilder().dependsOn(), [LoggerManager]);
    });
  });

  group("AbsWebsocketClientManager.initLifeCycle", () {
    test("connects to the server when the application asks it to", () async {
      final manager = await aManager();

      await expectLater(manager.connectionStatusStream, emitsThrough(WsConnectionStatus.connected));
      expect(server.connectionCount, 1);
    });

    test("waits for the application to ask when it was told to", () async {
      final manager = await aManager(startWsAtManagerInit: false);

      expect(manager.connectionStatus, WsConnectionStatus.disconnected);
      expect(server.connectionCount, 0);
    });

    test("initializes every parser of the application", () async {
      final parser = FakeWsParser();

      await aManager(startWsAtManagerInit: false, msgParsers: [parser]);

      expect(parser.initCount, 1);
    });
  });

  group("AbsWebsocketClientManager.tryToConnect", () {
    test("says it connected to the server", () async {
      final manager = await aManager(startWsAtManagerInit: false);

      final isConnected = await manager.tryToConnect();
      expect(isConnected, isTrue);
      expect(manager.connectionStatus, WsConnectionStatus.connected);
    });

    test("tells the application it is connecting and then connected", () async {
      final manager = await aManager(startWsAtManagerInit: false);
      final statuses = <WsConnectionStatus>[];
      final subscription = manager.connectionStatusStream.listen(statuses.add);
      addTearDown(subscription.cancel);

      await manager.tryToConnect();
      await pumpEventQueue();

      expect(statuses, [WsConnectionStatus.connecting, WsConnectionStatus.connected]);
    });

    test("tells each status once, and the getter follows", () async {
      final manager = await aManager(startWsAtManagerInit: false);
      final statuses = <WsConnectionStatus>[];
      final subscription = manager.connectionStatusStream.listen(statuses.add);
      addTearDown(subscription.cancel);

      await manager.tryToConnect();
      await manager.tryToConnect();
      await manager.close();
      await manager.close();
      await pumpEventQueue();

      expect(statuses, [
        WsConnectionStatus.connecting,
        WsConnectionStatus.connected,
        WsConnectionStatus.disconnected,
      ]);
      expect(manager.connectionStatus, WsConnectionStatus.disconnected);
    });

    test("opens no second socket when it is already connected", () async {
      final manager = await aConnectedManager();

      final isConnected = await manager.tryToConnect();
      expect(isConnected, isTrue);
      expect(server.connectionCount, 1);
    });

    test("says it did not connect when nothing answers", () async {
      final manager = await aManager(
        startWsAtManagerInit: false,
        uri: Uri.parse("ws://127.0.0.1:1"),
      );

      final isConnected = await manager.tryToConnect();
      expect(isConnected, isFalse);
      expect(manager.connectionStatus, WsConnectionStatus.disconnected);
    });
  });

  group("AbsWebsocketClientManager.tryToConnect, when the server doesn't answer", () {
    test("gives up once the time to connect has elapsed", () async {
      server.holdHandshakes();
      final manager = await aManager(startWsAtManagerInit: false, connectTimeout: _shortTimeout);

      final isConnected = await manager.tryToConnect();
      expect(isConnected, isFalse);
      expect(manager.connectionStatus, WsConnectionStatus.disconnected);
    });

    test("closes the socket the server opens too late", () async {
      server.holdHandshakes();
      final manager = await aManager(startWsAtManagerInit: false, connectTimeout: _shortTimeout);
      await manager.tryToConnect();
      final closed = expectLater(server.closedStream, emits(1000));

      server.answerHandshakes();

      await closed;
      expect(manager.connectionStatus, WsConnectionStatus.disconnected);
    });

    test("connects again by itself once the server answers", () async {
      server.holdHandshakes();
      final manager = await aManager(
        startWsAtManagerInit: false,
        autoReconnectEnabled: true,
        connectTimeout: _shortTimeout,
      );
      await manager.tryToConnect();
      final connected = expectLater(
        manager.connectionStatusStream,
        emitsThrough(WsConnectionStatus.connected),
      );

      server.answerHandshakes();

      await connected;
    });
  });

  group("AbsWebsocketClientManager.getHeaders", () {
    test("sends no authorization by default", () async {
      await aConnectedManager();

      expect(server.authorizations, [null]);
    });

    test("gives the headers of the opening handshake", () async {
      final manager = await aManager(
        startWsAtManagerInit: false,
        headersGetter: () async => const BoolResultWithRequiredValue(
          status: BoolResultStatus.success,
          value: {"Authorization": "Bearer aToken"},
        ),
      );

      final isConnected = await manager.tryToConnect();
      expect(isConnected, isTrue);
      expect(server.authorizations, ["Bearer aToken"]);
    });

    test("is called again when the manager connects again by itself", () async {
      final tokens = ["aToken", "aRenewedToken"];
      final manager = await aManager(
        startWsAtManagerInit: false,
        autoReconnectEnabled: true,
        headersGetter: () async => BoolResultWithRequiredValue.fromValue(
          value: {"Authorization": "Bearer ${tokens.removeAt(0)}"},
        ),
      );
      await manager.tryToConnect();
      final connectedAgain = expectLater(
        manager.connectionStatusStream,
        emitsInOrder([
          WsConnectionStatus.disconnected,
          WsConnectionStatus.connecting,
          WsConnectionStatus.connected,
        ]),
      );

      await server.closeSockets();
      await connectedAgain;

      expect(server.authorizations, ["Bearer aToken", "Bearer aRenewedToken"]);
    });

    test("fails the attempt without reaching the server when it gives an error", () async {
      final manager = await aManager(
        startWsAtManagerInit: false,
        headersGetter: () async => const ResultWithRequiredValue(status: FakeWsError.aFailure),
      );

      final isConnected = await manager.tryToConnect();
      expect(isConnected, isFalse);
      expect(manager.connectionStatus, WsConnectionStatus.disconnected);
      expect(server.authorizations, isEmpty);
    });

    test("logs the error it gives", () async {
      final logs = await keepLogs();
      final manager = await aManager(
        startWsAtManagerInit: false,
        headersGetter: () async =>
            const ResultWithRequiredValue(status: FakeWsError.aFailure, extraInfo: "a reason"),
      );

      await manager.tryToConnect();

      expect(
        logs.records.map((record) => record.message),
        contains(allOf(contains("FakeWsError.aFailure"), contains("a reason"))),
      );
    });

    test("is called again by the automatic reconnection after it gave an error", () async {
      final answers = <BoolResultWithRequiredValue<Map<String, String>>>[
        const BoolResultWithRequiredValue.error(),
        const BoolResultWithRequiredValue(status: BoolResultStatus.success, value: {}),
      ];
      final manager = await aManager(
        startWsAtManagerInit: false,
        autoReconnectEnabled: true,
        headersGetter: () async => answers.removeAt(0),
      );
      final connected = expectLater(
        manager.connectionStatusStream,
        emitsThrough(WsConnectionStatus.connected),
      );

      await manager.tryToConnect();

      await connected;
    });

    test("has the time of the attempt to answer, and opens no socket afterwards", () async {
      final headers = Completer<BoolResultWithRequiredValue<Map<String, String>>>();
      final manager = await aManager(
        startWsAtManagerInit: false,
        connectTimeout: _shortTimeout,
        headersGetter: () => headers.future,
      );

      final isConnected = await manager.tryToConnect();
      headers.complete(
        const BoolResultWithRequiredValue(status: BoolResultStatus.success, value: {}),
      );
      await pumpEventQueue();

      expect(isConnected, isFalse);
      expect(server.authorizations, isEmpty);
    });
  });

  group("AbsWebsocketClientManager.createChannel", () {
    test("receives the address, the headers and the protocols of the attempt", () async {
      final calls = <(Uri, Map<String, String>, Iterable<String>?)>[];
      final manager = await aManager(
        startWsAtManagerInit: false,
        protocols: ["aProtocol"],
        headersGetter: () async => const BoolResultWithRequiredValue(
          status: BoolResultStatus.success,
          value: {"aHeader": "aValue"},
        ),
        channelFactory: (uri, headers, protocols) async {
          calls.add((uri, headers, protocols));
          return BoolResultWithRequiredValue.fromValue(value: WebSocketChannel.connect(uri));
        },
      );

      final isConnected = await manager.tryToConnect();
      expect(isConnected, isTrue);
      expect(calls, hasLength(1));
      expect(calls.single.$1, server.uri);
      expect(calls.single.$2, {"aHeader": "aValue"});
      expect(calls.single.$3, ["aProtocol"]);
    });

    test("fails the connection when it gives an error", () async {
      final manager = await aManager(
        startWsAtManagerInit: false,
        channelFactory: (uri, headers, protocols) async =>
            const ResultWithRequiredValue(status: FakeWsError.aFailure),
      );

      final isConnected = await manager.tryToConnect();
      expect(isConnected, isFalse);
      expect(manager.connectionStatus, WsConnectionStatus.disconnected);
    });

    test("logs the error it gives", () async {
      final logs = await keepLogs();
      final manager = await aManager(
        startWsAtManagerInit: false,
        channelFactory: (uri, headers, protocols) async =>
            const ResultWithRequiredValue(status: FakeWsError.aFailure, extraInfo: "a reason"),
      );

      await manager.tryToConnect();

      expect(
        logs.records.map((record) => record.message),
        contains(allOf(contains("FakeWsError.aFailure"), contains("a reason"))),
      );
    });

    test("gives an error when the address isn't the one of a WebSocket", () async {
      final logs = await keepLogs();
      final manager = await aManager(
        startWsAtManagerInit: false,
        uri: Uri.parse("http://127.0.0.1"),
      );

      final isConnected = await manager.tryToConnect();

      expect(isConnected, isFalse);
      expect(
        logs.records.map((record) => record.message),
        contains(allOf(contains("Can't create the channel"), contains("Unsupported URL scheme"))),
      );
    });

    test("fails the connection when it throws", () async {
      final manager = await aManager(
        startWsAtManagerInit: false,
        channelFactory: (uri, headers, protocols) async => throw StateError("no channel"),
      );

      final isConnected = await manager.tryToConnect();
      expect(isConnected, isFalse);
      expect(manager.connectionStatus, WsConnectionStatus.disconnected);
    });

    test("logs what it throws", () async {
      final logs = await keepLogs();
      final manager = await aManager(
        startWsAtManagerInit: false,
        channelFactory: (uri, headers, protocols) async => throw StateError("no channel"),
      );

      await manager.tryToConnect();

      expect(logs.records.map((record) => record.message), contains(contains("no channel")));
    });

    test("is called again by the automatic reconnection after it threw", () async {
      var hasThrown = false;
      final manager = await aManager(
        startWsAtManagerInit: false,
        autoReconnectEnabled: true,
        channelFactory: (uri, headers, protocols) async {
          if (!hasThrown) {
            hasThrown = true;
            throw StateError("no channel");
          }

          return BoolResultWithRequiredValue.fromValue(value: WebSocketChannel.connect(uri));
        },
      );
      final connected = expectLater(
        manager.connectionStatusStream,
        emitsInOrder([
          WsConnectionStatus.connecting,
          WsConnectionStatus.disconnected,
          WsConnectionStatus.connecting,
          WsConnectionStatus.connected,
        ]),
      );

      await manager.tryToConnect();
      await connected;

      expect(server.connectionCount, 1);
    });

    test("has the channel it gives too late closed", () async {
      final channel = Completer<BoolResultWithRequiredValue<WebSocketChannel>>();
      final manager = await aManager(
        startWsAtManagerInit: false,
        connectTimeout: _shortTimeout,
        channelFactory: (uri, headers, protocols) => channel.future,
      );
      final isConnected = await manager.tryToConnect();
      final closed = expectLater(server.closedStream, emits(1000));

      channel.complete(
        BoolResultWithRequiredValue.fromValue(value: WebSocketChannel.connect(server.uri)),
      );

      await closed;
      expect(isConnected, isFalse);
      expect(manager.connectionStatus, WsConnectionStatus.disconnected);
    });
  });

  group("AbsWebsocketClientManager.sendMessage", () {
    test("sends the message to the server", () async {
      final manager = await aConnectedManager();
      final sent = expectLater(server.receivedStream, emits("a message"));

      final isSent = await manager.sendMessage("a message");
      expect(isSent, isTrue);

      await sent;
    });

    test("sends nothing while it is not connected", () async {
      final manager = await aManager(startWsAtManagerInit: false);

      final isSent = await manager.sendMessage("a message");
      expect(isSent, isFalse);
      expect(server.received, isEmpty);
    });
  });

  group("AbsWebsocketClientManager.receivedMsgsStream", () {
    test("carries the messages the server sent", () async {
      final manager = await aConnectedManager();
      final received = expectLater(manager.receivedMsgsStream, emits("a message"));

      server.send("a message");

      await received;
    });

    test("hands every message to the parsers of the application", () async {
      final parser = FakeWsParser();
      final manager = await aConnectedManager(msgParsers: [parser]);
      final received = expectLater(manager.receivedMsgsStream, emits("a message"));

      server.send("a message");
      await received;

      expect(parser.messages, ["a message"]);
    });
  });

  group("AbsWebsocketClientManager.close", () {
    test("disconnects from the server", () async {
      final manager = await aConnectedManager();

      await manager.close();

      expect(manager.connectionStatus, WsConnectionStatus.disconnected);
    });

    test("stops sending", () async {
      final manager = await aConnectedManager();

      await manager.close();

      final isSent = await manager.sendMessage("a message");
      expect(isSent, isFalse);
    });

    test("connects again when the application asks for it", () async {
      final manager = await aConnectedManager();
      await manager.close();

      final isConnected = await manager.tryToConnect();
      expect(isConnected, isTrue);
      expect(server.connectionCount, 2);
    });
  });

  group("AbsWebsocketClientManager", () {
    test("goes back to disconnected when the server closes the socket", () async {
      final manager = await aConnectedManager();
      final disconnected = expectLater(
        manager.connectionStatusStream,
        emitsThrough(WsConnectionStatus.disconnected),
      );

      await server.closeSockets();

      await disconnected;
    });

    test("connects again by itself when the application asked it to", () async {
      final manager = await aConnectedManager(autoReconnectEnabled: true);
      final connectedAgain =
          expectLater(
            manager.connectionStatusStream,
            emitsThrough(WsConnectionStatus.disconnected),
          ).then(
            (_) => expectLater(
              manager.connectionStatusStream,
              emitsThrough(WsConnectionStatus.connected),
            ),
          );

      await server.closeSockets();
      await connectedAgain;

      expect(server.connectionCount, 2);
    });

    test("stays disconnected when the application did not ask it to reconnect", () async {
      final manager = await aConnectedManager();
      final disconnected = expectLater(
        manager.connectionStatusStream,
        emitsThrough(WsConnectionStatus.disconnected),
      );

      await server.closeSockets();
      await disconnected;
      await pumpEventQueue();

      expect(server.connectionCount, 1);
    });

    test("stops connecting again once the application closed it", () async {
      final manager = await aConnectedManager(autoReconnectEnabled: true);
      final disconnected = expectLater(
        manager.connectionStatusStream,
        emitsThrough(WsConnectionStatus.disconnected),
      );

      await manager.close();
      await disconnected;
      await pumpEventQueue();

      expect(server.connectionCount, 1);
    });
  });

  group("AbsWebsocketClientManager.disposeLifeCycle", () {
    test("stops telling the application about the messages and the connection", () async {
      final manager = await aManager(startWsAtManagerInit: false);
      final messagesDone = expectLater(manager.receivedMsgsStream, emitsDone);
      final statusDone = expectLater(manager.connectionStatusStream, emitsDone);

      await manager.disposeLifeCycle();

      await messagesDone;
      await statusDone;
    });

    test("closes the connection to the server", () async {
      final manager = await aConnectedManager();
      expect(server.sockets, hasLength(1));

      await manager.disposeLifeCycle();

      // The server forgets a socket once the client closed it
      while (server.sockets.isNotEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });

    test("stops connecting again", () async {
      final manager = await aConnectedManager(autoReconnectEnabled: true);

      await manager.disposeLifeCycle();
      await Future<void>.delayed(_reconnectDelay * 5);

      expect(server.connectionCount, 1);
    });

    test("disposes every parser of the application", () async {
      final parser = FakeWsParser();
      final manager = await aManager(startWsAtManagerInit: false, msgParsers: [parser]);

      await manager.disposeLifeCycle();

      expect(parser.disposeCount, 1);
    });
  });
}
