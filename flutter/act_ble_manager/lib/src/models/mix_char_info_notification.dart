// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_ble_manager/src/models/abstract_characteristic_info.dart';
import 'package:act_dart_utility/act_dart_utility.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';

/// Useful mixin for managing characteristics with notifications
mixin MixCharInfoNotification on AbstractCharacteristicInfo {
  /// When waiting for an answer from the device, we don't wait more than this value
  static const maxWaitForResponseDuration = ResponseWaiter.defaultTimeout;

  /// Contains all the current response waiters, which each wait for the next notified value
  final _responseWaiters = MixinResponseWaiters<List<int>>();

  /// The stream subscription on the notify characteristic stream
  StreamSubscription? _notifyStreamSubscription;

  /// The stream subscription on device state
  StreamSubscription? _deviceStateSub;

  /// Redefined the has notification getter
  @override
  bool get hasNotification => true;

  /// {@template act_ble_manager.MixCharInfoNotification.logsHelper}
  /// The logs helper the characteristic logs with
  ///
  /// The class which mixes [MixCharInfoNotification] in has to provide it.
  /// {@endtemplate}
  LogsHelper get logsHelper;

  /// Has to be called when succeeded to subscribe to the characteristic (in order to give the
  /// stream update)
  /// The [newStream] stream received when listening on the characteristic notification
  Future<void> onStreamUpdate(
    Stream<List<int>> newStream,
    Stream<DeviceConnectionState> deviceStateStream,
  ) async {
    await cleanStream();

    _notifyStreamSubscription = newStream.listen(_onNotificationReceived);
    _deviceStateSub = deviceStateStream.listen(_onDeviceState);
  }

  /// Has to be called when succeeded to subscribe to the characteristic (in order to give the
  /// stream update)
  /// The [newStream] stream received when listening on the characteristic notification
  ///
  /// The method do the same thing as [onStreamUpdate] but begin to listen for new elements when we
  /// listen the stream (to be sure to not miss events)
  Future<ResponseWaiter<List<int>>> onStreamUpdateAndWaitResponse(
    Stream<List<int>> newStream,
    Stream<DeviceConnectionState> deviceStateStream,
  ) async {
    await cleanStream();

    final waiter = _createResponseWaiter();

    _notifyStreamSubscription = newStream.listen(_onNotificationReceived);
    _deviceStateSub = deviceStateStream.listen(_onDeviceState);

    return waiter;
  }

  /// To call in order to prepare a wait response, this will return a [ResponseWaiter] which can be
  /// used to cancel the waiting
  Future<ResponseWaiter<List<int>>?> prepareWaitResponse() async {
    if (_notifyStreamSubscription == null) {
      logsHelper.e(
        "We can't wait for a notification of the "
        "characteristic: $name (uuid: $uuid), because the characteristic hasn't subscribed the "
        "BLE Device",
      );
      return null;
    }

    return _createResponseWaiter();
  }

  /// Clean the stream and subscriptions
  Future<void> cleanStream() async {
    if (_notifyStreamSubscription != null) {
      await Future.wait([_notifyStreamSubscription!.cancel(), _deviceStateSub!.cancel()]);

      _deviceStateSub = null;
      _notifyStreamSubscription = null;

      _responseWaiters.cancelResponseWaiters();
    }
  }

  /// Create a waiter for the next notified value, which logs an error when it times out
  ResponseWaiter<List<int>> _createResponseWaiter() => _responseWaiters.createResponseWaiter(
    onTimeout: () => logsHelper.e(
      "The timeout raised before we retrieved the "
      "expected value from characteristic: $name (uuid: $uuid),",
    ),
  );

  /// Received when a new value is received from the notification
  /// We free all the pending [ResponseWaiter]
  Future<void> _onNotificationReceived(List<int> value) async {
    logsHelper.d(
      'Notification received for characteristic: '
      '$uuid, with value: $value',
    );
    _responseWaiters.completeResponseWaiters(value);
  }

  /// Called when a device state is received, if the device is disconnected, we cancel all the
  /// pending [ResponseWaiter]
  Future<void> _onDeviceState(DeviceConnectionState deviceState) async {
    if (deviceState == DeviceConnectionState.disconnected ||
        deviceState == DeviceConnectionState.disconnecting) {
      _responseWaiters.cancelResponseWaiters();
    }
  }
}
