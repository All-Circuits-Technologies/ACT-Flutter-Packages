// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_websocket_client_manager/src/utilities/bearer_header_utility.dart';
import 'package:test/test.dart';

void main() {
  group("BearerHeaderUtility.toHeader", () {
    test("writes the token in the authorization header", () {
      expect(BearerHeaderUtility.toHeader(token: "aToken"), {"Authorization": "Bearer aToken"});
    });
  });

  group("BearerHeaderUtility.extractOnlyToken", () {
    test("reads the token whatever the case of the header key is", () {
      final token = BearerHeaderUtility.extractOnlyToken({"authorization": "Bearer aToken"});

      expect(token, "aToken");
    });

    test("reads nothing when there is another header", () {
      final token = BearerHeaderUtility.extractOnlyToken({
        "Authorization": "Bearer aToken",
        "aHeader": "aValue",
      });

      expect(token, isNull);
    });

    test("reads nothing when the only header isn't the authorization", () {
      expect(BearerHeaderUtility.extractOnlyToken({"aHeader": "Bearer aToken"}), isNull);
    });

    test("reads nothing when the authorization isn't a bearer token", () {
      expect(BearerHeaderUtility.extractOnlyToken({"Authorization": "Basic aValue"}), isNull);
    });
  });
}
