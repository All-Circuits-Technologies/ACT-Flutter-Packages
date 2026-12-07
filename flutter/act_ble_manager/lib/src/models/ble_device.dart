// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_ble_manager/src/models/ble_scanned_device.dart';
import 'package:act_ble_manager/src/types/bond_state.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';

/// BLE Device model
///
/// The device owns its connection and its streams. The code which receives a [BleDevice] (for
/// example from `BleGattService.getBleDevice` or `BleGattService.findDeviceByMac`) disposes it with
/// [disposeLifeCycle], when it no longer needs it: the device is then disconnected and its streams
/// are closed.
class BleDevice with MixinWithLifeCycleDispose {
  /// The logger category linked to the device
  static const _loggerCategory = "bleDevice";

  /// Device name
  final String name;

  /// Device mac address
  final String id;

  /// Device BLE characteristics
  final List<QualifiedCharacteristic> _characteristics;

  /// Keep BLE connection state
  final StreamController<DeviceConnectionState> _connectionStateCtrl;

  /// This is the stream controller linked to the [BondState] status
  final StreamController<BondState> _bondStateCtrl;

  /// The logger of the device
  ///
  /// It's a sub logger of the parent logger given to the constructor, or a logger on its own when
  /// there is no parent logger.
  final MixinActLogger _logger;

  /// This is the current [DeviceConnectionState]
  DeviceConnectionState _connectionState;

  /// Device bond state
  BondState _bondState;

  /// This is the connection subscription linked to the listening of the [ConnectionStateUpdate]
  /// state
  StreamSubscription<ConnectionStateUpdate>? _connectionSub;

  /// Getter of the [_bondState] property
  BondState get bondState => _bondState;

  /// Setter of the [_bondState] property
  set bondState(BondState value) {
    if (value == _bondState) {
      // Nothing to do
      return;
    }

    _bondState = value;
    _bondStateCtrl.add(value);
  }

  /// Stream getter link to the [_bondState] property update
  Stream<BondState> get bondStateStream => _bondStateCtrl.stream;

  /// List of the characteristics linked to the BLE device
  List<QualifiedCharacteristic> get characteristics => _characteristics;

  /// Get the device connection state
  DeviceConnectionState get connectionState => _connectionState;

  /// Sent event when the device connection state changes
  Stream<DeviceConnectionState> get connectionStateStream => _connectionStateCtrl.stream;

  /// Abstract BLE device constructor
  /// Device state defaults to disconnected
  ///
  /// `parentLogger` is the logger the device creates its own logger from (the one of the BLE
  /// manager, for instance); when it's null, the device logs with a logger which hasn't any parent.
  BleDevice(BleScannedDevice scannedDevice, {MixinActLogger? parentLogger})
    : name = scannedDevice.name,
      id = scannedDevice.id,
      _bondState = BondState.unknown,
      _connectionStateCtrl = StreamController<DeviceConnectionState>.broadcast(),
      _bondStateCtrl = StreamController<BondState>.broadcast(),
      _connectionState = DeviceConnectionState.disconnected,
      _characteristics = [],
      _logger =
          parentLogger?.createAbsSubLogger(subCategory: _loggerCategory) ??
          LogsHelper(category: _loggerCategory);

  /// Abstract BLE Device error factory
  ///
  /// `parentLogger` is the same as the one of the default constructor.
  BleDevice.error({MixinActLogger? parentLogger})
    : name = '',
      id = '',
      _bondState = BondState.unknown,
      _connectionStateCtrl = StreamController<DeviceConnectionState>.broadcast(),
      _bondStateCtrl = StreamController<BondState>.broadcast(),
      _connectionState = DeviceConnectionState.disconnected,
      _characteristics = [],
      _logger =
          parentLogger?.createAbsSubLogger(subCategory: _loggerCategory) ??
          LogsHelper(category: _loggerCategory);

  /// Test if BLE device is on error
  bool isError() => name.isEmpty && id.isEmpty;

  /// This method is useful to register in the object, all the characteristics
  /// linked to the discovered services
  void updateServicesAndChar(List<Service> servicesDiscovered) {
    _characteristics.clear();

    for (final service in servicesDiscovered) {
      _logger.d('Service uuid: $service');
      for (final characteristic in service.characteristics) {
        _characteristics.add(
          QualifiedCharacteristic(
            characteristicId: characteristic.id,
            serviceId: service.id,
            deviceId: id,
          ),
        );
      }
    }
  }

  /// Find the characteristic linked to the [uuid] given
  QualifiedCharacteristic? findCharacteristic(String uuid) {
    for (final char in _characteristics) {
      if (char.characteristicId.toString() == uuid) {
        return char;
      }
    }

    return null;
  }

  /// Set the BLE lib connection stream and link it with this class
  Future<void> setConnectionStream(Stream<ConnectionStateUpdate> connectedStream) async {
    await disconnect();

    _connectionSub = connectedStream.listen(
      _onConnectionStateUpdated,
      onError: _onConnectionStreamError,
    );
  }

  /// Call to disconnect the device from the smartphone
  Future<void> disconnect() async {
    if (_connectionSub == null) {
      // Nothing to do here
      return;
    }

    try {
      await _connectionSub?.cancel();
    } catch (error) {
      // The plugin cancels the connection by a native call, which may fail: the device is let go
      // anyway
      _logger.w("The disconnection of the device: $id, failed: $error");
    }

    _connectionSub = null;

    _onConnectionStateUpdated(
      ConnectionStateUpdate(
        deviceId: id,
        connectionState: DeviceConnectionState.disconnected,
        failure: null,
      ),
    );
  }

  /// Setter of the connection state, to emit event when the value is updated
  void _setConnectionState(DeviceConnectionState connectionState) {
    if (_connectionState != connectionState) {
      _logger.d('Connection state: $connectionState of device: $id');
      _connectionState = connectionState;
      _connectionStateCtrl.add(connectionState);
    }
  }

  /// Called when the connection state to the BLE device is updated
  void _onConnectionStateUpdated(ConnectionStateUpdate stateUpdate) {
    if (stateUpdate.deviceId != id) {
      // The device is not concerned by this state
      return;
    }

    if (stateUpdate.failure != null) {
      _logger.w(
        "An error occurred in the process: ${stateUpdate.failure}, "
        "state: ${stateUpdate.connectionState}",
      );
      _setConnectionState(DeviceConnectionState.disconnected);
      return;
    }

    if (stateUpdate.connectionState != connectionState) {
      _setConnectionState(stateUpdate.connectionState);
    }
  }

  /// Called when an error occurred in the connection stream of the BLE lib, the device is then
  /// considered as disconnected
  void _onConnectionStreamError(Object error) {
    _logger.w("An error occurred in the connection stream of the device: $id: $error");
    _setConnectionState(DeviceConnectionState.disconnected);
  }

  /// Disconnect the device and close its streams
  ///
  /// The disconnection happens first, because it emits the state of a device which was connected
  /// and that state has to be emitted before the streams are closed.
  @override
  Future<void> disposeLifeCycle() async {
    await disconnect();

    await Future.wait([_connectionStateCtrl.close(), _bondStateCtrl.close()]);

    await super.disposeLifeCycle();
  }
}
