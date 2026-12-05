// SPDX-FileCopyrightText: 2025 Anthony Loiseau <anthony.loiseau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:io';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_remote_storage_manager/act_remote_storage_manager.dart';

/// This pseudo-class contains variant file helper static functions.
///
/// Variant files are files to search through one of their possible names, in a specific order.
/// It is for example possible to search for a given file with extensions among ["md", "txt"],
/// or for a given file under sub-folders among ["fr_fr", "en_us"].
///
/// Note that LocalizedFileUtility uses [VariantFileUtility] as its backend.
/// You may want to use LocalizedFileUtility if your goal is to play with locales variants.
sealed class VariantFileUtility {
  /// Get a file from [storage], whose path may vary among [variants] values and is computed using
  /// [variantToFilePath]. Fetched file is cached locally if [useCache] is true (storage feature).
  ///
  /// If the status is [StorageRequestResult.ok], the value is the variant found with its file path
  /// and its file. Otherwise, the status is the error of the first variant tried (or
  /// [StorageRequestResult.genericError] if there is no variant) and there is no value.
  static Future<
    ResultWithStatus<StorageRequestResult, ({String variant, String filePath, File file})>
  >
  getVariantFile({
    required AbsRemoteStorageManager storage,
    required Iterable<String> variants,
    required String Function(String) variantToFilePath,
    required bool useCache,
    required LogsHelper logsHelper,
  }) async {
    StorageRequestResult? firstError;

    // Iterate over all sorted variants to get the file from best variant first
    for (final variant in variants) {
      final variantPath = variantToFilePath(variant);
      final fetchResult = await storage.getFile(variantPath, useCache: useCache);

      final fetchedFile = fetchResult.value;
      if (fetchResult.isSuccess && fetchedFile != null) {
        // File found, no need to go further
        return ResultWithStatus(
          status: fetchResult.status,
          value: (variant: variant, filePath: variantPath, file: fetchedFile),
        );
      }

      // First/best attempt error might be useful later as global error,
      // if file can't be found from any variant
      firstError ??= fetchResult.status;
    }

    // Failed to find file from any variant
    logsHelper.w("Failed to find any '${variantToFilePath("<variant>")}' file");
    return ResultWithStatus(status: firstError ?? StorageRequestResult.genericError);
  }
}
