// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_test_utility/act_dart_test_utility.dart';
import 'package:act_websocket_client_manager/act_websocket_client_manager.dart';
import 'package:test/test.dart';

import '../fakes/fake_websocket.dart';

void main() {
  setUp(FakeGlobalManager.install);

  /// The manager of an application which holds [configuration].
  Future<FakeConfiguredWsManager> aManager(String configuration) async {
    final configManager = await FakeWsConfig.withContent(configuration);
    addTearDown(configManager.disposeLifeCycle);

    return FakeConfiguredWsManager(configManager: configManager);
  }

  group("MixinFromConfigWsClientManager.getConfig", () {
    test("connects the way the configuration of the application says", () async {
      final manager = await aManager('''
webSocket:
  client:
    url: ws://a.host:8080
    logReceivedMsg: true
    connectTimeout: 4000
    autoReconnect:
      enable: false
      initDuration: 100
      maxDuration: 2000
''');

      final config = await manager.readConfig();
      expect(
        config,
        WsClientManagerConfig(
          uri: Uri.parse("ws://a.host:8080"),
          autoReconnectEnabled: false,
          autoReconnectInitDuration: const Duration(milliseconds: 100),
          autoReconnectMaxDuration: const Duration(seconds: 2),
          logReceivedMsg: true,
          connectTimeout: const Duration(seconds: 4),
        ),
      );
    });

    test("uses the default values for a configuration which only names the server", () async {
      final manager = await aManager("webSocket:\n  client:\n    url: ws://a.host:8080");

      final config = await manager.readConfig();
      expect(config, WsClientManagerConfig(uri: Uri.parse("ws://a.host:8080")));
    });

    test("crashes when the configuration names no server", () async {
      final manager = await aManager("webSocket:\n  client:\n    logReceivedMsg: true");

      await expectLater(manager.readConfig(), throwsA(isA<Error>()));
    });
  });
}
