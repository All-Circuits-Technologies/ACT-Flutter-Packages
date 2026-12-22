// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import "package:act_halo_ble_layer/src/data/halo_ble_constants.dart" as halo_ble_constants;

/// Useful class to wait for a new value in the notification stream
///
/// This class allows to cancel the waiting, if something bad happens meantime
abstract interface class ResponseWaiter {
  /// {@template act_halo_ble_layer.ResponseWaiter.cancel}
  /// This allows to cancel a current waiting
  /// {@endtemplate}
  Future<void> cancel();

  /// {@template act_halo_ble_layer.ResponseWaiter.waitResponse}
  /// Wait for a response in the characteristic
  ///
  /// The ways to leave this method are:
  /// - We receive a message from the spied characteristic
  /// - The timeout has raised before we received a message
  /// - Something else has cancelled the waiting
  /// {@endtemplate}
  Future<List<int>?> waitResponse({
    Duration? timeout = halo_ble_constants.maxWaitForResponseDuration,
  });
}
