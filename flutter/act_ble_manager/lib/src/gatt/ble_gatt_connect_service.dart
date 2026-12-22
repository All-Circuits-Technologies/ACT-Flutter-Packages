// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_ble_manager/src/ble_manager.dart';
import 'package:act_ble_manager/src/data/constants.dart' as ble_constants;
import 'package:act_ble_manager/src/data/error_messages.dart' as error_messages;
import 'package:act_ble_manager/src/models/ble_device.dart';
import 'package:act_ble_manager/src/types/bond_state.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_platform_manager/act_platform_manager.dart';
import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:mutex/mutex.dart';

/// Manages the connection to BLE device in the GATT part
class BleGattConnectService extends AbsWithLifeCycle {
  /// The logger category linked to the service, a sub category of the BLE manager one
  static const _loggerCategory = "gattConnect";

  /// The flutter BLE lib instance
  final FlutterReactiveBle _flutterBle;

  /// The BLE manager
  final BleManager _bleManager;

  /// The logs helper of the service, a sub logger of the one of the BLE manager
  ///
  /// It is created by `initLifeCycle`: the service logs only once it is used, after its init.
  late final LogsHelper _logsHelper;

  /// Mutex used to manage concurrency inside BLE manager
  final Mutex _bleMutex;

  /// This controller is used to emit a new [BleDevice] when it's connected
  /// This emits null, when we are disconnected from the device.
  final StreamController<BleDevice?> _lastConnectedStreamCtrl;

  /// Last connected device
  BleDevice? _lastConnectedDevice;

  /// Connection state controller
  StreamSubscription<DeviceConnectionState>? _deviceConnectionSub;

  /// Returns the last connected device
  BleDevice? get lastConnectedDevice => _lastConnectedDevice;

  /// This stream emits the new last connected device
  /// This emits null, when we are disconnected from the device.
  Stream<BleDevice?> get lastConnectedDeviceStream => _lastConnectedStreamCtrl.stream;

  /// Class constructor
  BleGattConnectService({
    required FlutterReactiveBle flutterReactiveBle,
    required this._bleManager,
    required this._bleMutex,
  }) : _flutterBle = flutterReactiveBle,
       _lastConnectedStreamCtrl = StreamController.broadcast();

