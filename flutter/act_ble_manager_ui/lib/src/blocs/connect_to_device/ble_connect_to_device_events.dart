// SPDX-FileCopyrightText: 2024 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_ble_manager/act_ble_manager.dart';
import 'package:act_flutter_utility/act_flutter_utility.dart';

/// Emitted when the user wants to connect to a scanned device
class ChooseDeviceToConnectToEvent extends BlocEventForMixin {
  /// The scanned device to connect to
  final BleScannedDevice deviceToConnectTo;

  /// Class constructor
  const ChooseDeviceToConnectToEvent({required this.deviceToConnectTo});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, deviceToConnectTo];
}

/// Emitted when the connection state of the device has been updated
class DeviceConnectionStateUpdatedEvent extends BlocEventForMixin {
  /// This is the new [DeviceConnectionState] of the device
  final DeviceConnectionState connectionState;

  /// Class constructor
  const DeviceConnectionStateUpdatedEvent({required this.connectionState});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, connectionState];
}

/// Emitted when the bond state of the device has been updated
class DeviceBondStateUpdatedEvent extends BlocEventForMixin {
  /// This is the new [BondState] of the device
  final BondState bondState;

  /// Class constructor
  const DeviceBondStateUpdatedEvent({required this.bondState});

  /// {@macro act_flutter_utility.BlocEventForMixin.props}
  @override
  List<Object?> get props => [...super.props, bondState];
}

/// Emitted when the user wants to disconnect from the currently connected BleDevice
class DisconnectDeviceEvent extends BlocEventForMixin {
  /// Class constructor
  const DisconnectDeviceEvent();
}
