// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_result/act_dart_result.dart';

/// Represents the errors which may happens with the characteristics
enum CharacteristicsError with MixinResultStatus {
  /// When no error happens
  ok(isSuccess: true, canBeRetried: true),

  /// When a generic error occurred
  genericError(isSuccess: false, canBeRetried: true),

  /// When the process couldn't be done because you miss authorization on the characteristic
  missAuthorization(isSuccess: false, canBeRetried: false);

  /// {@macro act_dart_result.MixinResultStatus.isSuccess}
  ///
  /// This is true only for [ok]
  @override
  final bool isSuccess;

  /// {@macro act_dart_result.MixinResultStatus.canBeRetried}
  @override
  final bool canBeRetried;

  /// Class constructor
  const CharacteristicsError({required this.isSuccess, required this.canBeRetried});
}