  /// Called at the service initialization
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    _logsHelper = _bleManager.logsHelper.createSubLogger(subCategory: _loggerCategory);
  }

  /// {@template act_ble_manager.BleGattConnectService.connect}
  /// Connect to [device] and discovers its services and characteristics.
  ///
  /// A callback [onLowLevelConnect] can be given to the function, it is called
  /// just after the low-level connection and before services discovery
  ///
  /// The call is protected by a mutex [_bleMutex].
  /// {@endtemplate}
  Future<bool> connect(BleDevice device, {VoidCallback? onLowLevelConnect}) =>
      _bleMutex.protect(() async {
        if (!(await _bleManager.checkAndAskForPermissionsAndServices())) {
          // This test manage the case where the user haven't accepted the BLE permissions or BLE is
          // not activated on phone
          _logsHelper.w(
            "The user don't have accepted the BLE permission or Ble isn't "
            "activated on the phone; therefore we can't connect",
          );
          return false;
        }

        await _disconnectWithoutMutex();

        await _tryToCleanGattCache(device: device);

        device.bondState = BondState.unknown;
        final isConnected = await _bleManager.bleGapService.pauseScanWhile(
          () => _manageLowLevelConnection(device),
        );
        if (!isConnected) {
          return false;
        }

        if (onLowLevelConnect != null) {
          onLowLevelConnect();
        }

        _setLastConnectedDevice(device);
        _deviceConnectionSub = _lastConnectedDevice!.connectionStateStream.listen(
          _onDeviceConnectionChanged,
        );

        // Find services and characteristics
        List<Service>? services;

        do {
          try {
            await _flutterBle.discoverAllServices(device.id);
            services = await _flutterBle.getDiscoveredServices(device.id);
            device.bondState = BondState.bonded;
          } catch (error) {
            var bondedState = BondState.bonded;

            _logsHelper.w(
              'An error occurred when tried to discover the services of '
              'device: ${device.id}, error: $error',
            );
            services = null;

            // Verify if error comes from bonding
            if (error is PlatformException && error.message != null) {
              if (error.message!.contains(error_messages.bondingErrorMessage)) {
                _logsHelper.i("Device bonding is in progress");
                bondedState = BondState.bonding;
              }
            }

            device.bondState = bondedState;
          }

          if (device.bondState == BondState.bonding) {
            // We wait some times before retesting
            await Future.delayed(const Duration(seconds: 2));
          }
        } while (device.bondState == BondState.bonding);

        if (services == null) {
          return false;
        }

        device.updateServicesAndChar(services);

        return true;
      });

  /// {@template act_ble_manager.BleGattConnectService.disconnect}
  /// Disconnect the current device
  ///
  /// The call is protected by a mutex [_bleMutex].
  /// {@endtemplate}
  Future<void> disconnect() async => _bleMutex.protect(_disconnectWithoutMutex);

  /// This method manages the connection of a [BleDevice] to the BLE lib
  /// Because the connection may fail, this try multiple times the connection
  /// before considering that a problem occurred
  Future<bool> _manageLowLevelConnection(BleDevice device) async {
    // The clock of the package is the one of the application, which a test moves in its place.
    final elapsedTime = clock.stopwatch();
    var leftDuration = ble_constants.connectTimeout;

    void calculateLeftDuration() {
      leftDuration = ble_constants.connectTimeout - elapsedTime.elapsed;
    }

    elapsedTime.start();

    while (device.connectionState != DeviceConnectionState.connected && !leftDuration.isNegative) {
      if (!_bleManager.hasPermissions || !_bleManager.isEnabled) {
        _logsHelper.w("Can't proceed, we haven't the right to connect with BLE");
        return false;
      }

      // Listen for the device state in order to know if the connection has
      // succeeded or not
      final completer = Completer();

      // The received disconnected can be a rest of a previous connection
      final attempt = _ConnectionAttempt();

      final connSub = device.connectionStateStream.listen(
        (connState) => _onConnectionStateDuringAttempt(connState, attempt, completer),
      );

      Stream<ConnectionStateUpdate>? connectionStream;
      _logsHelper.d('Try to connect to device: ${device.id}');
      try {
        connectionStream = _flutterBle.connectToDevice(
          id: device.id,
          connectionTimeout: ble_constants.lowLevelConnectTimeout,
        );
      } catch (e) {
        _logsHelper.w('The connection of the device: ${device.id}, failed: $e');
      }

      if (connectionStream == null) {
        _logsHelper.d('The connection fails but we will retry');
        // The connection fails but we will retry, after a pause and with the time which is left
        await connSub.cancel();
        await Future.delayed(ble_constants.lowLevelConnectRetryDelay);
        calculateLeftDuration();
        continue;
      }

      await device.setConnectionStream(connectionStream);

      if (device.connectionState == DeviceConnectionState.connected) {
        _logsHelper.d('Device is connected, leave the loop');
        // Device is connected, leave the loop
        await connSub.cancel();
        continue;
      }

      // Calculate the left duration
      calculateLeftDuration();

      // Wait to receive a connected or disconnected event
      await completer.future.timeout(
        ble_constants.lowLevelConnectTimeout,
        onTimeout: () {
          _logsHelper.w(
            "The device ${device.id} isn't connected: "
            "${device.connectionState}, and the timeout raised",
          );
        },
      );

      if (device.connectionState != DeviceConnectionState.connected) {
        // If the device isn't connected, we force the disconnection
        _logsHelper.d("If the device isn't connected, we force the disconnection");
        await device.disconnect();

        //We wait some times before retrying
        await Future.delayed(ble_constants.lowLevelConnectRetryDelay);
      }

      await connSub.cancel();

      // Calculate the left duration
      calculateLeftDuration();
    }

    return (device.connectionState == DeviceConnectionState.connected);
  }

  /// We try to clean the GATT cache of the connected device
  ///
  /// Most of the time, the device is disconnected; therefore this won't work. Nevertheless, cases
  /// may happen where Android have kept opened connection to the device (but those connections
  /// are no more used). By this method, we try to remove them.
  Future<void> _tryToCleanGattCache({required BleDevice device}) async {
    if (globalGetIt().get<PlatformManager>().isIos) {
      // Nothing to do here: in iOS you can't clear GATT cache
      return;
    }

    try {
      await _flutterBle.clearGattCache(device.id);
    } catch (error) {
      if (error.toString().contains(error_messages.clearCacheDeviceNotConnected)) {
        // This case is normal, because most of the time the device isn't connected here. What we
        // want to manage is case where the element is still connected and that causes problems
      } else {
        _logsHelper.e(
          "A problem occurred when tried to clear the gatt cache linked to "
          "the device id: ${device.id}, error: $error",
        );
      }
    }
  }

  /// Called when the device [connState] changes while the connection [attempt] is waited for.
  ///
  /// The [completer] is completed when the device is connected, or when it is disconnected after
  /// having been connecting during the [attempt].
  void _onConnectionStateDuringAttempt(
    DeviceConnectionState connState,
    _ConnectionAttempt attempt,
    Completer<dynamic> completer,
  ) {
    if (connState == DeviceConnectionState.connecting) {
      _logsHelper.d('At least one connected');
      attempt.atLeastOneConnecting = true;
    } else if (connState == DeviceConnectionState.connected ||
        (connState == DeviceConnectionState.disconnected && attempt.atLeastOneConnecting)) {
      _logsHelper.d(
        'Can complete: $connState, at least one connecting: '
        '${attempt.atLeastOneConnecting}',
      );

      if (!completer.isCompleted) {
        completer.complete();
      }
    }
  }

  /// Called when the device connection changed
  Future<void> _onDeviceConnectionChanged(DeviceConnectionState deviceState) async {
    if (deviceState == DeviceConnectionState.disconnected) {
      await _deviceConnectionSub?.cancel();
      _deviceConnectionSub = null;
      _setLastConnectedDevice(null);
    }
  }

  /// This allow to disconnect without testing the BLE mutex
  Future<void> _disconnectWithoutMutex() async {
    if (_lastConnectedDevice != null) {
      await _lastConnectedDevice?.disconnect();
    }
  }

  /// Set the last connected device
  ///
  /// [value] is null when we are disconnected from the precedent device.
  void _setLastConnectedDevice(BleDevice? value) {
    if (value != _lastConnectedDevice) {
      _lastConnectedDevice = value;
      _lastConnectedStreamCtrl.add(value);
    }
  }

  /// Manage the disposing of the service
  @override
  Future<void> disposeLifeCycle() async {
    final futuresList = <Future>[_lastConnectedStreamCtrl.close()];

    if (_deviceConnectionSub != null) {
      futuresList.add(_deviceConnectionSub!.cancel());
    }

    await Future.wait(futuresList);

    return super.disposeLifeCycle();
  }
}

/// Hold what the connection state events of a connection attempt have shown so far.
class _ConnectionAttempt {
  /// Tell whether a connecting state was received during the attempt.
  bool atLeastOneConnecting;

  /// Class constructor
  _ConnectionAttempt() : atLeastOneConnecting = false;
}
