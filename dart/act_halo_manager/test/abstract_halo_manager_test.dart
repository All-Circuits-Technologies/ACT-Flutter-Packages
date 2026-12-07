// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_dart_test_utility/act_dart_test_utility.dart';
import 'package:act_halo_abstract/act_halo_abstract.dart';
import 'package:act_halo_manager/act_halo_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:test/test.dart';

import 'fakes/fake_halo.dart';

/// Runs [body] and returns the lines it wrote to the console.
Future<List<String>> _consoleLines(Future<void> Function() body) async {
  final lines = <String>[];

  await runZoned(
    body,
    zoneSpecification: ZoneSpecification(print: (self, parent, zone, line) => lines.add(line)),
  );

  return lines;
}

void main() {
  setUp(FakeGlobalManager.install);

  /// The configuration of an application which reaches its device over one way.
  ({HaloManagerConfig<FakeHwType> config, FakeRequestToDeviceHardware device}) aConfig() {
    final device = FakeRequestToDeviceHardware();

    return (
      config: HaloManagerConfig<FakeHwType>(
        hardwareLayer: FakeHwTypeHelper.only(type: FakeHwType.ble, requestToDevice: device),
        requestIdHelper: FakeRequestIdHelper(),
      ),
      device: device,
    );
  }

  group("AbstractHaloBuilder", () {
    test("depends on the logger manager", () {
      expect(FakeHaloBuilder(FakeHaloManager.new).dependsOn(), [LoggerManager]);
    });
  });

  group("AbstractHaloManager.initLifeCycle", () {
    test("keeps the configuration the application built", () async {
      final (:config, device: _) = aConfig();
      final manager = FakeHaloManager(config: config);

      await manager.initLifeCycle();

      expect(manager.haloManagerConfig, config);
    });

    test("builds the feature which asks the device", () async {
      final (:config, device: _) = aConfig();
      final manager = FakeHaloManager(config: config);

      await manager.initLifeCycle();

      expect(manager.requestToDeviceFeature.haloManagerConfig, config);
    });

    test("uses the feature the application built when it built one", () async {
      final (:config, device: _) = aConfig();
      final feature = HaloRequestToDeviceFeature<FakeHwType>(haloManagerConfig: config);
      final manager = FakeHaloManager(config: config, ownFeature: feature);

      await manager.initLifeCycle();

      expect(manager.requestToDeviceFeature, feature);
    });

    test("throws when the application could not build a configuration", () async {
      final manager = FakeHaloManager();

      await expectLater(manager.initLifeCycle(), throwsA(isA<ActHaloManagerInitException>()));
    });

    test("logs an error, under its own category, when the configuration can't be built", () async {
      final manager = FakeHaloManager();

      final lines = await _consoleLines(
        () => expectLater(manager.initLifeCycle(), throwsA(isA<ActHaloManagerInitException>())),
      );

      expect(lines.single, allOf(contains("[error]"), contains("[halo]")));
    });

    test("owns a logger of its own category", () async {
      final (:config, device: _) = aConfig();
      final manager = FakeHaloManager(config: config);

      await manager.initLifeCycle();

      expect(manager.logsHelper.categories, ["halo"]);
    });

    test("gives the feature a sub logger of its own logger", () async {
      final (:config, device: _) = aConfig();
      final manager = FakeHaloManager(config: config);
      await manager.initLifeCycle();

      final lines = await _consoleLines(
        () => manager.requestToDeviceFeature.callFunction(
          hardwareType: FakeHwType.serial,
          request: HaloRequestParamsPacket.voidParams(requestId: FakeRequestId.readTemperature),
        ),
      );

      expect(lines.single, allOf(contains("[error]"), contains("[halo/haloFeature]")));
    });
  });

  group("AbstractHaloManager.disposeLifeCycle", () {
    test("closes the way the application reaches its device", () async {
      final (:config, :device) = aConfig();
      final manager = FakeHaloManager(config: config);
      await manager.initLifeCycle();

      await manager.disposeLifeCycle();

      expect(device.isClosed, isTrue);
    });

    test("closes nothing when the application could not build a configuration", () async {
      final manager = FakeHaloManager();
      await expectLater(manager.initLifeCycle(), throwsA(isA<ActHaloManagerInitException>()));

      await expectLater(manager.disposeLifeCycle(), completes);
    });
  });
}
