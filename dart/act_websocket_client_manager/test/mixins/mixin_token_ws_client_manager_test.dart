// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_test_utility/act_dart_test_utility.dart';
import 'package:act_websocket_client_manager/act_websocket_client_manager.dart';
import 'package:test/test.dart';

import '../fakes/fake_logs.dart';
import '../fakes/fake_token_websocket.dart';
import '../fakes/fake_websocket.dart';

void main() {
  late FakeWsServer server;

  setUp(() async {
    FakeGlobalManager.install();
    server = await FakeWsServer.start();
  });

  tearDown(() => server.stop());

  /// The configuration of a manager which connects when the test asks it to.
  WsClientManagerConfig aConfig() => WsClientManagerConfig(
    uri: server.uri,
    startWsAtManagerInit: false,
    autoReconnectEnabled: false,
  );

  /// Initializes [manager], until the end of the test.
  Future<T> initialized<T extends FakeTokenWsManager>(T manager) async {
    await manager.initLifeCycle();
    addTearDown(manager.disposeLifeCycle);

    return manager;
  }

  /// The manager of an application which answers [tokenResult] when it is asked for its token.
  Future<FakeTokenWsManager> aManager(
    ResultWithRequiredValue<MixinResultStatus, String> tokenResult,
  ) => initialized(FakeTokenWsManager(managerConfig: aConfig(), tokenResult: tokenResult));

  group("MixinTokenWsClientManager", () {
    test("sends the token of the application", () async {
      final manager = await aManager(const BoolResultWithRequiredValue.fromValue(value: "aToken"));

      final isConnected = await manager.tryToConnect();
      expect(isConnected, isTrue);
      expect(server.authorizations, ["Bearer aToken"]);
    });

    test("reads the token again at each attempt", () async {
      final manager = await aManager(const BoolResultWithRequiredValue.fromValue(value: "aToken"));
      await manager.tryToConnect();
      await manager.close();
      manager.tokenResult = const BoolResultWithRequiredValue.fromValue(value: "aRenewedToken");

      await manager.tryToConnect();

      expect(server.authorizations, ["Bearer aToken", "Bearer aRenewedToken"]);
    });

    test("doesn't reach the server without a token", () async {
      final manager = await aManager(const BoolResultWithRequiredValue.fromValue(value: null));

      final isConnected = await manager.tryToConnect();
      expect(isConnected, isFalse);
      expect(server.authorizations, isEmpty);
    });

    test("logs why the application has no token", () async {
      final logs = await keepLogs();
      final manager = await aManager(
        const ResultWithRequiredValue(status: FakeWsError.aFailure, extraInfo: "a reason"),
      );

      await manager.tryToConnect();

      expect(
        logs.records.map((record) => record.message),
        contains(allOf(contains("FakeWsError.aFailure"), contains("a reason"))),
      );
    });
  });

  group("MixinTokenWsClientManager.getTokenHeaders", () {
    test("lets the application send the token in another header", () async {
      final manager = await initialized(
        FakeKeyHeaderWsManager(
          managerConfig: aConfig(),
          tokenResult: const BoolResultWithRequiredValue.fromValue(value: "aToken"),
        ),
      );

      final isConnected = await manager.tryToConnect();
      expect(isConnected, isTrue);
      final headers = server.handshakes.single.headers;
      expect(headers.value(FakeKeyHeaderWsManager.headerKey), "aToken");
      expect(server.authorizations, [null]);
    });

    test("lets the application send the token in the address only", () async {
      final manager = await initialized(
        FakeAddressTokenWsManager(
          managerConfig: aConfig(),
          tokenResult: const BoolResultWithRequiredValue.fromValue(value: "aToken"),
        ),
      );

      final isConnected = await manager.tryToConnect();
      expect(isConnected, isTrue);
      expect(server.handshakes.single.uri.queryParameters, {"token": "aToken"});
      expect(server.authorizations, [null]);
    });
  });
}
