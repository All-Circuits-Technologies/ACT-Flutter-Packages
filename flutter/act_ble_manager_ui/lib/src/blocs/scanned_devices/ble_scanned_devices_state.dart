// SPDX-FileCopyrightText: 2024 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_ble_manager/act_ble_manager.dart';
import 'package:act_flutter_utility/act_flutter_utility.dart';

/// This is the state of the `BleScannedDevicesBloc` bloc
class BleScannedDevicesState extends BlocStateForMixin<BleScannedDevicesState> {
  /// This is equals to true if the scan is active
  /// Please note that this does not necessarily mean what you think it means. This means that the
  /// scan is active and managed by the scan handler.
  ///
  /// But, if the bluetooth is switched off by the user after the start of scanning, the scan
  /// will be stopped internally but it will still be active: the scan handler manages the auto
  /// restart of scanning and when the problem is fixed, you will receive new detected devices.
  /// That's why we have the [isBluetoothActive] property in this BLoC state to inform you when the
  /// user switched off the bluetooth while scanning.
  ///
  /// The property may be false, when we try to start the scan through the handler at start and the
  /// bluetooth, or the permissions, aren't granted. In that case, there is no automatic restart,
  /// you will need to re start the scan manually.
  final bool isScanActive;

  /// True if the bluetooth is switched on or off in the phone
  final bool isBluetoothActive;

  /// Scanned BLE devices list
  final List<BleScannedDevice> devices;

  /// Class constructor
  const BleScannedDevicesState({
    required this.isScanActive,
    required this.isBluetoothActive,
    required this.devices,
  }) : super();

  /// Init class constructor
  const BleScannedDevicesState.init({required this.isBluetoothActive})
    : isScanActive = false,
      devices = const [],
      super();

  /// {@macro act_flutter_utility.BlocStateForMixin.copyWith}
  @override
  BleScannedDevicesState copyWith({
    bool? isScanActive,
    bool? isBluetoothActive,
    List<BleScannedDevice>? devices,
  }) => BleScannedDevicesState(
    isScanActive: isScanActive ?? this.isScanActive,
    isBluetoothActive: isBluetoothActive ?? this.isBluetoothActive,
    devices: devices ?? this.devices,
  );

  /// Copy the current state and update the scan activity
  BleScannedDevicesState copyWithScanActive({required bool isScanActive}) =>
      copyWith(isScanActive: isScanActive);

  /// Copy the current state and update the scanned [devices] list
  ///
  /// To fire a new display of the view, we copy the [devices] list given if it's equal to the
  /// current devices list. Because we fire this state to rebuild the view with an updated list
  BleScannedDevicesState copyWithDevices({required List<BleScannedDevice> devices}) =>
      copyWith(devices: (this.devices == devices) ? List.from(devices) : devices);

  /// Copy the current state and update the bluetooth activity
  BleScannedDevicesState copyWithBluetoothActive({required bool isBluetoothActive}) =>
      copyWith(isBluetoothActive: isBluetoothActive);

  /// {@macro act_flutter_utility.BlocStateForMixin.props}
  @override
  List<Object?> get props => [...super.props, isScanActive, isBluetoothActive, devices];
}
