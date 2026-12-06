// SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:typed_data';

import 'package:act_file_transfer_manager/act_file_transfer_manager.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_logger_manager/act_logger_manager.dart';

/// Contains utilities methods linked to [XFile]
///
/// The methods which log take an optional [MixinActLogger]: when it's null, the utility logs with a
/// logger of its own.
sealed class XFileUtilities {
  /// The logger category linked to this utility, used when the caller gives no logger
  static const _loggerCategory = "xFile";

  /// Get the content binary of the given [xFile]
  ///
  /// The reading error is logged with [logger].
  static Future<Uint8List?> getBinaryFileContent({
    required XFile xFile,
    MixinActLogger? logger,
  }) async {
    Uint8List? bytes;
    try {
      bytes = await xFile.readAsBytes();
    } catch (error) {
      _resolveLogger(logger)
          .e("An error occurred when tried to read file bytes: $error, from file: ${xFile.name}");
    }

    return bytes;
  }

  /// Get the logger to log with: the one given by the caller, or a logger of the utility
  static MixinActLogger _resolveLogger(MixinActLogger? logger) =>
      logger ?? LogsHelper(category: _loggerCategory);
}
