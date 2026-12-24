// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_websocket_core/act_websocket_core.dart';
import 'package:test/test.dart';

void main() {
  group("WsTokenProtocolUtility.toProtocols", () {
    test("adds the protocol the server can answer with before the encoded token", () {
      expect(WsTokenProtocolUtility.toProtocols(token: "a token"), [
        "act.auth",
        "act.auth.bearer.YSB0b2tlbg",
      ]);
    });

    test("only writes characters a sub protocol accepts", () {
      final protocols = WsTokenProtocolUtility.toProtocols(token: "é/+=, ÿ?>");

      expect(protocols, everyElement(matches(RegExp(r"^[A-Za-z0-9._-]+$"))));
    });
  });

  group("WsTokenProtocolUtility.extractToken", () {
    test("reads the token and leaves the other protocols", () {
      final result = WsTokenProtocolUtility.extractToken([
        "aProtocol",
        "act.auth",
        "act.auth.bearer.YSB0b2tlbg",
      ]);

      expect(result.token, "a token");
      expect(result.otherProtocols, ["aProtocol", "act.auth"]);
    });

    test("reads back any token it wrote", () {
      const token = "é/+=, ÿ?>";

      final result = WsTokenProtocolUtility.extractToken(
        WsTokenProtocolUtility.toProtocols(token: token),
      );

      expect(result.token, token);
    });

    test("finds no token when the protocols carry none", () {
      final result = WsTokenProtocolUtility.extractToken(["aProtocol", "act.auth"]);

      expect(result.token, isNull);
      expect(result.otherProtocols, ["aProtocol", "act.auth"]);
    });

    test("drops a token which can't be decoded", () {
      final result = WsTokenProtocolUtility.extractToken(["act.auth", "act.auth.bearer.a"]);

      expect(result.token, isNull);
      expect(result.otherProtocols, ["act.auth"]);
    });

    test("drops the tokens when there are several", () {
      final result = WsTokenProtocolUtility.extractToken([
        "act.auth",
        "act.auth.bearer.YSB0b2tlbg",
        "act.auth.bearer.YW5vdGhlcg",
      ]);

      expect(result.token, isNull);
      expect(result.otherProtocols, ["act.auth"]);
    });
  });
}
