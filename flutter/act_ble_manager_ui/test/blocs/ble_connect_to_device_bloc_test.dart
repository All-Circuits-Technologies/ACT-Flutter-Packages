// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_app_life_cycle_manager/act_app_life_cycle_manager.dart';
import 'package:act_ble_manager/act_ble_manager.dart';
import 'package:act_ble_manager_ui/act_ble_manager_ui.dart';
import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_permissions_manager/act_permissions_manager.dart';
import 'package:act_platform_manager/act_platform_manager.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reactive_ble_platform_interface/reactive_ble_platform_interface.dart';

import '../fakes/fake_ble_ui.dart';

/// Builds the permissions manager of an application, as the application initializes it.
Future<PermissionsManager> _anInitializedPermissionsManager() async {
  final manager = PermissionsManager();
  await manager.initLifeCycle();

  return manager;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeGlobalManager globalManager;
  late FakeBlePlatform ble;
  late FakeAppLifeCycleManager lifeCycle;
  late FakeBleManagerWithGatt manager;
  late FakeBleConfigManager config;

  setUpAll(() => ble = FakeBlePlatform.install());

  setUp(() async {
    ble.reset();
    globalManager = FakeGlobalManager.install();
    FakePermissionsPlatform.install();
    lifeCycle = FakeAppLifeCycleManager();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;

    globalGetIt()
      ..registerSingleton<PlatformManager>(FakePlatformManager())
      ..registerSingleton<AppLifeCycleManager>(lifeCycle);

    final permissionsManager = await _anInitializedPermissionsManager();
    globalGetIt().registerSingleton<PermissionsManager>(permissionsManager);

    config = await FakeBleConfigManager.withContent(aBleConf);
    manager = FakeBleManagerWithGatt(confGetter: () => config);
    globalGetIt().registerSingleton<BleManager>(manager);
    await manager.initLifeCycle();
    await ble.tellStatus(BleStatus.ready);
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    FakeAssets.stop();
    await manager.disposeLifeCycle();
    await config.disposeLifeCycle();
    await lifeCycle.close();
    await globalManager.reset();
  });

  /// The bloc of a page which connects the application to a device.
  Future<BleConnectToDeviceBloc> aBloc({VoidCallback? onLowLevelConnect}) async {
    final bloc = BleConnectToDeviceBloc(onLowLevelConnectionCallback: onLowLevelConnect);
    addTearDown(bloc.close);
    await pumpEventQueue();

    return bloc;
  }

  /// A device of the application, as the scanning answers it.
  BleScannedDevice aScannedDevice({String id = aDeviceId}) =>
      BleScannedDevice(aDiscoveredDevice(id: id));

  /// Has the page ask for [device] to be connected.
  Future<void> chooseDevice(BleConnectToDeviceBloc bloc, BleScannedDevice device) async {
    bloc.add(ChooseDeviceToConnectToEvent(deviceToConnectTo: device));
    await pumpEventQueue();
  }

  group("BleConnectToDeviceBloc", () {
    test("knows no device before the page asks for one", () async {
      final bloc = await aBloc();

      expect(bloc.state.device, isNull);
      expect(bloc.state.connectionState, DeviceConnectionState.disconnected);
      expect(bloc.state.bondState, BondState.unknown);
      expect(bloc.state.connectionCall.isError, isFalse);
    });

    test("connects to the device the page asked for", () async {
      final bloc = await aBloc();

      await chooseDevice(bloc, aScannedDevice());

      expect(manager.gatt.connected, [aDeviceId]);
      expect(bloc.state.device?.id, aDeviceId);
      expect(bloc.state.connectionCall.loading, isFalse);
      expect(bloc.state.connectionCall.isSuccess, isTrue);
    });

    test("gives the device it connects to a logger under the one of the BLE manager", () async {
      final bloc = await aBloc();
      await chooseDevice(bloc, aScannedDevice());
      manager.logs.clearRecords();

      await bloc.state.device!.setConnectionStream(
        Stream.error(Exception("the connection is lost")),
      );
      await pumpEventQueue();

      expect(manager.logs.records.single.categories, ["ble", "bleDevice"]);
    });

    test("tells the page that the device answered", () async {
      var told = 0;
      final bloc = await aBloc(onLowLevelConnect: () => told++);

      await chooseDevice(bloc, aScannedDevice());

      expect(told, 1);
    });

    test("says that the connection failed when the device refuses it", () async {
      final bloc = await aBloc();
      manager.gatt.connectAnswer = false;

      await chooseDevice(bloc, aScannedDevice());

      expect(bloc.state.connectionCall.isError, isTrue);
      expect(bloc.state.connectionCall.loading, isFalse);
    });

    test("connects nothing again to the device it is already connected to", () async {
      final bloc = await aBloc();
      await chooseDevice(bloc, aScannedDevice());
      manager.gatt.lastDevice = bloc.state.device;

      await chooseDevice(bloc, aScannedDevice());

      expect(manager.gatt.connected.length, 1);
    });

    test("disposes the device it replaces once the new one is connected", () async {
      final bloc = await aBloc();
      await chooseDevice(bloc, aScannedDevice());
      final first = bloc.state.device!;
      final closed = expectLater(first.connectionStateStream, emitsDone);

      await chooseDevice(bloc, aScannedDevice(id: "another-device"));

      await closed;
      expect(bloc.state.device?.id, "another-device");
    });

    test(
      "disposes the device it failed to connect to when it goes back to the connected one",
      () async {
        final connected = BleDevice(aScannedDevice());
        addTearDown(connected.disposeLifeCycle);
        manager.gatt.lastDevice = connected;
        manager.gatt.connectAnswer = false;
        final bloc = await aBloc();
        await chooseDevice(bloc, aScannedDevice(id: "another-device"));
        final closed = expectLater(bloc.state.device!.connectionStateStream, emitsDone);

        await chooseDevice(bloc, aScannedDevice());

        await closed;
        expect(bloc.state.device, connected);
      },
    );

    test("disposes the device it forgets when the page asks for a disconnection", () async {
      final bloc = await aBloc();
      await chooseDevice(bloc, aScannedDevice());
      final closed = expectLater(bloc.state.device!.connectionStateStream, emitsDone);
      // The connection of the BLE manager keeps the device it is connected to
      manager.gatt.lastDevice = null;

      bloc.add(const DisconnectDeviceEvent());

      await closed;
      expect(bloc.state.device, isNull);
    });

    test("disposes the device it created when it is closed", () async {
      final bloc = await aBloc();
      await chooseDevice(bloc, aScannedDevice());
      final closed = expectLater(bloc.state.device!.connectionStateStream, emitsDone);
      // The connection of the BLE manager keeps the device it is connected to
      manager.gatt.lastDevice = null;

      await bloc.close();

      await closed;
    });

    test("tells the page when the device connects", () async {
      final bloc = await aBloc();
      await chooseDevice(bloc, aScannedDevice());

      await bloc.state.device!.setConnectionStream(
        Stream.value(
          const ConnectionStateUpdate(
            deviceId: aDeviceId,
            connectionState: DeviceConnectionState.connected,
            failure: null,
          ),
        ),
      );
      await pumpEventQueue();

      expect(bloc.state.connectionState, DeviceConnectionState.connected);
    });

    test("tells the page when the bond state of the device is updated by an event", () async {
      final bloc = await aBloc();

      bloc.add(const DeviceBondStateUpdatedEvent(bondState: BondState.bonding));
      await pumpEventQueue();

      expect(bloc.state.bondState, BondState.bonding);
    });

    test("tells the page when the device is paired", () async {
      final bloc = await aBloc();
      await chooseDevice(bloc, aScannedDevice());

      bloc.state.device!.bondState = BondState.bonded;
      await pumpEventQueue();

      expect(bloc.state.bondState, BondState.bonded);
    });

    test("says that the page reads the connection while it is loading", () async {
      final bloc = await aBloc();
      await chooseDevice(bloc, aScannedDevice());

      bloc.add(
        const DeviceConnectionStateUpdatedEvent(connectionState: DeviceConnectionState.connecting),
      );
      await pumpEventQueue();

      expect(bloc.state.isLoadingOrConnecting, isTrue);
    });

    test("forgets the device when the page asks for a disconnection", () async {
      final bloc = await aBloc();
      await chooseDevice(bloc, aScannedDevice());

      bloc.add(const DisconnectDeviceEvent());
      await pumpEventQueue();

      expect(bloc.state.device, isNull);
      expect(bloc.state.connectionState, DeviceConnectionState.disconnected);
      expect(bloc.state.bondState, BondState.unknown);
    });

    test("stops following a device it no longer holds", () async {
      final bloc = await aBloc();
      await chooseDevice(bloc, aScannedDevice());
      final device = bloc.state.device!;
      bloc.add(const DisconnectDeviceEvent());
      await pumpEventQueue();

      device.bondState = BondState.bonded;
      await pumpEventQueue();

      expect(bloc.state.bondState, BondState.unknown);
    });
  });

  group("BleConnectToDeviceState", () {
    test("starts with no device, no call and nothing connected", () {
      const state = BleConnectToDeviceState.init();

      expect(state.connectionCall, const AsyncCallStatus<BoolResultStatus>.init());
      expect(state.device, isNull);
      expect(state.bondState, BondState.unknown);
      expect(state.connectionState, DeviceConnectionState.disconnected);
      expect(state.isLoadingOrConnecting, isFalse);
    });

    test("is loading while the connection call is loading", () {
      final state = const BleConnectToDeviceState.init().copyWithConnectionLoading();

      expect(state.connectionCall.loading, isTrue);
      expect(state.isLoadingOrConnecting, isTrue);
    });

    test("is loading while the device is connecting", () {
      final state = const BleConnectToDeviceState.init().copyWithConnectionState(
        connectionState: DeviceConnectionState.connecting,
      );

      expect(state.connectionCall.loading, isFalse);
      expect(state.isLoadingOrConnecting, isTrue);
    });

    test("copies the connection call of the failed connection", () {
      final state = const BleConnectToDeviceState.init()
          .copyWithConnectionLoading()
          .copyWithConnectionResult(result: BoolResultStatus.error);

      expect(state.connectionCall.loading, isFalse);
      expect(state.connectionCall.isError, isTrue);
    });

    test("copies the connection call of the succeeded connection", () {
      final state = const BleConnectToDeviceState.init()
          .copyWithConnectionLoading()
          .copyWithConnectionResult(result: BoolResultStatus.success);

      expect(state.connectionCall.loading, isFalse);
      expect(state.connectionCall.isSuccess, isTrue);
    });

    test("copies the bond state only", () {
      final state = const BleConnectToDeviceState.init().copyWithBondState(
        bondState: BondState.bonded,
      );

      expect(state.bondState, BondState.bonded);
      expect(state.connectionState, DeviceConnectionState.disconnected);
    });

    test("copies the connection state only", () {
      final state = const BleConnectToDeviceState.init().copyWithConnectionState(
        connectionState: DeviceConnectionState.connected,
      );

      expect(state.connectionState, DeviceConnectionState.connected);
      expect(state.bondState, BondState.unknown);
    });

    test("copies the new device with its states and forgets the previous result", () {
      final device = BleDevice(aScannedDevice());
      final failed = const BleConnectToDeviceState.init().copyWithConnectionResult(
        result: BoolResultStatus.error,
      );

      final state = failed.copyWithNewDevice(device: device);

      expect(state.device, same(device));
      expect(state.connectionState, device.connectionState);
      expect(state.bondState, device.bondState);
      expect(state.connectionCall.isError, isFalse);
    });

    test("keeps the loading of the call when it copies the new device", () {
      final device = BleDevice(aScannedDevice());
      final state = const BleConnectToDeviceState.init()
          .copyWithConnectionLoading()
          .copyWithNewDevice(device: device);

      expect(state.connectionCall.loading, isTrue);
    });

    test("forgets the device and its states when it copies to the disconnected state", () {
      final device = BleDevice(aScannedDevice());
      final state = const BleConnectToDeviceState.init()
          .copyWithNewDevice(device: device)
          .copyWithBondState(bondState: BondState.bonded)
          .copyWithConnectionState(connectionState: DeviceConnectionState.connected)
          .copyToDisconnectedState();

      expect(state.device, isNull);
      expect(state.bondState, BondState.unknown);
      expect(state.connectionState, DeviceConnectionState.disconnected);
    });
  });
}
