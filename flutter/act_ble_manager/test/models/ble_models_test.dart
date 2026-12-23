// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_app_life_cycle_manager/act_app_life_cycle_manager.dart';
import 'package:act_ble_manager/act_ble_manager.dart';
import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_permissions_manager/act_permissions_manager.dart';
import 'package:act_platform_manager/act_platform_manager.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes/fake_ble.dart';

/// A characteristic of an application under test which is notified.
class _FakeNotifiedCharacteristic extends AbstractCharacteristicInfo with MixCharInfoNotification {
  /// {@macro act_ble_manager.MixCharInfoNotification.logsHelper}
  @override
  final LogsHelper logsHelper;

  /// Class constructor
  _FakeNotifiedCharacteristic({required this.logsHelper})
    : super(
        name: "a notified one",
        uuid: aCharacteristicUuid.toString(),
        scope: CharacteristicScope.readOnly,
      );
}

/// A characteristic of an application under test.
class _FakeCharacteristicInfo extends AbstractCharacteristicInfo {
  /// Class constructor
  const _FakeCharacteristicInfo({
    required super.name,
    required super.uuid,
    required super.scope,
    super.receiveType,
    super.sendType,
  });
}

/// The result a waiter of a notified characteristic ends with
typedef _Answer = ResultWithStatus<ResponseWaiterStatus, List<int>>;

/// The result of a waiter whose wait was cancelled
const _cancelled = _Answer(status: ResponseWaiterStatus.cancelled);

/// The result of a waiter whose timeout raised
const _timedOut = _Answer(status: ResponseWaiterStatus.timeout);

