// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_ble_manager/src/models/ble_scan_update_status.dart';
import 'package:act_ble_manager/src/models/ble_scanned_device.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';

/// BLE scan handler
///
/// Call [disposeLifeCycle] when you do no more need the handler, to stop the scan it asked.
abstract interface class BleScanHandler implements MixinWithLifeCycleDispose {
  /// {@template act_ble_manager.BleScanHandler.active}
  /// Say if we are scanning for devices
  /// {@endtemplate}
  bool get active;

  /// {@template act_ble_manager.BleScanHandler.scannedDevices}
  /// Returns the scanned devices
  /// {@endtemplate}
  Stream<BleScanUpdateStatus> get scannedDevices;

  /// {@template act_ble_manager.BleScanHandler.startScan}
  /// Start BLE scan loop and periodic scan action
  /// {@endtemplate}
  Future<bool> startScan({ScanMode scanMode = ScanMode.balanced});

  /// {@template act_ble_manager.BleScanHandler.stopScan}
  /// Stop BLE scan loop
  /// {@endtemplate}
  Future<void> stopScan();

  /// {@template act_ble_manager.BleScanHandler.isDetected}
  /// Test if the device given is currently detected
  /// {@endtemplate}
  bool isDetected(String id);

  /// {@template act_ble_manager.BleScanHandler.getDetectedDevice}
  /// Get the detected device from its [id]
  ///
  /// Returns null if the device isn't known
  /// {@endtemplate}
  BleScannedDevice? getDetectedDevice(String id);
}
