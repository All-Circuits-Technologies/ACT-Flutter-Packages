// SPDX-FileCopyrightText: 2024 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';
import 'dart:ui';

import 'package:act_ble_manager/act_ble_manager.dart';
import 'package:act_ble_manager_ui/src/blocs/connect_to_device/ble_connect_to_device_events.dart';
import 'package:act_ble_manager_ui/src/blocs/connect_to_device/ble_connect_to_device_state.dart';
import 'package:act_ble_manager_ui/src/mixins/mixin_ble_connection_redirect_service.dart';
import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mutex/mutex.dart';

/// This bloc is useful for views which manage the connection to detected device
///
/// In your view, you may emit the events:
/// - [ChooseDeviceToConnectToEvent] to fire the connection to a device.
/// - [DisconnectDeviceEvent] to disconnect the currently connected device.
///
/// This bloc doesn't manage the redirection to a page in case of a device disconnection, if you
/// want to do that, see the mixin: [MixinBleConnectionRedirectService]
class BleConnectToDeviceBloc extends BlocForMixin<BleConnectToDeviceState> {
  /// If not null, this callback is called in the Ble manager connection process. It's called just
  /// after the connection and before the service discovery
  final VoidCallback? onLowLevelConnectionCallback;

  /// This mutex is used to prevent incoherent multiple parallel calls
  final Mutex _connectionMutex;

  /// This is the stream subscription linked to the device connection state
  StreamSubscription<DeviceConnectionState>? _connectionSub;

  /// This is the stream subscription linked to the device bond state
  StreamSubscription<BondState>? _bondStateSub;

  /// Class constructor
  BleConnectToDeviceBloc({this.onLowLevelConnectionCallback})
    : _connectionMutex = Mutex(),
      super(const BleConnectToDeviceState.init());

  /// {@macro act_flutter_utility.BlocForMixin.registerMixinEvents}
  @override
  void registerMixinEvents() {
    super.registerMixinEvents();

    on<ChooseDeviceToConnectToEvent>(_onChooseDeviceToConnectToEvent);
    on<DeviceConnectionStateUpdatedEvent>(_onDeviceConnectionStateUpdatedEvent);
    on<DeviceBondStateUpdatedEvent>(_onDeviceBondStateUpdatedEvent);
    on<DisconnectDeviceEvent>(_onDisconnectDeviceEvent);
  }

  /// Called when the [ChooseDeviceToConnectToEvent] event is emitted
  ///
  /// This method manages the connection to a device
  Future<void> _onChooseDeviceToConnectToEvent(
    ChooseDeviceToConnectToEvent event,
    Emitter<BleConnectToDeviceState> emitter,
  ) => _connectionMutex.protect(() async {
    final bleManager = globalGetIt().get<BleManager>();
    final previousDevice = state.device;
    var deviceToConnectTo = bleManager.bleGattService.lastConnectedDevice;
    final sameDevice =
        (deviceToConnectTo != null && event.deviceToConnectTo.id == deviceToConnectTo.id);

    if (!sameDevice) {
      deviceToConnectTo = BleDevice(event.deviceToConnectTo, parentLogger: bleManager.logsHelper);
    }

    await _focusOnNewDevice(deviceToConnectTo);

    emitter(state.copyWithNewDevice(device: deviceToConnectTo));

    if (sameDevice) {
      // The device is already connected: only the device the bloc held before is released
      await _disposeReplacedDevice(previous: previousDevice, current: deviceToConnectTo);
      return;
    }

    emitter(state.copyWithConnectionLoading());

    final isConnected = await bleManager.bleGattService.connect(
      deviceToConnectTo,
      onLowLevelConnect: onLowLevelConnectionCallback,
    );

    await _disposeReplacedDevice(previous: previousDevice, current: deviceToConnectTo);

    // If the connection succeeds, there is nothing more to do: the connected state will be
    // retrieved by the device connection state listening
    emitter(
      state.copyWithConnectionResult(result: BoolResultStatus.convertBoolReturn(isConnected)),
    );
  });

