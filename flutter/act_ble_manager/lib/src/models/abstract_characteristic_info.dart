// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_ble_manager/src/types/characteristic_scope.dart';

/// Characteristic enum
abstract class AbstractCharacteristicInfo {
  /// This is the characteristic name
  final String name;

  /// This is the characteristic uuid
  final String uuid;

  /// This is the characteristic scope
  final CharacteristicScope scope;

  /// This is the type of the data received in the characteristic
  final Type? receiveType;

  /// This is the type of the data sent in the characteristic
  final Type? sendType;

  /// Say if the characteristic may notify and can be subscribed
  bool get hasNotification => false;

  /// Class constructor
  const AbstractCharacteristicInfo({
    required this.name,
    required this.uuid,
    required this.scope,
    this.receiveType,
    this.sendType,
  });
}
