// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_http_client_manager/act_http_client_manager.dart';
import 'package:test/test.dart';

void main() {
  group("RequestResponse", () {
    test("keeps the status, the answer of the server and the parsed body", () {
      final serverResponse = Response("a body", 200);
      final response = RequestResponse<String>(
        status: RequestStatus.ok,
        response: serverResponse,
        value: "a body",
      );

      expect(response.status, RequestStatus.ok);
      expect(response.isSuccess, isTrue);
      expect(response.response, serverResponse);
      expect(response.value, "a body");
    });

    test("keeps nothing but the status of a request which never reached the server", () {
      const response = RequestResponse<String>(status: RequestStatus.timeoutError);

      expect(response.status, RequestStatus.timeoutError);
      expect(response.isError, isTrue);
      expect(response.canBeRetried, isTrue);
      expect(response.response, isNull);
      expect(response.value, isNull);
    });
  });
}
