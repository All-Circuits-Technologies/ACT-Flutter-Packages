// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_test_utility/act_dart_test_utility.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_tb_extender_client/act_tb_extender_client.dart';
import 'package:test/test.dart';

/// A success payload which follows the contract of tb-extender.
Map<String, dynamic> _successBody() => {
  "tbToken": "tb-access-jwt",
  "tbRefreshToken": "tb-refresh-jwt",
  "expiresIn": 3600,
  "user": {"tbUserId": "user-id", "customerId": "customer-id", "email": "user@example.test"},
};

/// Tests of the parsing of the answer of the login of the broker.
void main() {
  late FakeLogger logger;

  setUp(() {
    logger = FakeLogger();
    FakeGlobalManager.install();
  });

  group("BrokerLoginResponse.fromJson", () {
    test("reads the tokens and the user the broker answers", () {
      final response = BrokerLoginResponse.fromJson(_successBody());

      expect(response?.tbToken, "tb-access-jwt");
      expect(response?.tbRefreshToken, "tb-refresh-jwt");
      expect(response?.expiresIn, 3600);
      expect(response?.user.email, "user@example.test");
    });

    test("reads nothing out of a json which misses the tokens", () {
      expect(BrokerLoginResponse.fromJson(const {"expiresIn": 3600}), isNull);
    });

    test("warns with the given logger about a json which misses the tokens", () {
      BrokerLoginResponse.fromJson(const {"expiresIn": 3600}, logger: logger);

      expect(logger.recordsAtLevel(LogsLevel.warn), isNotEmpty);
    });

    test("warns with the given logger about a user it can't read", () {
      final body = _successBody()..["user"] = const {"tbUserId": "user-id"};

      BrokerLoginResponse.fromJson(body, logger: logger);

      expect(logger.recordsAtLevel(LogsLevel.warn), isNotEmpty);
    });
  });
}
