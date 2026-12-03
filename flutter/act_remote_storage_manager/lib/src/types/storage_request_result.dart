// SPDX-FileCopyrightText: 2024 Théo Magne <theo.magne@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_result/act_dart_result.dart';

/// This is the result of storage request
enum StorageRequestResult with MixinResultStatus {
  /// The request was successful
  ok(isSuccess: true, canBeRetried: true),

  /// The request failed for a permission issue
  accessDenied(isSuccess: false, canBeRetried: false),

  /// The request failed because of a local io error (file not found, directory not created, etc.)
  ioError(isSuccess: false, canBeRetried: true),

  /// General failure
  genericError(isSuccess: false, canBeRetried: true);

  /// {@macro act_dart_result.MixinResultStatus.isSuccess}
  ///
  /// This is true only for [ok]
  @override
  final bool isSuccess;

  /// {@macro act_dart_result.MixinResultStatus.canBeRetried}
  @override
  final bool canBeRetried;

  /// Class constructor
  const StorageRequestResult({required this.isSuccess, required this.canBeRetried});
}
