// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_ble_manager/src/models/abstract_characteristic_info.dart';
import 'package:act_ble_manager/src/models/response_waiter.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:async/async.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';

/// Useful mixin for managing characteristics with notifications
mixin MixCharInfoNotification on AbstractCharacteristicInfo {
  /// When waiting for an answer from the device, we don't wait more than this value
  static const maxWaitForResponseDuration = Duration(seconds: 10);

  /// Contains all the current response waiter
  final _packetResponseWaiter = <_ResponseWaiter>[];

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
  Future<ResponseWaiter> onStreamUpdateAndWaitResponse(
    Stream<List<int>> newStream,
    Stream<DeviceConnectionState> deviceStateStream,
  ) async {
    await cleanStream();

    final waiter = _ResponseWaiter(this);

    _notifyStreamSubscription = newStream.listen(_onNotificationReceived);
    _deviceStateSub = deviceStateStream.listen(_onDeviceState);

    return waiter;
  }

  /// To call in order to prepare a wait response, this will return a [ResponseWaiter] which can be
  /// used to cancel the waiting
  Future<ResponseWaiter?> prepareWaitResponse() async {
    if (_notifyStreamSubscription == null) {
      logsHelper.w(
        "We can't wait for a notification of the "
        "characteristic: $name (uuid: $uuid), because the characteristic hasn't subscribed the "
        "BLE Device",
      );
      return null;
    }

    return _ResponseWaiter(this);
  }

  /// Clean the stream and subscriptions
  Future<void> cleanStream() async {
    if (_notifyStreamSubscription != null) {
      await Future.wait([_notifyStreamSubscription!.cancel(), _deviceStateSub!.cancel()]);

      _deviceStateSub = null;
      _notifyStreamSubscription = null;

      _completeValue(null);
    }
  }

  /// Received when a new value is received from the notification
  /// We free all the pending [ResponseWaiter]
  Future<void> _onNotificationReceived(List<int> value) async => _completeValue(value);

  /// Called when a device state is received, if the device is disconnected, we cancel all the
  /// pending [ResponseWaiter]
  Future<void> _onDeviceState(DeviceConnectionState deviceState) async {
    if (deviceState == DeviceConnectionState.disconnected ||
        deviceState == DeviceConnectionState.disconnecting) {
      _completeValue(null);
    }
  }

  /// Complete the value and free all the pending [ResponseWaiter] with the [expectedValue] given
  void _completeValue(List<int>? expectedValue) {
    for (final waiter in _packetResponseWaiter) {
      waiter._complete(expectedValue);
    }
    _packetResponseWaiter.clear();
  }
}

/// The implementation of the [ResponseWaiter], created by the [MixCharInfoNotification]
class _ResponseWaiter implements ResponseWaiter {
  /// The parent characteristic linked to the response waiter
  final MixCharInfoNotification _parentToRegister;

  /// The cancelable completer linked to the current waiter
  final CancelableCompleter<List<int>?> _completer;

  /// The cancelable operation linked to the current waiter
  late final CancelableOperation<List<int>?> _operation;

  /// Private constructor to build the response waiter
  _ResponseWaiter(MixCharInfoNotification parentToRegister)
    : _parentToRegister = parentToRegister,
      _completer = CancelableCompleter<List<int>?>() {
    _operation = _completer.operation;
    parentToRegister._packetResponseWaiter.add(this);
  }

  /// {@macro act_ble_manager.ResponseWaiter.cancel}
  @override
  Future<void> cancel() async {
    if (_completer.isCompleted) {
      // Nothing to do
      return;
    }

    _parentToRegister._packetResponseWaiter.remove(this);
    return _operation.cancel();
  }

  /// {@macro act_ble_manager.ResponseWaiter.waitResponse}
  @override
  Future<List<int>?> waitResponse({
    Duration? timeout = MixCharInfoNotification.maxWaitForResponseDuration,
  }) async {
    if (timeout != null) {
      Timer(timeout, () async {
        if (_completer.isCompleted) {
          // Nothing to do
          return;
        }

        _parentToRegister.logsHelper.w(
          "The timeout raised before we retrieved the "
          "expected value from characteristic: ${_parentToRegister.name} "
          "(uuid: ${_parentToRegister.uuid}),",
        );
        await cancel();
      });
    }

    return _operation.valueOrCancellation();
  }

  /// Call to complete the waiter with the received value or null to cancel
  void _complete(List<int>? value) {
    _completer.complete(value);
  }
}
