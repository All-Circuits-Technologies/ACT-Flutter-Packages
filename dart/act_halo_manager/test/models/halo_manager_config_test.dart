// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_test_utility/act_dart_test_utility.dart';
import 'package:act_halo_manager/act_halo_manager.dart';
import 'package:test/test.dart';

import '../fakes/fake_halo.dart';

void main() {
  setUp(FakeGlobalManager.install);

  /// The configuration of an application which reaches its device over one way.
  HaloManagerConfig<FakeHwType> aConfig({int? retryNbBeforeReturningError}) => HaloManagerConfig(
    hardwareLayer: FakeHwTypeHelper.only(
      type: FakeHwType.ble,
      requestToDevice: FakeRequestToDeviceHardware(),
    ),
    requestIdHelper: FakeRequestIdHelper(),
    retryNbBeforeReturningError:
        retryNbBeforeReturningError ?? HaloManagerConfig.defaultRetryNumber,
  );

  group("HaloManagerConfig", () {
    test("asks the device twice before it gives up, unless the application says otherwise", () {
      expect(aConfig().retryNbBeforeReturningError, 2);
    });

    test("asks the device as many times as the application says", () {
      expect(aConfig(retryNbBeforeReturningError: 5).retryNbBeforeReturningError, 5);
    });

    test("is equal to a configuration with the same helpers and retry number", () {
      final hardwareLayer = FakeHwTypeHelper.only(
        type: FakeHwType.ble,
        requestToDevice: FakeRequestToDeviceHardware(),
      );
      final requestIdHelper = FakeRequestIdHelper();

      final config = HaloManagerConfig(
        hardwareLayer: hardwareLayer,
        requestIdHelper: requestIdHelper,
      );
      final same = HaloManagerConfig(
        hardwareLayer: hardwareLayer,
        requestIdHelper: requestIdHelper,
      );

      expect(config, same);
      expect(config.hashCode, same.hashCode);
    });

    test("differs from a configuration which retries another number of times", () {
      final hardwareLayer = FakeHwTypeHelper.only(
        type: FakeHwType.ble,
        requestToDevice: FakeRequestToDeviceHardware(),
      );
      final requestIdHelper = FakeRequestIdHelper();

      final config = HaloManagerConfig(
        hardwareLayer: hardwareLayer,
        requestIdHelper: requestIdHelper,
      );
      final other = HaloManagerConfig(
        hardwareLayer: hardwareLayer,
        requestIdHelper: requestIdHelper,
        retryNbBeforeReturningError: 5,
      );

      expect(config, isNot(other));
    });

    test("gives every configuration a lock of its own", () {
      expect(aConfig().actionMutex, isNot(same(aConfig().actionMutex)));
    });
  });
}
