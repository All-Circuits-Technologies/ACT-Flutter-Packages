// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_foundation/act_foundation.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';

/// BLE scanned device model
class BleScannedDevice {
  /// The logger category linked to the class, used when the caller gives no logger
  static const _loggerCategory = "bleScannedDevice";

  /// Device id
  final String id;

  /// Device name
  String name;

  /// Timestamp when device is last seen
  DateTime _lastSeenTs;

  /// Timestamp used in scan to know if device is available or not
  DateTime get lastSeenTs => _lastSeenTs;

  /// BLE device constructor
  /// Device state defaults to disconnected
  BleScannedDevice(DiscoveredDevice discoveredDevice)
    : id = discoveredDevice.id,
      name = discoveredDevice.name,
      _lastSeenTs = DateTime.now().toUtc();

  /// Update the current object with the given [DiscoveredDevice]
  ///
  /// The problems are logged with [logger], or with a logger of the class when it's null.
  bool updateFromDiscoveredDevice(DiscoveredDevice discoveredDevice, {MixinActLogger? logger}) {
    if (discoveredDevice.id != id) {
      _resolveLogger(logger).w(
        "Can't update the BleScannedDevice: $id, with the "
        'value of the discovered device: ${discoveredDevice.id}',
      );
      return false;
    }

    name = discoveredDevice.name;
    _lastSeenTs = DateTime.now().toUtc();

    return true;
  }

  /// Get the logger to log with: the one given by the caller, or a logger of the class
  static MixinActLogger _resolveLogger(MixinActLogger? logger) =>
      logger ?? LogsHelper(category: _loggerCategory);
}
