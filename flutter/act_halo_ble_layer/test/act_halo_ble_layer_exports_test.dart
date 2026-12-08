// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_halo_ble_layer/act_halo_ble_layer.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tests of the types the barrel of act_halo_ble_layer exports
void main() {
  group('act_halo_ble_layer', () {
    test('exports the types of the characteristics the HALO BLE configuration holds', () {
      expect(<CharAAttrNotify>[], isEmpty);
      expect(<CharBAttrCmd>[], isEmpty);
      expect(<CharCAttrTmp>[], isEmpty);
      expect(<CharDInstNotify>[], isEmpty);
      expect(<CharEInstCmd>[], isEmpty);
      expect(<CharFInstTmp>[], isEmpty);
      expect(<CharGRecordNotify>[], isEmpty);
      expect(<CharHRecordCmd>[], isEmpty);
      expect(<CharIRecordTmp>[], isEmpty);
      expect(<CharJRequestToDeviceCmd>[], isEmpty);
      expect(<CharKRequestToDeviceTmp>[], isEmpty);
      expect(<CharLRequestToClientCmd>[], isEmpty);
      expect(<CharMRequestToClientTmp>[], isEmpty);
    });
  });
}
