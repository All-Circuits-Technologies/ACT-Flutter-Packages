// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_test_utility/act_dart_test_utility.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_websocket_client_manager/act_websocket_client_manager.dart';
import 'package:test/test.dart';

import 'fakes/fake_websocket.dart';

void main() {
  setUp(FakeGlobalManager.install);

  group("WebsocketClientDerivedBuilder", () {
    test("depends on the logger manager", () {
      expect(WebsocketClientDerivedBuilder<FakeWsConfig>().dependsOn(), contains(LoggerManager));
    });

    test("depends on the config manager the manager reads when it is initialized", () {
      expect(WebsocketClientDerivedBuilder<FakeWsConfig>().dependsOn(), contains(FakeWsConfig));
    });
  });

  group("WebsocketClientManager.initLifeCycle", () {
    test("connects to the server the config manager names", () async {
      final server = await FakeWsServer.start();
      addTearDown(server.stop);
      final config = await FakeWsConfig.withContent(
        "webSocket:\n  client:\n    url: ${server.uri}",
      );
      addTearDown(config.disposeLifeCycle);
      final manager = WebsocketClientManager(configGetter: () => config);

      await manager.initLifeCycle();
      addTearDown(manager.disposeLifeCycle);

      await expectLater(manager.connectionStatusStream, emitsThrough(WsConnectionStatus.connected));
      expect(server.connectionCount, 1);
    });
  });
}
