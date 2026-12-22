// SPDX-FileCopyrightText: 2025 Anthony Loiseau <anthony.loiseau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:io';
import 'dart:ui';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_remote_local_vers_file_manager/src/constants/remote_local_vers_file_constants.dart'
    as server_local_vers_file_constants;
import 'package:act_remote_local_vers_file_manager/src/utilities/localized_file_utility.dart';
import 'package:act_remote_local_vers_file_manager/src/utilities/versioned_file_utility.dart';
import 'package:act_remote_storage_manager/act_remote_storage_manager.dart';
import 'package:flutter/rendering.dart';
import 'package:path/path.dart' as path;

/// This pseudo-class contains localized and versioned file helper static functions.
///
/// {@template act_remote_local_vers_file_manager.LocalizedVersionedFileUtility.serverRequirements}
/// Localized and versioned files are expected to follow a specific filesystem layout:
/// - they must be handled within a dedicated folder
/// - Such folder must contain one sub-folder per locale, joined with underscore and lowercase
/// - Per-locale sub-folder must contain a "current" stamp file as well as wanted sibling file
///   whose name is computed from the content of "current" stamp file.
///
/// Example:
/// - my_file/fr_fr/current   # ex: "v2"
/// - my_file/fr_fr/v1.md
/// - my_file/fr_fr/v2.md
/// - my_file/en_us/...
/// {@endtemplate}
sealed class LocalizedVersionedFileUtility {
  /// Fetch current version of a localized and versioned file.
  ///
  /// That is, read "version" file within [storage] [dirId] $locale folder, optionally caching
  /// result using [cacheVersion].
  ///
  /// If the status is [StorageRequestResult.ok], the value is the locale found with the current
  /// version. Otherwise, there is no value.
  static Future<ResultWithStatus<StorageRequestResult, ({Locale locale, String version})>>
  getFileLocalizedCurrentVersion({
    required AbsRemoteStorageManager storage,
    required String dirId,
    required List<Locale> locales,
    required bool cacheVersion,
    required LogsHelper logsHelper,
  }) async {
    // Peek versioned file unconditionally (even with explicit version) since it is the entry point
    // to search sibling final file.
    final localizedVersionResult = await LocalizedFileUtility.getLocalizedFile(
      storage: storage,
      dirId: dirId,
      fileName: server_local_vers_file_constants.currentVersionStampFileName,
      locales: locales,
      useCache: cacheVersion,
      logsHelper: logsHelper,
    );

    if (localizedVersionResult.isError) {
      return ResultWithStatus(status: localizedVersionResult.status);
    }

    final localizedVersion = localizedVersionResult.value;
    if (localizedVersion == null) {
      logsHelper.e("A successful localized file utility result should always have a valid value");
      assert(false, "Should never fire");
      return const ResultWithStatus(status: StorageRequestResult.genericError);
    }

    final currentVersionResult = await VersionedFileUtility.getFileCurrentVersion(
      storage: storage,
      dirId: path.dirname(localizedVersion.filePath),
      cacheVersion: cacheVersion,
      logsHelper: logsHelper,
    );

    if (currentVersionResult.isError) {
      return ResultWithStatus(status: currentVersionResult.status);
    }

    final currentVersion = currentVersionResult.value;
    if (currentVersion == null) {
      logsHelper.e("A successful current version result should always have a valid value");
      assert(false, "Should never fire");
      return const ResultWithStatus(status: StorageRequestResult.genericError);
    }

    return ResultWithStatus(
      status: StorageRequestResult.ok,
      value: (locale: localizedVersion.locale, version: currentVersion),
    );
  }

  /// Get a localized and versioned file within [dirId] of [storage].
  ///
  /// That is:
  /// - find first localized "current" file within [storage] [dirId]
  ///    (first "$locale/current" file based on sorted [locales],
  ///     with $locale in "en_us" format, underscore, lowercase),
  /// - find sibling versioned file, from [explicitVersion] or from "current" version
  ///
  /// Sibling file name is computed from version to fetch using [versionToFileName].
  ///
  /// If the status is [StorageRequestResult.ok], the value is the locale found with the version,
  /// the path and the file of the versioned file. Otherwise, there is no value.
  static Future<
    ResultWithStatus<
      StorageRequestResult,
      ({Locale locale, String version, String filePath, File file})
    >
  >
  getLocalizedVersionedFile({
    required AbsRemoteStorageManager storage,
    required String dirId,
    required String Function(String) versionToFileName,
    required List<Locale> locales,
    String? explicitVersion,
    required bool cacheVersion,
    required bool cacheFile,
    required LogsHelper logsHelper,
  }) async {
    // Peek versioned file unconditionally (even with explicit version) since it is the entry point
    // to search sibling final file.
    final localizedVersionResult = await LocalizedFileUtility.getLocalizedFile(
      storage: storage,
      dirId: dirId,
      fileName: server_local_vers_file_constants.currentVersionStampFileName,
      locales: locales,
      useCache: cacheVersion,
      logsHelper: logsHelper,
    );

    if (localizedVersionResult.isError) {
      return ResultWithStatus(status: localizedVersionResult.status);
    }

    final localizedVersion = localizedVersionResult.value;
    if (localizedVersion == null) {
      logsHelper.e("A successful localized file utility result should always have a valid value");
      assert(false, "Should never fire");
      return const ResultWithStatus(status: StorageRequestResult.genericError);
    }

    // Note that we always override version in order to save a useless fetch call since
    // current version file is already fetched just above.
    var versionToFetch = explicitVersion;
    if (versionToFetch == null) {
      String? currentContent;
      try {
        currentContent = await localizedVersion.file.readAsString();
      } catch (error) {
        logsHelper.e(
          "Failed to read the current version file ${localizedVersion.filePath}: $error",
        );
      }

      if (currentContent == null) {
        return const ResultWithStatus(status: StorageRequestResult.ioError);
      }

      versionToFetch = currentContent.trim();
    }

    final versionedFileResult = await VersionedFileUtility.getVersionedFile(
      storage: storage,
      dirId: path.dirname(localizedVersion.filePath),
      versionToFileName: versionToFileName,
      cacheVersion: cacheVersion,
      cacheFile: cacheFile,
      versionOverride: versionToFetch,
      logsHelper: logsHelper,
    );

    if (versionedFileResult.isError) {
      return ResultWithStatus(status: versionedFileResult.status);
    }

    final versionedFile = versionedFileResult.value;
    if (versionedFile == null) {
      logsHelper.e("A successful versioned file utility result should always have a valid value");
      assert(false, "Should never fire");
      return const ResultWithStatus(status: StorageRequestResult.genericError);
    }

    return ResultWithStatus(
      status: StorageRequestResult.ok,
      value: (
        locale: localizedVersion.locale,
        version: versionedFile.version,
        filePath: versionedFile.filePath,
        file: versionedFile.file,
      ),
    );
  }
}
