// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_app_life_cycle_manager/act_app_life_cycle_manager.dart';
import 'package:act_ble_manager/act_ble_manager.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_halo_abstract/act_halo_abstract.dart';
import 'package:act_halo_ble_layer/act_halo_ble_layer.dart';
import 'package:act_permissions_manager/act_permissions_manager.dart';
import 'package:act_platform_manager/act_platform_manager.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reactive_ble_platform_interface/reactive_ble_platform_interface.dart';

import 'fakes/fake_halo_ble.dart';

/// Builds the permissions manager of an application, as the application initializes it.
Future<PermissionsManager> _anInitializedPermissionsManager() async {
  final manager = PermissionsManager();
  await manager.initLifeCycle();

  return manager;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// The time the tests wait for a device which answers nothing.
  const aShortTimeout = Duration(milliseconds: 20);

  late FakeGlobalManager globalManager;
  late FakeLogger logger;
  late FakeExternalLogger external;
  late FakeBlePlatform ble;
  late FakeAppLifeCycleManager lifeCycle;
  late BleManager manager;
  late FakeBleConfigManager config;
  late HaloBleConfig halo;
  late HaloBleCompanion companion;

  setUpAll(() => ble = FakeBlePlatform.install());

  setUp(() async {
    ble.reset();
    logger = FakeLogger();
    external = FakeExternalLogger();
    globalManager = FakeGlobalManager.install(logger: logger);
    FakePermissionsPlatform.install();
    lifeCycle = FakeAppLifeCycleManager();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;

    globalGetIt()
      ..registerSingleton<PlatformManager>(FakePlatformManager())
      ..registerSingleton<AppLifeCycleManager>(lifeCycle);

    final permissionsManager = await _anInitializedPermissionsManager();
    globalGetIt().registerSingleton<PermissionsManager>(permissionsManager);

    config = await FakeBleConfigManager.withContent(aBleConf);
    manager = BleManager(confGetter: () => config);
    globalGetIt().registerSingleton<BleManager>(manager);
    await manager.initLifeCycle();
    await ble.tellStatus(BleStatus.ready);
    await manager.checkAndAskPermissions(displayContextualIfNeeded: false);

    halo = aHaloConfig();
    companion = HaloBleCompanion(
      haloBleConfig: halo,
      bleManager: manager,
      parentLogsHelper: external.buildHelper(category: "halo"),
    );
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    await companion.disposeLifeCycle();
    FakeAssets.stop();
    await manager.disposeLifeCycle();
    await config.disposeLifeCycle();
    await lifeCycle.close();
    await globalManager.reset();
  });

  /// The device the companion talks to, once it is handed over.
  Future<BleDevice> aDeviceOfTheCompanion() async {
    final device = await aHaloDevice();
    await companion.onNewHaloBleDevice(device);
    await pumpHalo();

    return device;
  }

  /// Tells the application that the command characteristic of the device answered [value].
  Future<void> theDeviceNotifies(List<int> value) =>
      ble.tellNotification(halo.charJRequestToDeviceCmd.uuid, value);

  /// The bytes the tests write to the device.
  Uint8List someData() => Uint8List.fromList(const [1, 2, 3]);

  group("HaloBleCompanion.logsHelper", () {
    test("logs under a sub category of the logger it is given", () async {
      await companion.onlyWrite(toWriteInto: halo.charJRequestToDeviceCmd, dataToWrite: someData());

      expect(external.records.single.categories, ["halo", "haloBleCompanion"]);
    });

    test("logs under its own category when it is given no logger", () {
      final alone = HaloBleCompanion(haloBleConfig: halo, bleManager: manager);

      expect(alone.logsHelper.categories, ["haloBleCompanion"]);
    });
  });

  group("HaloBleCompanion.disposeLifeCycle", () {
    test("stops listening to the device the companion follows", () async {
      await aDeviceOfTheCompanion();

      await companion.disposeLifeCycle();

      expect(ble.unsubscribed.length, halo.notifiableHaloCharacteristics.length);
    });

    test("forgets the device so that nothing is written to it", () async {
      await aDeviceOfTheCompanion();

      await companion.disposeLifeCycle();

      final error = await companion.onlyWrite(
        toWriteInto: halo.charJRequestToDeviceCmd,
        dataToWrite: someData(),
      );
      expect(error, HaloErrorType.commError);
    });

    test("does nothing when the companion follows no device", () async {
      await expectLater(companion.disposeLifeCycle(), completes);
    });
  });

  group("HaloBleCompanion.onlyWrite", () {
    test("logs an error when there is no device to write to", () async {
      await companion.onlyWrite(toWriteInto: halo.charJRequestToDeviceCmd, dataToWrite: someData());

      expect(external.records.single.level, LogsLevel.error);
    });
  });

  group("HaloBleCompanion.onNewHaloBleDevice", () {
    test("listens to every characteristic the device notifies over", () async {
      await aDeviceOfTheCompanion();

      expect(
        ble.subscribed.map((uuid) => uuid.toString()),
        halo.notifiableHaloCharacteristics.map((char) => char.uuid),
      );
    });

    test("listens to nothing of the characteristics which are only exchange zones", () async {
      await aDeviceOfTheCompanion();

      expect(
        ble.subscribed.map((uuid) => uuid.toString()),
        isNot(contains(halo.charCAttrTmp.uuid)),
      );
    });

    test("listens to nothing when there is no device any more", () async {
      await companion.onNewHaloBleDevice(null);

      expect(ble.subscribed, isEmpty);
    });

    test("logs an error when the notifications of the device can't be subscribed", () async {
      final device = await aHaloDevice(connected: false);

      await companion.onNewHaloBleDevice(device);

      expect(
        external.records.where((record) => "${record.message}".contains("not all subscribed")),
        hasLength(1),
      );
    });

    test("stops listening to the device when it is given up", () async {
      await aDeviceOfTheCompanion();

      await companion.onDisconnection();

      expect(ble.unsubscribed.length, halo.notifiableHaloCharacteristics.length);
    });

    test("stops following the previous device when another one replaces it", () async {
      final previous = await aDeviceOfTheCompanion();
      await aDeviceOfTheCompanion();

      await previous.setConnectionStream(
        Stream.value(
          const ConnectionStateUpdate(
            deviceId: aDeviceId,
            connectionState: DeviceConnectionState.disconnected,
            failure: null,
          ),
        ),
      );
      await pumpHalo();

      // The disconnection of the previous device must not give up the new one
      final error = await companion.onlyWrite(
        toWriteInto: halo.charKRequestToDeviceTmp,
        dataToWrite: someData(),
      );
      expect(error, HaloErrorType.noError);
    });

    test("stops listening to a device which disconnects by itself", () async {
      final device = await aDeviceOfTheCompanion();

      await device.setConnectionStream(
        Stream.value(
          const ConnectionStateUpdate(
            deviceId: aDeviceId,
            connectionState: DeviceConnectionState.disconnected,
            failure: null,
          ),
        ),
      );
      await pumpHalo();

      final error = await companion.onlyWrite(
        toWriteInto: halo.charJRequestToDeviceCmd,
        dataToWrite: someData(),
      );
      expect(error, HaloErrorType.commError);
    });
  });

  group("HaloBleCompanion.onlyWrite", () {
    test("writes what it is asked into the characteristic it is asked", () async {
      await aDeviceOfTheCompanion();

      final result = await companion.onlyWrite(
        toWriteInto: halo.charKRequestToDeviceTmp,
        dataToWrite: someData(),
      );

      expect(result, HaloErrorType.noError);
      expect(ble.written.single.characteristic.toString(), halo.charKRequestToDeviceTmp.uuid);
      expect(ble.written.single.value, const [1, 2, 3]);
    });

    test("writes nothing while there is no device to write to", () async {
      final result = await companion.onlyWrite(
        toWriteInto: halo.charJRequestToDeviceCmd,
        dataToWrite: someData(),
      );

      expect(result, HaloErrorType.commError);
      expect(ble.written, isEmpty);
    });

    test("says that the device could not be written to", () async {
      await aDeviceOfTheCompanion();
      ble.error = Exception("the device is gone");

      final result = await companion.onlyWrite(
        toWriteInto: halo.charJRequestToDeviceCmd,
        dataToWrite: someData(),
      );

      expect(result, HaloErrorType.commError);
    });
  });

  group("HaloBleCompanion.writeAndWaitNotifResult", () {
    test("answers what the device notified after the writing", () async {
      await aDeviceOfTheCompanion();

      final answer = companion.writeAndWaitNotifResult(
        toWriteInto: halo.charKRequestToDeviceTmp,
        dataToWrite: someData(),
        toWaitNotifyFrom: halo.charJRequestToDeviceCmd,
      );
      await pumpHalo();
      await theDeviceNotifies(const [4, 5]);

      final result = await answer;

      expect(result.status, HaloErrorType.noError);
      expect(result.value, const [4, 5]);
    });

    test("writes nothing while there is no device to write to", () async {
      final result = await companion.writeAndWaitNotifResult(
        toWriteInto: halo.charJRequestToDeviceCmd,
        dataToWrite: someData(),
        toWaitNotifyFrom: halo.charJRequestToDeviceCmd,
      );

      expect(result.status, HaloErrorType.commError);
      expect(result.value, isNull);
    });

    test("waits for nothing of a characteristic the application does not listen to", () async {
      await aDeviceOfTheCompanion();
      await halo.charJRequestToDeviceCmd.cleanStream();

      final result = await companion.writeAndWaitNotifResult(
        toWriteInto: halo.charJRequestToDeviceCmd,
        dataToWrite: someData(),
        toWaitNotifyFrom: halo.charJRequestToDeviceCmd,
      );

      expect(result.status, HaloErrorType.genericError);
      expect(ble.written, isEmpty);
    });

    test("waits for nothing of a device which could not be written to", () async {
      await aDeviceOfTheCompanion();
      ble.error = Exception("the device is gone");

      final result = await companion.writeAndWaitNotifResult(
        toWriteInto: halo.charJRequestToDeviceCmd,
        dataToWrite: someData(),
        toWaitNotifyFrom: halo.charJRequestToDeviceCmd,
      );

      expect(result.status, HaloErrorType.commError);
    });

    test("gives up on a device which notifies nothing", () async {
      await aDeviceOfTheCompanion();

      final result = await companion.writeAndWaitNotifResult(
        toWriteInto: halo.charJRequestToDeviceCmd,
        dataToWrite: someData(),
        toWaitNotifyFrom: halo.charJRequestToDeviceCmd,
        timeout: aShortTimeout,
      );

      expect(result.status, HaloErrorType.genericError);
      expect(result.value, isNull);
    });

    test("gives up when the device is lost while it is waited for", () async {
      final device = await aDeviceOfTheCompanion();

      final answer = companion.writeAndWaitNotifResult(
        toWriteInto: halo.charJRequestToDeviceCmd,
        dataToWrite: someData(),
        toWaitNotifyFrom: halo.charJRequestToDeviceCmd,
      );
      await pumpHalo();
      await device.setConnectionStream(
        Stream.value(
          const ConnectionStateUpdate(
            deviceId: aDeviceId,
            connectionState: DeviceConnectionState.disconnected,
            failure: null,
          ),
        ),
      );

      final result = await answer;

      expect(result.status, HaloErrorType.genericError);
      expect(result.value, isNull);
    });
  });
}
