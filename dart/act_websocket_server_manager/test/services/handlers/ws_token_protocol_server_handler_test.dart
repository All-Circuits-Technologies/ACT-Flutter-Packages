// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_test_utility/act_dart_test_utility.dart';
import 'package:act_http_server_manager/act_http_server_manager.dart';
import 'package:act_websocket_server_manager/act_websocket_server_manager.dart';
import 'package:test/test.dart';

import '../../fakes/fake_ws_server.dart';

void main() {
  late FakeHttpLogging logging;
  late WsTokenProtocolServerHandler handler;

  setUp(() async {
    FakeGlobalManager.install();
    logging = FakeHttpLogging();
    await logging.initLifeCycle();
    handler = WsTokenProtocolServerHandler(httpLoggingManager: logging);
  });

  /// Gives the handler a request which holds [headers], and returns the one it goes on with.
  Future<Request> handle(Map<String, String> headers) async {
    final request = Request("GET", Uri.parse("http://a.host/"), headers: headers);
    final result = await handler.beforeHandler(request: request);
    expect(result.forceResponse, isNull);

    return result.overrideRequest ?? request;
  }

  group("WsTokenProtocolServerHandler.beforeHandler", () {
    test("moves the token of the sub protocols to the authorization header", () async {
      final request = await handle({
        "Sec-WebSocket-Protocol": "aProtocol, act.auth, act.auth.bearer.YSB0b2tlbg",
      });

      expect(request.headers["Authorization"], "Bearer a token");
      expect(request.headers["Sec-WebSocket-Protocol"], "aProtocol, act.auth");
    });

    test("keeps the authorization header the client sent", () async {
      final request = await handle({
        "Authorization": "Bearer anotherToken",
        "Sec-WebSocket-Protocol": "act.auth, act.auth.bearer.YSB0b2tlbg",
      });

      expect(request.headers["Authorization"], "Bearer anotherToken");
    });

    test("leaves a request without a token as it is", () async {
      final request = await handle({"Sec-WebSocket-Protocol": "aProtocol"});

      expect(request.headers["Authorization"], isNull);
      expect(request.headers["Sec-WebSocket-Protocol"], "aProtocol");
      expect(logging.messages, isEmpty);
    });

    test("writes that the token can't be read", () async {
      final request = await handle({"Sec-WebSocket-Protocol": "act.auth, act.auth.bearer.a"});

      expect(request.headers["Authorization"], isNull);
      expect(logging.messages, hasLength(1));
    });
  });
}
