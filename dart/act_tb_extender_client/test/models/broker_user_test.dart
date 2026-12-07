// SPDX-FileCopyrightText: 2026 Dorian Benech <dorian.benech@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_test_utility/act_dart_test_utility.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_tb_extender_client/act_tb_extender_client.dart';
import 'package:test/test.dart';

import '../fakes/fake_jwt.dart';

void main() {
  setUpAll(FakeGlobalManager.install);

  group("BrokerUser.tryFromTbToken", () {
    test("reads the user a ThingsBoard token names", () {
      final token = fakeJwt({
        "sub": "ada@example.test",
        "userId": "user-id",
        "customerId": "customer-id",
        "firstName": "Ada",
      });

      expect(
        BrokerUser.tryFromTbToken(token),
        const BrokerUser(
          tbUserId: "user-id",
          customerId: "customer-id",
          email: "ada@example.test",
          firstName: "Ada",
        ),
      );
    });

    test("reads nobody out of a token which misses the user", () {
      expect(BrokerUser.tryFromTbToken(fakeJwt({"sub": "ada@example.test"})), isNull);
    });

    test("reads nobody out of a token which isn't a JWT", () {
      expect(BrokerUser.tryFromTbToken("tb-access"), isNull);
    });
  });

  group("BrokerUser.fromJson", () {
    test("reads the user the broker names", () {
      final user = BrokerUser.fromJson(const {
        "tbUserId": "user-id",
        "customerId": "customer-id",
        "email": "ada@example.test",
        "firstName": "Ada",
      });

      expect(
        user,
        const BrokerUser(
          tbUserId: "user-id",
          customerId: "customer-id",
          email: "ada@example.test",
          firstName: "Ada",
        ),
      );
    });

    test("reads nobody out of a json which misses a mandatory field", () {
      expect(BrokerUser.fromJson(const {"tbUserId": "user-id"}), isNull);
    });

    test("warns with the given logger about a json which misses a mandatory field", () {
      final logger = FakeLogger();

      BrokerUser.fromJson(const {"tbUserId": "user-id"}, logger: logger);

      expect(logger.recordsAtLevel(LogsLevel.warn), isNotEmpty);
    });
  });
}
