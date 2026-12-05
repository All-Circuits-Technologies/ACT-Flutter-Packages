// SPDX-FileCopyrightText: 2024 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_ble_manager/act_ble_manager.dart';
import 'package:act_flutter_utility/act_flutter_utility.dart';

/// Start scan event to find BLE devices
class StartBleScanEvent extends BlocEventForMixin {
  /// Class constructor
  const StartBleScanEvent();
}

/// Stop scan event
class StopBleScanEvent extends BlocEventForMixin {
  /// Class constructor
  const StopBleScanEvent();
}

/// Clear the scanned devices list
class ClearScannedDevicesListEvent extends BlocEventForMixin {
  /// Class constructor
  const ClearScannedDevicesListEvent();
}

/// Request the permissions and service enabling
class RequestPermsAndServiceEnablingEvent extends BlocEventForMixin {
  /// Class constructor
  const RequestPermsAndServiceEnablingEvent();
}

/// Emitted with the received [BleScanUpdateStatus] from scan handler
class BleScanUpdateStatusEvent extends BlocEventForMixin {
  /// The scan update status
  final BleScanUpdateStatus scanUpdateStatus;

  /// Class constructor
  const BleScanUpdateStatusEvent({required this.scanUpdateStatus});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, scanUpdateStatus];
}

/// Emitted the bluetooth service enabling is updated
class BluetoothEnableStatusEvent extends BlocEventForMixin {
  /// The current bluetooth active status
  final bool isBluetoothActive;

  /// Class constructor
  const BluetoothEnableStatusEvent({required this.isBluetoothActive});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, isBluetoothActive];
}
