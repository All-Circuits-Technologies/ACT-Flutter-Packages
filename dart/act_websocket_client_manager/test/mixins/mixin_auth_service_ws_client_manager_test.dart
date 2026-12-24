// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_test_utility/act_dart_test_utility.dart';
import 'package:act_shared_auth/act_shared_auth.dart';
import 'package:act_websocket_client_manager/act_websocket_client_manager.dart';
import 'package:test/test.dart';

import '../fakes/fake_logs.dart';
import '../fakes/fake_token_websocket.dart';
import '../fakes/fake_websocket.dart';

/// The tokens of a signed in user.
const _tokens = AuthTokens(accessToken: AuthToken(raw: "aToken"));

void main() {
  late FakeWsServer server;

  setUp(() async {
    FakeGlobalManager.install();
    server = await FakeWsServer.start();
  });

  tearDown(() => server.stop());

  /// The WebSocket manager of an application whose users sign in with [service].
  Future<FakeAuthWsManager> aManager(FakeAuthService service) async {
    final authManager = FakeAuthManager(service: service);
    await authManager.initLifeCycle();
    addTearDown(authManager.disposeLifeCycle);
    final manager = FakeAuthWsManager(
      managerConfig: WsClientManagerConfig(
        uri: server.uri,
        startWsAtManagerInit: false,
        autoReconnectEnabled: false,
      ),
      authGetter: () => authManager,
    );
    await manager.initLifeCycle();
    addTearDown(manager.disposeLifeCycle);

    return manager;
  }

  group("MixinAuthServiceWsClientManager", () {
    test("sends the access token of the signed in user", () async {
      final manager = await aManager(FakeAuthService(tokens: _tokens));

      final isConnected = await manager.tryToConnect();
      expect(isConnected, isTrue);
      expect(server.authorizations, ["Bearer aToken"]);
    });

    test("doesn't reach the server when no user is signed in", () async {
      final manager = await aManager(FakeAuthService());

      final isConnected = await manager.tryToConnect();
      expect(isConnected, isFalse);
      expect(server.authorizations, isEmpty);
    });

    test("doesn't reach the server when the provider fails to give the tokens", () async {
      final manager = await aManager(FakeAuthService(tokens: _tokens, providerFails: true));

      final isConnected = await manager.tryToConnect();
      expect(isConnected, isFalse);
      expect(server.authorizations, isEmpty);
    });

    test("logs why the provider failed to give the tokens", () async {
      final logs = await keepLogs();
      final manager = await aManager(FakeAuthService(providerFails: true));

      await manager.tryToConnect();

      expect(
        logs.records.map((record) => record.message),
        contains(contains("a provider failure")),
      );
    });

    test("doesn't reach the server with a token which has expired", () async {
      final expired = AuthToken(raw: "aToken", expiration: DateTime.utc(2020));
      final manager = await aManager(FakeAuthService(tokens: AuthTokens(accessToken: expired)));

      final isConnected = await manager.tryToConnect();
      expect(isConnected, isFalse);
      expect(server.authorizations, isEmpty);
    });
  });
}
