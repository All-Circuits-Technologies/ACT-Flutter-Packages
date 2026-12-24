// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_websocket_client_manager/act_websocket_client_manager.dart';
import 'package:test/test.dart';

import '../fakes/fake_websocket.dart';

/// The configuration of an application which talks to a server on the loopback.
///
/// None of its values is the default one, so a copy which loses a value differs from it.
final _config = WsClientManagerConfig(
  uri: Uri.parse("ws://a.host:8080"),
  autoReconnectEnabled: false,
  autoReconnectInitDuration: const Duration(milliseconds: 100),
  autoReconnectMaxDuration: const Duration(seconds: 2),
  startWsAtManagerInit: false,
  msgParsers: [FakeWsParser()],
  protocols: const ["a protocol"],
  logReceivedMsg: true,
  connectTimeout: const Duration(seconds: 4),
);

void main() {
  group("WsClientManagerConfig.copyWith", () {
    test("keeps the values the caller did not give", () {
      expect(_config.copyWith(), _config);
    });

    test("replaces the values the caller gave", () {
      final copy = _config.copyWith(
        uri: Uri.parse("ws://another.host"),
        autoReconnectEnabled: true,
        logReceivedMsg: false,
        connectTimeout: const Duration(seconds: 5),
      );

      expect(copy.uri, Uri.parse("ws://another.host"));
      expect(copy.autoReconnectEnabled, isTrue);
      expect(copy.logReceivedMsg, isFalse);
      expect(copy.connectTimeout, const Duration(seconds: 5));
      expect(copy.autoReconnectMaxDuration, _config.autoReconnectMaxDuration);
    });

    test("replaces the protocols and the parsers the caller gave", () {
      final parser = FakeWsParser();

      final copy = _config.copyWith(protocols: const ["another protocol"], msgParsers: [parser]);

      expect(copy.protocols, ["another protocol"]);
      expect(copy.msgParsers, [parser]);
    });
  });

  group("WsClientManagerConfig", () {
    test("only needs the address of the server", () {
      final config = WsClientManagerConfig(uri: Uri.parse("ws://a.host"));

      expect(config.autoReconnectEnabled, isTrue);
      expect(config.autoReconnectInitDuration, const Duration(milliseconds: 500));
      expect(config.autoReconnectMaxDuration, const Duration(seconds: 3));
      expect(config.startWsAtManagerInit, isTrue);
      expect(config.msgParsers, isEmpty);
      expect(config.protocols, isEmpty);
      expect(config.logReceivedMsg, isFalse);
      expect(config.connectTimeout, const Duration(seconds: 10));
    });

    test("tells two configurations which differ apart", () {
      expect(_config, isNot(_config.copyWith(startWsAtManagerInit: true)));
    });
  });
}
