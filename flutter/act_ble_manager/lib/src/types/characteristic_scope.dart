// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

/// Characteristic's scope
enum CharacteristicScope {
  /// This means that the characteristic can be read and written by the client
  readWrite,

  /// This means that the characteristic can only be read by the client
  readOnly,

  /// This means that the characteristic can only be written by the client
  writeOnly,
}
