// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_ble_manager/src/models/mix_char_info_notification.dart';

/// Useful class to wait for a new value in the notification stream
///
/// This class allows to cancel the waiting, if something bad happens meantime
abstract interface class ResponseWaiter {
  /// {@template act_ble_manager.ResponseWaiter.cancel}
  /// This allows to cancel a current waiting
  /// {@endtemplate}
  Future<void> cancel();

  /// {@template act_ble_manager.ResponseWaiter.waitResponse}
  /// Wait for a response in the characteristic
  ///
  /// The ways to leave this method are:
  /// - We receive a message from the spied characteristic
  /// - The timeout has raised before we received a message
  /// - Something else has cancelled the waiting
  /// {@endtemplate}
  Future<List<int>?> waitResponse({
    Duration? timeout = MixCharInfoNotification.maxWaitForResponseDuration,
  });
}
