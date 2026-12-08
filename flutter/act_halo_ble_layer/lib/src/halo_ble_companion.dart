// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';
import 'dart:typed_data';

import 'package:act_ble_manager/act_ble_manager.dart';
import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_halo_abstract/act_halo_abstract.dart';
import 'package:act_halo_ble_layer/src/characteristics/abstract_halo_characteristic.dart';
import 'package:act_halo_ble_layer/src/characteristics/mix_char_notification.dart';
import "package:act_halo_ble_layer/src/data/halo_ble_constants.dart" as halo_ble_constants;
import 'package:act_halo_ble_layer/src/halo_ble_config.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:mutex/mutex.dart';

/// Companion of the HALO BLE hardware layer,
/// This contains useful method to write and read in BLE characteristics
///
/// The application creates the companion and gives it to the `HaloBleHardware`: it owns it, and it
/// calls [disposeLifeCycle] when the companion is no more used. The hardware and its components
/// don't dispose the companion. The companion doesn't dispose the BLE device either: the code which
/// received the device does.
class HaloBleCompanion with MixinWithLifeCycleDispose {
  /// The logger category linked to the companion
  static const _loggerCategory = "haloBleCompanion";

  /// This contains the BLE config
  final HaloBleConfig haloBleConfig;

  /// This is the BLE manager
  final BleManager bleManager;

  /// The logs helper of the companion
  ///
  /// It's a sub logger of the parent logger given to the constructor, or a logger on its own when
  /// there is no parent logger. The hardware layers built on the companion log with sub loggers of
  /// it.
  final LogsHelper logsHelper;

  /// This is the stream subscription for the BLE device state
  StreamSubscription? _bleDeviceState;

  /// This is the current connected, and usable for HALO, BLE device
  BleDevice? _bleDevice;

  /// Mutex used to manage concurrency inside halo BLE companion
  final Mutex _bleMutex;

  /// Class constructor
  ///
  /// `parentLogsHelper` is the logger the companion creates its own logger from (the one of the
  /// HALO manager, for instance); when it's null, the companion logs with a logger which hasn't any
  /// parent.
  HaloBleCompanion({
    required this.haloBleConfig,
    required this.bleManager,
    LogsHelper? parentLogsHelper,
  }) : logsHelper =
           parentLogsHelper?.createSubLogger(subCategory: _loggerCategory) ??
           LogsHelper(category: _loggerCategory),
       _bleMutex = Mutex();

  /// Called when a new HALO BLE device is connected. This manages the subscription to all the
  /// characteristics.
  ///
  /// If [bleDevice] is null, this calls the method [_onUnsafeDisconnection]. It is also called
  /// before a new device replaces the current one.
  ///
  /// If the subscription to the characteristics notifications fails, the device is kept and the
  /// failure is logged as an error.
  Future<void> onNewHaloBleDevice(BleDevice? bleDevice) => _bleMutex.protect(() async {
    if (bleDevice == null) {
      return _onUnsafeDisconnection();
    }

    // The previous device, if there is one, is given up before it is replaced: its subscriptions
    // would otherwise stay alive and disconnect the new device when the previous one disconnects
    await _onUnsafeDisconnection();

    _bleDevice = bleDevice;
    _bleDeviceState = _bleDevice!.connectionStateStream.listen(_onDeviceBleStateUpdate);

    final isSubscribed = await _subscribeToNotifs(bleDevice: bleDevice);
    if (!isSubscribed) {
      logsHelper.e(
        "The HALO BLE device ${bleDevice.name} is kept but its notifications are not all "
        "subscribed, its answers will not reach the application",
      );
    }
  });

  /// Called when the current BLE device [_bleDevice] is disconnected from us
  Future<void> onDisconnection() => _bleMutex.protect(_onUnsafeDisconnection);

  /// Call to write the [dataToWrite] data in the characteristic [toWriteInto]
  /// This method verifies if the current [_bleDevice] is not null
  Future<HaloErrorType> onlyWrite({
    required AbstractHaloCharacteristic toWriteInto,
    required Uint8List dataToWrite,
  }) => _bleMutex.protect(() async {
    if (_bleDevice == null) {
      logsHelper.e("The BLE device isn't connected we can't write data to it");
      return HaloErrorType.commError;
    }

    return _unsafeOnlyWrite(dataToWrite: dataToWrite, toWriteInto: toWriteInto);
  });