  /// Dispose the [previous] device, which the connection to the [current] one replaced
  ///
  /// The bloc is the receiver of the devices it creates: it disposes them. The device which the BLE
  /// manager still keeps as its last connected device is not disposed.
  Future<void> _disposeReplacedDevice({
    required BleDevice? previous,
    required BleDevice current,
  }) async {
    if (previous == null || previous == current || _isLastConnectedDevice(previous)) {
      return;
    }

    await previous.disposeLifeCycle();
  }

  /// Returns true if the [device] is the last connected device of the BLE manager
  bool _isLastConnectedDevice(BleDevice device) =>
      globalGetIt().get<BleManager>().bleGattService.lastConnectedDevice == device;

  /// This method update the device states subscriptions with he new device
  /// If [newDevice] is null, we simply cancel the subscriptions
  Future<void> _focusOnNewDevice(BleDevice? newDevice) async {
    if (newDevice == state.device) {
      // Nothing to do
      return;
    }

    await _connectionSub?.cancel();
    _connectionSub = null;
    await _bondStateSub?.cancel();
    _bondStateSub = null;

    if (newDevice == null) {
      // Nothing more to do
      return;
    }

    _connectionSub = newDevice.connectionStateStream.listen(_onNewConnectionState);
    _bondStateSub = newDevice.bondStateStream.listen(_onNewBondState);
  }

  /// Called when the [DeviceConnectionState] of the [state] `device` is updated
  void _onNewConnectionState(DeviceConnectionState value) {
    if (state.connectionState == value) {
      // Nothing more to do
      return;
    }

    add(DeviceConnectionStateUpdatedEvent(connectionState: value));
  }

  /// Called when the [BondState] of the [state] `device` is updated
  void _onNewBondState(BondState value) {
    if (state.bondState == value) {
      // Nothing more to do
      return;
    }

    add(DeviceBondStateUpdatedEvent(bondState: value));
  }

  /// Called when the [DeviceConnectionStateUpdatedEvent] event is emitted
  ///
  /// This method manages the device connection state update
  void _onDeviceConnectionStateUpdatedEvent(
    DeviceConnectionStateUpdatedEvent event,
    Emitter<BleConnectToDeviceState> emitter,
  ) => emitter(state.copyWithConnectionState(connectionState: event.connectionState));

  /// Called when the [DeviceBondStateUpdatedEvent] event is emitted
  ///
  /// This method manages the device bond state update
  void _onDeviceBondStateUpdatedEvent(
    DeviceBondStateUpdatedEvent event,
    Emitter<BleConnectToDeviceState> emitter,
  ) => emitter(state.copyWithBondState(bondState: event.bondState));

  /// Called when the [DisconnectDeviceEvent] event is emitted
  ///
  /// This method manages the disconnection to the currently connected device
  ///
  /// The device the bloc forgets is disposed, unless the BLE manager keeps it as its last connected
  /// device.
  Future<void> _onDisconnectDeviceEvent(
    DisconnectDeviceEvent event,
    Emitter<BleConnectToDeviceState> emitter,
  ) => _connectionMutex.protect(() async {
    final device = state.device;
    await _focusOnNewDevice(null);
    emitter(state.copyToDisconnectedState());

    if (device != null && !_isLastConnectedDevice(device)) {
      await device.disposeLifeCycle();
    }
  });

  /// {@macro act_foundation.MixinWithLifeCycleDispose.disposeLifeCycle}
  @override
  Future<void> disposeLifeCycle() async {
    final futures = <Future>[];

    if (_connectionSub != null) {
      futures.add(_connectionSub!.cancel());
    }

    if (_bondStateSub != null) {
      futures.add(_bondStateSub!.cancel());
    }

    if (_connectionMutex.isLocked) {
      await _connectionMutex.acquire();
      _connectionMutex.release();
    }

    await Future.wait(futures);

    final device = state.device;
    if (device != null && !_isLastConnectedDevice(device)) {
      await device.disposeLifeCycle();
    }

    await super.disposeLifeCycle();
  }
}