/// The result of a waiter which got [value] from the device
_Answer _received(List<int> value) => _Answer(status: ResponseWaiterStatus.ok, value: value);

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
  late BleManager manager;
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
    manager = BleManager(confGetter: () => config);
    globalGetIt().registerSingleton<BleManager>(manager);
    await manager.initLifeCycle();
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    FakeAssets.stop();
    await manager.disposeLifeCycle();
    await config.disposeLifeCycle();
    await lifeCycle.close();
    await globalManager.reset();
  });

  group("BleScannedDevice", () {
    test("holds the name and the identifier the device advertised", () {
      final device = BleScannedDevice(aDiscoveredDevice(name: "a named device"));

      expect(device.id, aDeviceId);
      expect(device.name, "a named device");
    });

    test("was last seen when it was scanned", () {
      final before = DateTime.now().toUtc();

      final device = BleScannedDevice(aDiscoveredDevice());

      expect(device.lastSeenTs.isBefore(before), isFalse);
      expect(device.lastSeenTs.isUtc, isTrue);
    });

    test("takes the name of the device when it is scanned again", () {
      final device = BleScannedDevice(aDiscoveredDevice());

      final updated = device.updateFromDiscoveredDevice(aDiscoveredDevice(name: "another name"));

      expect(updated, isTrue);
      expect(device.name, "another name");
    });

    test("logs the refusal with the logger it is given", () {
      final logger = FakeLogger();
      final device = BleScannedDevice(aDiscoveredDevice(name: "a named device"));

      device.updateFromDiscoveredDevice(
        aDiscoveredDevice(id: "another-device", name: "another name"),
        logger: logger,
      );

      expect(logger.records, hasLength(1));
    });

    test("refuses to take the name of another device", () {
      final device = BleScannedDevice(aDiscoveredDevice(name: "a named device"));

      final updated = device.updateFromDiscoveredDevice(
        aDiscoveredDevice(id: "another-device", name: "another name"),
      );

      expect(updated, isFalse);
      expect(device.name, "a named device");
    });
  });

  group("BleScanUpdateStatus", () {
    test("is the same update as one of the same kind on the same device", () {
      final device = BleScannedDevice(aDiscoveredDevice());

      expect(
        BleScanUpdateStatus(BleScanUpdateType.addDevice, device),
        BleScanUpdateStatus(BleScanUpdateType.addDevice, device),
      );
    });

    test("is not the same update as one of another kind", () {
      final device = BleScannedDevice(aDiscoveredDevice());

      expect(
        BleScanUpdateStatus(BleScanUpdateType.addDevice, device),
        isNot(BleScanUpdateStatus(BleScanUpdateType.removeDevice, device)),
      );
    });
  });

  group("BleDevice", () {
    test("holds the name and the identifier of the device which was scanned", () {
      final device = BleDevice(BleScannedDevice(aDiscoveredDevice(name: "a named device")));
      addTearDown(device.disposeLifeCycle);

      expect(device.name, "a named device");
      expect(device.id, aDeviceId);
      expect(device.isError(), isFalse);
    });

    test("tells each connection state once, and the getter follows", () async {
      final device = BleDevice(BleScannedDevice(aDiscoveredDevice()));
      addTearDown(device.disposeLifeCycle);
      final states = <DeviceConnectionState>[];
      device.connectionStateStream.listen(states.add);
      final connection = StreamController<ConnectionStateUpdate>();
      addTearDown(connection.close);
      await device.setConnectionStream(connection.stream);

      for (final state in [
        DeviceConnectionState.connected,
        DeviceConnectionState.connected,
        DeviceConnectionState.disconnected,
      ]) {
        connection.add(
          ConnectionStateUpdate(deviceId: aDeviceId, connectionState: state, failure: null),
        );
      }
      await pumpEventQueue();

      expect(states, [DeviceConnectionState.connected, DeviceConnectionState.disconnected]);
      expect(device.connectionState, DeviceConnectionState.disconnected);
    });

    test("ends the stream of its pairing once it is disposed", () async {
      final device = BleDevice(BleScannedDevice(aDiscoveredDevice()));
      final isDone = expectLater(device.bondStateStream, emitsDone);

      await device.disposeLifeCycle();

      await isDone;
    });

    test("says that a device which stands for nothing is on error", () {
      final device = BleDevice.error();
      addTearDown(device.disposeLifeCycle);

      expect(device.isError(), isTrue);
    });

    test("starts disconnected and knowing nothing of its pairing", () {
      final device = BleDevice(BleScannedDevice(aDiscoveredDevice()));
      addTearDown(device.disposeLifeCycle);

      expect(device.connectionState, DeviceConnectionState.disconnected);
      expect(device.bondState, BondState.unknown);
      expect(device.characteristics, isEmpty);
    });

    test("tells the application when its pairing changes", () async {
      final device = BleDevice(BleScannedDevice(aDiscoveredDevice()));
      addTearDown(device.disposeLifeCycle);
      final states = <BondState>[];
      device.bondStateStream.listen(states.add);

      device
        ..bondState = BondState.bonding
        ..bondState = BondState.bonded;
      await pumpEventQueue();

      expect(states, [BondState.bonding, BondState.bonded]);
    });

    test("says nothing when its pairing did not change", () async {
      final device = BleDevice(BleScannedDevice(aDiscoveredDevice()))..bondState = BondState.bonded;
      addTearDown(device.disposeLifeCycle);
      final states = <BondState>[];
      device.bondStateStream.listen(states.add);

      device.bondState = BondState.bonded;
      await pumpEventQueue();

      expect(states, isEmpty);
    });

    test("holds every characteristic of the services which were discovered", () async {
      final device = BleDevice(BleScannedDevice(aDiscoveredDevice()));
      addTearDown(device.disposeLifeCycle);
      ble.services = [aDiscoveredService()];

      final services = await FlutterReactiveBle().getDiscoveredServices(aDeviceId);
      device.updateServicesAndChar(services);

      expect(device.characteristics.length, 1);
      expect(device.findCharacteristic(aCharacteristicUuid.toString()), isNotNull);
    });

    test("finds no characteristic of an identifier it never discovered", () {
      final device = BleDevice(BleScannedDevice(aDiscoveredDevice()));
      addTearDown(device.disposeLifeCycle);

      expect(device.findCharacteristic("another-characteristic"), isNull);
    });

    test("forgets the characteristics it held when the services are discovered again", () async {
      final device = BleDevice(BleScannedDevice(aDiscoveredDevice()));
      addTearDown(device.disposeLifeCycle);
      ble.services = [aDiscoveredService()];
      final services = await FlutterReactiveBle().getDiscoveredServices(aDeviceId);
      device.updateServicesAndChar(services);

      device.updateServicesAndChar(const []);

      expect(device.characteristics, isEmpty);
    });

    test("tells the application when the device connects", () async {
      final device = BleDevice(BleScannedDevice(aDiscoveredDevice()));
      addTearDown(device.disposeLifeCycle);
      final states = <DeviceConnectionState>[];
      device.connectionStateStream.listen(states.add);

      await device.setConnectionStream(
        Stream.value(
          const ConnectionStateUpdate(
            deviceId: aDeviceId,
            connectionState: DeviceConnectionState.connected,
            failure: null,
          ),
        ),
      );
      await pumpEventQueue();

      expect(states, [DeviceConnectionState.connected]);
      expect(device.connectionState, DeviceConnectionState.connected);
    });

    test("says nothing of the connection of another device", () async {
      final device = BleDevice(BleScannedDevice(aDiscoveredDevice()));
      addTearDown(device.disposeLifeCycle);
      final states = <DeviceConnectionState>[];
      device.connectionStateStream.listen(states.add);

      await device.setConnectionStream(
        Stream.value(
          const ConnectionStateUpdate(
            deviceId: "another-device",
            connectionState: DeviceConnectionState.connected,
            failure: null,
          ),
        ),
      );
      await pumpEventQueue();

      expect(states, isEmpty);
    });

    test("reads a connection which failed as a disconnection", () async {
      final device = BleDevice(BleScannedDevice(aDiscoveredDevice()));
      addTearDown(device.disposeLifeCycle);
      await device.setConnectionStream(
        Stream.value(
          const ConnectionStateUpdate(
            deviceId: aDeviceId,
            connectionState: DeviceConnectionState.connected,
            failure: null,
          ),
        ),
      );
      await pumpEventQueue();

      await device.setConnectionStream(
        Stream.value(
          const ConnectionStateUpdate(
            deviceId: aDeviceId,
            connectionState: DeviceConnectionState.connected,
            failure: GenericFailure<ConnectionError>(
              code: ConnectionError.unknown,
              message: "something went wrong",
            ),
          ),
        ),
      );
      await pumpEventQueue();

      expect(device.connectionState, DeviceConnectionState.disconnected);
    });

    test("says that it is disconnected when it is asked to disconnect", () async {
      final device = BleDevice(BleScannedDevice(aDiscoveredDevice()));
      addTearDown(device.disposeLifeCycle);
      await device.setConnectionStream(
        Stream.value(
          const ConnectionStateUpdate(
            deviceId: aDeviceId,
            connectionState: DeviceConnectionState.connected,
            failure: null,
          ),
        ),
      );
      await pumpEventQueue();

      await device.disconnect();

      expect(device.connectionState, DeviceConnectionState.disconnected);
    });

    test("says that it is disconnected when the plugin fails to disconnect it", () async {
      final device = BleDevice(BleScannedDevice(aDiscoveredDevice()));
      addTearDown(device.disposeLifeCycle);
      // The plugin cancels a connection by a native call, which may fail
      final connection = StreamController<ConnectionStateUpdate>(
        onCancel: () => Future<void>.error(StateError("The native disconnection failed")),
      );
      addTearDown(connection.close);
      await device.setConnectionStream(connection.stream);
      connection.add(
        const ConnectionStateUpdate(
          deviceId: aDeviceId,
          connectionState: DeviceConnectionState.connected,
          failure: null,
        ),
      );
      await pumpEventQueue();

      await device.disconnect();

      expect(device.connectionState, DeviceConnectionState.disconnected);
    });

    test("considers the device as disconnected when its connection stream raises", () async {
      final device = BleDevice(BleScannedDevice(aDiscoveredDevice()));
      addTearDown(device.disposeLifeCycle);
      final connection = StreamController<ConnectionStateUpdate>();
      addTearDown(connection.close);
      await device.setConnectionStream(connection.stream);
      connection.add(
        const ConnectionStateUpdate(
          deviceId: aDeviceId,
          connectionState: DeviceConnectionState.connected,
          failure: null,
        ),
      );
      await pumpEventQueue();

      connection.addError(Exception("the connection is confused"));
      await pumpEventQueue();

      expect(device.connectionState, DeviceConnectionState.disconnected);
    });

    test("does nothing when it is asked to disconnect twice", () async {
      final device = BleDevice(BleScannedDevice(aDiscoveredDevice()));
      addTearDown(device.disposeLifeCycle);

      await device.disconnect();

      expect(device.connectionState, DeviceConnectionState.disconnected);
    });

    test("stops telling the application about itself once it is disposed", () async {
      final device = BleDevice(BleScannedDevice(aDiscoveredDevice()));
      var closed = false;
      device.connectionStateStream.listen(null, onDone: () => closed = true);

      await device.disposeLifeCycle();
      await pumpEventQueue();

      expect(closed, isTrue);
    });
  });

  group("AbstractCharacteristicInfo", () {
    test("holds what an application says of a characteristic", () {
      const info = _FakeCharacteristicInfo(
        name: "a characteristic",
        uuid: "a-uuid",
        scope: CharacteristicScope.readWrite,
        receiveType: int,
        sendType: String,
      );

      expect(info.name, "a characteristic");
      expect(info.uuid, "a-uuid");
      expect(info.scope, CharacteristicScope.readWrite);
      expect(info.receiveType, int);
      expect(info.sendType, String);
    });

    test("says that a characteristic notifies nothing unless it is told otherwise", () {
      const info = _FakeCharacteristicInfo(
        name: "a characteristic",
        uuid: "a-uuid",
        scope: CharacteristicScope.readOnly,
      );

      expect(info.hasNotification, isFalse);
    });
  });

  group("CharacteristicsError", () {
    test("says which of its values are a success", () {
      expect(CharacteristicsError.ok.isSuccess, isTrue);
      expect(CharacteristicsError.genericError.isSuccess, isFalse);
      expect(CharacteristicsError.missAuthorization.isSuccess, isFalse);
    });

    test("says which of its values can be tried again", () {
      expect(CharacteristicsError.ok.canBeRetried, isTrue);
      expect(CharacteristicsError.genericError.canBeRetried, isTrue);
      expect(CharacteristicsError.missAuthorization.canBeRetried, isFalse);
    });
  });

  group("BleDevice.parentLogger", () {
    test("logs under a sub category of the logger it is given", () async {
      final logger = FakeLogger(category: "ble");
      final device = BleDevice(BleScannedDevice(aDiscoveredDevice()), parentLogger: logger);
      addTearDown(device.disposeLifeCycle);

      await device.setConnectionStream(Stream.error(Exception("the connection is lost")));
      await pumpEventQueue();

      expect(logger.records.single.categories, ["ble", "bleDevice"]);
    });
  });

  group("MixCharInfoNotification.logsHelper", () {
    test("logs with the logger of the characteristic", () async {
      final external = FakeExternalLogger();
      final characteristic = _FakeNotifiedCharacteristic(
        logsHelper: external.buildHelper(category: "a characteristic"),
      );

      final waiter = await characteristic.prepareWaitResponse();

      expect(waiter, isNull);
      expect(external.records.single.categories, ["a characteristic"]);
    });

    test("logs the notifications it receives at the trace level", () async {
      final external = FakeExternalLogger();
      final characteristic = _FakeNotifiedCharacteristic(
        logsHelper: external.buildHelper(category: "a characteristic"),
      );
      final notifications = StreamController<List<int>>.broadcast();
      addTearDown(notifications.close);
      await characteristic.onStreamUpdate(notifications.stream, const Stream.empty());
      addTearDown(characteristic.cleanStream);

      notifications.add(const [1, 2, 3]);
      await pumpEventQueue();

      expect(external.recordsAtLevel(LogsLevel.trace).single.message, contains("[1, 2, 3]"));
    });
  });

  group("MixCharInfoNotification.prepareWaitResponse", () {
    late StreamController<List<int>> notifications;
    late StreamController<DeviceConnectionState> deviceStates;
    late FakeExternalLogger external;
    late _FakeNotifiedCharacteristic characteristic;

    /// The time the tests wait for a device which answers nothing.
    const aShortTimeout = Duration(milliseconds: 20);

    setUp(() {
      notifications = StreamController<List<int>>.broadcast();
      deviceStates = StreamController<DeviceConnectionState>.broadcast();
      external = FakeExternalLogger();
      characteristic = _FakeNotifiedCharacteristic(logsHelper: external.buildHelper());
      addTearDown(notifications.close);
      addTearDown(deviceStates.close);
    });

    /// Subscribes the characteristic to the notifications and to the state of the device.
    Future<void> subscribe() async {
      await characteristic.onStreamUpdate(notifications.stream, deviceStates.stream);
      addTearDown(characteristic.cleanStream);
    }

    test("logs an error when the characteristic hasn't subscribed the device", () async {
      await characteristic.prepareWaitResponse();

      expect(external.records.single.level, LogsLevel.error);
    });

    test("waits for nothing of a characteristic it no longer listens to", () async {
      await subscribe();

      await characteristic.cleanStream();

      final waiter = await characteristic.prepareWaitResponse();
      expect(waiter, isNull);
    });

    test("answers the value the device notified", () async {
      await subscribe();
      final waiter = await characteristic.prepareWaitResponse();

      final answer = waiter!.waitResponse();
      notifications.add(const [1, 2, 3]);

      final response = await answer;
      expect(response, _received(const [1, 2, 3]));
    });

    test("answers every waiter of the characteristic with the same value", () async {
      await subscribe();
      final first = await characteristic.prepareWaitResponse();
      final second = await characteristic.prepareWaitResponse();

      final answers = Future.wait([first!.waitResponse(), second!.waitResponse()]);
      notifications.add(const [1]);

      final responses = await answers;
      expect(responses, [
        _received(const [1]),
        _received(const [1]),
      ]);
    });

    test("answers nothing of a value which was notified before the waiting", () async {
      await subscribe();
      notifications.add(const [1, 2, 3]);
      await pumpEventQueue();
      final waiter = await characteristic.prepareWaitResponse();

      final response = await waiter!.waitResponse(timeout: aShortTimeout);
      expect(response, _timedOut);
    });

    test("gives up on a device which answers nothing, and logs an error", () async {
      await subscribe();
      final waiter = await characteristic.prepareWaitResponse();

      final response = await waiter!.waitResponse(timeout: aShortTimeout);
      expect(response, _timedOut);
      expect(external.recordsAtLevel(LogsLevel.error), hasLength(1));
    });

    test("waits for a device as long as it is asked to", () async {
      await subscribe();
      final waiter = await characteristic.prepareWaitResponse();
      var answered = false;

      final answer = waiter!.waitResponse(timeout: null);
      unawaited(answer.then((_) => answered = true));
      await Future.delayed(const Duration(milliseconds: 30));

      expect(answered, isFalse);

      notifications.add(const [1]);

      final response = await answer;
      expect(response, _received(const [1]));
    });

    test("gives up on a device which is disconnecting", () async {
      await subscribe();
      final waiter = await characteristic.prepareWaitResponse();

      final answer = waiter!.waitResponse();
      deviceStates.add(DeviceConnectionState.disconnecting);

      final response = await answer;
      expect(response, _cancelled);
    });

    test("gives up on a device which is disconnected", () async {
      await subscribe();
      final waiter = await characteristic.prepareWaitResponse();

      final answer = waiter!.waitResponse();
      deviceStates.add(DeviceConnectionState.disconnected);

      final response = await answer;
      expect(response, _cancelled);
    });

    test("keeps waiting when the device connects", () async {
      await subscribe();
      final waiter = await characteristic.prepareWaitResponse();

      final answer = waiter!.waitResponse();
      deviceStates.add(DeviceConnectionState.connected);
      notifications.add(const [1]);

      final response = await answer;
      expect(response, _received(const [1]));
    });

    test("gives up when the application stops listening to the characteristic", () async {
      await subscribe();
      final waiter = await characteristic.prepareWaitResponse();

      final answer = waiter!.waitResponse();
      await characteristic.cleanStream();

      final response = await answer;
      expect(response, _cancelled);
    });

    test("gives up when the application listens to the characteristic again", () async {
      await subscribe();
      final waiter = await characteristic.prepareWaitResponse();

      final answer = waiter!.waitResponse();
      await characteristic.onStreamUpdate(notifications.stream, deviceStates.stream);

      final response = await answer;
      expect(response, _cancelled);
    });

    test("answers nothing to a waiting which was given up", () async {
      await subscribe();
      final waiter = await characteristic.prepareWaitResponse();

      final answer = waiter!.waitResponse();
      await waiter.cancel();

      final response = await answer;
      expect(response, _cancelled);
    });

    test("says nothing to the other waiters when one of them is given up", () async {
      await subscribe();
      final given = await characteristic.prepareWaitResponse();
      final kept = await characteristic.prepareWaitResponse();

      final answer = kept!.waitResponse();
      await given!.cancel();
      notifications.add(const [1]);

      final response = await answer;
      expect(response, _received(const [1]));
    });
  });

  group("MixCharInfoNotification.onStreamUpdateAndWaitResponse", () {
    test("gives a waiter which doesn't miss the first notification", () async {
      final notifications = StreamController<List<int>>.broadcast();
      addTearDown(notifications.close);
      final characteristic = _FakeNotifiedCharacteristic(
        logsHelper: FakeExternalLogger().buildHelper(),
      );
      addTearDown(characteristic.cleanStream);

      final waiter = await characteristic.onStreamUpdateAndWaitResponse(
        notifications.stream,
        const Stream.empty(),
      );
      notifications.add(const [4, 5]);

      final response = await waiter.waitResponse();
      expect(response, _received(const [4, 5]));
    });
  });
}
