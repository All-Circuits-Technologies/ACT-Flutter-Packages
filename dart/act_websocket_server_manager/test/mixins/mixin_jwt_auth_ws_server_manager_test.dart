// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_test_utility/act_dart_test_utility.dart';
import 'package:act_http_server_manager/act_http_server_manager.dart';
import 'package:act_websocket_core/act_websocket_core.dart';
import 'package:act_websocket_server_manager/act_websocket_server_manager.dart';
import 'package:test/test.dart';
import 'package:web_socket_channel/io.dart';

import '../fakes/fake_jwt_ws_server.dart';
import '../fakes/fake_ws_server.dart';

/// The configuration of the server of the tests, on a port the machine chooses.
const _config = HttpServerConfig(serverName: "a server", hostname: "127.0.0.1", port: 0);

void main() {
  late FakeHttpLogging logging;
  late FakeJwtHandler jwtHandler;
  late FakeWsApiService service;
  late Uri uri;

  setUp(() async {
    FakeGlobalManager.install();
    logging = FakeHttpLogging();
    await logging.initLifeCycle();
    jwtHandler = FakeJwtHandler(logsHelper: FakeExternalLogger().buildHelper(category: "jwt"));
    await jwtHandler.initHandler();
    service = FakeWsApiService(
      httpLoggingManager: logging,
      config: _config,
      websocketConfig: const WebsocketServerConfig(protocols: ["aProtocol"]),
    );
    final manager = FakeJwtWsServerManager(
      serverConfig: _config,
      logging: logging,
      service: service,
      jwtHandler: jwtHandler,
    );
    await manager.initLifeCycle();
    addTearDown(manager.disposeLifeCycle);
    final started = logging.messages.firstWhere((message) => message.contains("started on"));
    uri = Uri.parse("ws://127.0.0.1:${started.split(":").last}");
  });

  /// Connects a client to the server, with [headers] and [protocols] in the opening handshake.
  Future<WebSocketChannel> aClient({Map<String, String>? headers, List<String>? protocols}) async {
    final client = IOWebSocketChannel.connect(uri, headers: headers, protocols: protocols);
    await client.ready;
    addTearDown(() => client.sink.close());

    return client;
  }

  /// Matches the failure of a client the server answered `401` to.
  final throwsUnauthorized = throwsA(
    isA<Exception>().having((error) => error.toString(), "message", contains("401")),
  );

  group("MixinJwtAuthWsServerManager", () {
    test("turns away a client which has no token", () async {
      await expectLater(aClient(), throwsUnauthorized);

      expect(service.opened, isEmpty);
    });

    test("turns away a client whose token isn't valid", () async {
      await expectLater(aClient(headers: {"Authorization": "Bearer aToken"}), throwsUnauthorized);

      expect(service.opened, isEmpty);
    });

    test("gives the token of the headers to the channel of the client", () async {
      final token = await jwtHandler.signToken("a value");

      await aClient(headers: {"Authorization": "Bearer $token"});

      expect(service.opened.single.jwt?.payload, containsPair("aClaim", "a value"));
    });

    test("gives each client its own token", () async {
      final firstToken = await jwtHandler.signToken("first");
      final secondToken = await jwtHandler.signToken("second");

      await aClient(headers: {"Authorization": "Bearer $firstToken"});
      await aClient(headers: {"Authorization": "Bearer $secondToken"});

      final claims = service.opened.map((channel) => (channel.jwt!.payload as Map)["aClaim"]);
      expect(claims, ["first", "second"]);
    });

    test("gives the token of the sub protocols to the channel of the client", () async {
      final token = await jwtHandler.signToken("a value");

      final client = await aClient(protocols: WsTokenProtocolUtility.toProtocols(token: token));

      expect(client.protocol, WsTokenProtocolUtility.authProtocol);
      expect(service.opened.single.jwt?.payload, containsPair("aClaim", "a value"));
      expect(service.opened.single.subProtocol, isNull);
    });

    test("agrees on the protocol of the application when the token comes with it", () async {
      final token = await jwtHandler.signToken("a value");

      final client = await aClient(
        protocols: [
          "aProtocol",
          ...WsTokenProtocolUtility.toProtocols(token: token),
        ],
      );

      expect(client.protocol, "aProtocol");
      expect(service.opened.single.subProtocol, "aProtocol");
    });

    test("turns away a client whose token of the sub protocols isn't valid", () async {
      await expectLater(
        aClient(protocols: WsTokenProtocolUtility.toProtocols(token: "aToken")),
        throwsUnauthorized,
      );
    });
  });
}
