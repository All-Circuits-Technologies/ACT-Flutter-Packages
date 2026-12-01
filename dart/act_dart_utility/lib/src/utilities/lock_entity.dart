// SPDX-FileCopyrightText: 2020 - 2023 Sami Kouatli <sami.kouatli@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

/// Represents a lock
abstract interface class LockEntity {
  /// {@template act_dart_utility.LockEntity.isLocked}
  /// Test if it's currently locked
  /// {@endtemplate}
  bool get isLocked;

  /// {@template act_dart_utility.LockEntity.freeLock}
  /// This release the "lock" to let other access data
  /// {@endtemplate}
  void freeLock();
}