  /// Call to write the [dataToWrite] data in the characteristic [toWriteInto], and wait a result
  /// in the [toWaitNotifyFrom] characteristic
  Future<ResultWithRequiredValue<HaloErrorType, Uint8List>> writeAndWaitNotifResult({
    required AbstractHaloCharacteristic toWriteInto,
    required Uint8List dataToWrite,
    required MixCharNotification toWaitNotifyFrom,
    Duration? timeout = halo_ble_constants.maxWaitForResponseDuration,
  }) => _bleMutex.protect(() async {
    if (_bleDevice == null) {
      logsHelper.e("The BLE device isn't connected we can't write data to it");
      return const ResultWithRequiredValue(status: HaloErrorType.commError);
    }

    final waiter = await toWaitNotifyFrom.prepareWaitResponse();

    if (waiter == null) {
      // A problem occurred when tried to prepare the waiting
      return const ResultWithRequiredValue(status: HaloErrorType.genericError);
    }

    final writeResult = await _unsafeOnlyWrite(dataToWrite: dataToWrite, toWriteInto: toWriteInto);

    if (writeResult != HaloErrorType.noError) {
      await waiter.cancel();
      return ResultWithRequiredValue(status: writeResult);
    }

    final result = await waiter.waitResponse(timeout: timeout);

    if (result == null) {
      // The waiter has been cancelled or an error occurred
      return const ResultWithRequiredValue(status: HaloErrorType.genericError);
    }

    return ResultWithRequiredValue(
      status: HaloErrorType.noError,
      value: Uint8List.fromList(result),
    );
  });

  /// Called when the current BLE device [_bleDevice] is disconnected from us
  Future<void> _onUnsafeDisconnection() async {
    if (_bleDevice == null) {
      // Nothing to do
      return;
    }

    final futures = <Future>[_unsubscribeToNotifs()];

    if (_bleDeviceState != null) {
      futures.add(_bleDeviceState!.cancel());
    }

    await Future.wait(futures);

    _bleDeviceState = null;
    _bleDevice = null;
  }

  /// Call to write the [dataToWrite] data in the characteristic [toWriteInto]
  /// This method doesn't verify if the [_bleDevice] is null or not (this has to be done in the
  /// caller method)
  Future<HaloErrorType> _unsafeOnlyWrite({
    required AbstractHaloCharacteristic toWriteInto,
    required Uint8List dataToWrite,
  }) async {
    if (!(await bleManager.bleGattService.writeBleCharacteristic(
      _bleDevice!,
      toWriteInto.uuid,
      dataToWrite,
    )).isSuccess) {
      logsHelper.e(
        "A problem occurred when tried to write in the HALO characteristic: "
        "${toWriteInto.name} (uuid: ${toWriteInto.uuid})",
      );
      return HaloErrorType.commError;
    }

    return HaloErrorType.noError;
  }

  /// Subscribe to the HALO [bleDevice] characteristics notifications
  /// Returns false if a problem occurred in the process
  Future<bool> _subscribeToNotifs({required BleDevice bleDevice}) async {
    for (final charToSub in haloBleConfig.notifiableHaloCharacteristics) {
      final result = await bleManager.bleGattService.subscribeBleNotification(
        bleDevice,
        charToSub.uuid,
      );
      final stream = result.value;

      if (result.isError || stream == null) {
        logsHelper.w(
          "A problem occurred when tried to subscribe to the characteristic: "
          "${charToSub.name} (uuid: ${charToSub.uuid}), in the device: ${bleDevice.name}",
        );
        return false;
      }

      await charToSub.onStreamUpdate(stream, bleDevice.connectionStateStream);
    }

    return true;
  }

  /// Unsubscribe to the HALO [_bleDevice] characteristics notifications
  Future<void> _unsubscribeToNotifs() async {
    final futures = <Future>[];

    for (final charToSub in haloBleConfig.notifiableHaloCharacteristics) {
      futures.add(charToSub.cleanStream());
    }

    await Future.wait(futures);
  }

  /// This method is called when the device connection state of the current [_bleDevice] is updated
  Future<void> _onDeviceBleStateUpdate(DeviceConnectionState state) async {
    if (state == DeviceConnectionState.disconnected ||
        state == DeviceConnectionState.disconnecting) {
      await onDisconnection();
    }
  }

  /// Give the current BLE device up: the subscription to its connection state and the
  /// notifications of the characteristics are released.
  ///
  /// The BLE device itself is not disposed, the code which received it does.
  @override
  Future<void> disposeLifeCycle() async {
    await _bleMutex.protect(_onUnsafeDisconnection);

    await super.disposeLifeCycle();
  }
}
