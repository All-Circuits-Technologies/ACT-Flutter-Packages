// SPDX-FileCopyrightText: 2026 Dorian Benech <dorian.benech@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_thingsboard_client/act_thingsboard_client.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tests of the types the barrel of act_thingsboard_client exports
void main() {
  group('act_thingsboard_client', () {
    test('re-exports the request status of the requests it answers with', () {
      expect(RequestStatus.values, isNotEmpty);
    });

    test('exports the types of the telemetry handlers the device values expose', () {
      expect(<ATbTelemetry<dynamic>>[], isEmpty);
      expect(<TbDeviceAttributes>[], isEmpty);
      expect(<TbDeviceTimeSeries>[], isEmpty);
    });

    test('re-exports the claim models of the server', () {
      expect(ClaimResponse.values, isNotEmpty);
      expect(ClaimRequest(secretKey: "a secret"), isA<ClaimRequest>());
      expect(<ClaimResult>[], isA<List<ClaimResult>>());
    });

    test('re-exports the attribute scope of the attributes it reads', () {
      expect(AttributeScope.values, isNotEmpty);
    });

    test('re-exports the models of the server the devices are read with', () {
      expect(DeviceId("a-device").id, "a-device");
      expect(PageLink(10).pageSize, 10);
      expect(<TsKvEntry>[], isEmpty);
      expect(<AttributeKvEntry>[], isEmpty);
    });
  });
}
