// SPDX-FileCopyrightText: 2025 Anthony Loiseau <anthony.loiseau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:io';

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_remote_local_vers_file_manager/src/constants/remote_local_vers_file_constants.dart'
    as server_local_vers_file_constants;
import 'package:act_remote_storage_manager/act_remote_storage_manager.dart';

/// This pseudo-class contains versioned file helper static functions.
///
/// {@template act_remote_local_vers_file_manager.VersionedFileUtility.serverRequirements}
/// Versioned files are expected to follow a specific filesystem layout:
/// - they must be handled within a dedicated folder
/// - Such folder must contain a "current" stamp file as well as wanted sibling file
///   whose name is computed from the content of "current" stamp file.
///
/// Example:
/// - my_file/current   # ex: "v2"
/// - my_file/v1.md
/// - my_file/v2.md
/// {@endtemplate}
sealed class VersionedFileUtility {
  /// Get a versioned file within [storage] [dirId] folder.
  ///
  /// Name of the file to find is computed from its version using [versionToFileName].
  ///
  /// {@template act_remote_local_vers_file_manager.VersionedFileUtility.versionOverride}
  /// An explicit [versionOverride] can be given to retrieve this version of the file instead of
  /// current version of it. This can also be used as an accelerator when caller already know
  /// the current version, saving one read operation.
  /// {@endtemplate}
  ///
  /// Result can be cached or not by [storage] using [cacheVersion] and [cacheFile] which
  /// respectively enable caching of the content of "current" file or of result versioned file.
  ///
  /// If the status is [StorageRequestResult.ok], the value is the version with the path and the
  /// file of the versioned file. Otherwise, there is no value.
  static Future<
    ResultWithStatus<StorageRequestResult, ({String version, String filePath, File file})>
  >
  getVersionedFile({
    required AbsRemoteStorageManager storage,
    required String dirId,
    required String Function(String) versionToFileName,
    String? versionOverride,
    required bool cacheVersion,
    required bool cacheFile,
    required LogsHelper logsHelper,
  }) async {
    var versionToFetch = versionOverride;

    // Conditionally fetch current version from storage server
    if (versionToFetch == null) {
      final versionRequestResult = await getFileCurrentVersion(
        storage: storage,
        dirId: dirId,
        cacheVersion: cacheVersion,
        logsHelper: logsHelper,
      );

      if (versionRequestResult.isError) {
        return ResultWithStatus(status: versionRequestResult.status);
      }

      versionToFetch = versionRequestResult.value;

      if (versionToFetch == null) {
        logsHelper.e("A successful getFileCurrentVersion call should always return a version");
        assert(false, "Should never fire");
        return const ResultWithStatus(status: StorageRequestResult.genericError);
      }
    }

    // Fetched versioned file
    final versionedFileName = versionToFileName(versionToFetch);
    final versionedFilePath = [dirId, versionedFileName].join(storage.getPathSeparator());
    final fileFetchResult = await storage.getFile(versionedFilePath, useCache: cacheFile);

    if (fileFetchResult.isError) {
      return ResultWithStatus(status: fileFetchResult.status);
    }

    final fetchedFile = fileFetchResult.value;
    if (fetchedFile == null) {
      logsHelper.e("A successful storage download result should always have a file");
      assert(false, "Should never fire");
      return const ResultWithStatus(status: StorageRequestResult.genericError);
    }

    return ResultWithStatus(
      status: StorageRequestResult.ok,
      value: (version: versionToFetch, filePath: versionedFilePath, file: fetchedFile),
    );
  }

  /// Fetch current version of a versioned file.
  ///
  /// That is, read "version" file within [storage] [dirId] folder, optionally caching result
  /// using [cacheVersion].
  ///
  /// If the status is [StorageRequestResult.ok], the value is the current version. Otherwise, there
  /// is no value. The status is [StorageRequestResult.ioError] if the "current" file can't be read
  /// and [StorageRequestResult.genericError] if it is empty.
  static Future<ResultWithStatus<StorageRequestResult, String>> getFileCurrentVersion({
    required AbsRemoteStorageManager storage,
    required String dirId,
    required bool cacheVersion,
    required LogsHelper logsHelper,
  }) async {
    // Get "current" file, fail upon any issue
    final fileResult = await storage.getFile(
      [
        dirId,
        server_local_vers_file_constants.currentVersionStampFileName,
      ].join(storage.getPathSeparator()),
      useCache: cacheVersion,
    );

    if (fileResult.isError) {
      return ResultWithStatus(status: fileResult.status);
    }

    final currentFile = fileResult.value;
    if (currentFile == null) {
      logsHelper.e("A successful storage download result should always have a file");
      assert(false, "Should never fire");
      return const ResultWithStatus(status: StorageRequestResult.genericError);
    }

    // Read "current" file, fail upon any issue
    String? currentContent;
    try {
      currentContent = await currentFile.readAsString();
    } catch (error) {
      logsHelper.e("Failed to read the current version file ${currentFile.path}: $error");
    }

    if (currentContent == null) {
      return const ResultWithStatus(status: StorageRequestResult.ioError);
    }

    final version = currentContent.trim();
    if (version.isEmpty) {
      return const ResultWithStatus(status: StorageRequestResult.genericError);
    }

    // Success
    return ResultWithStatus(status: StorageRequestResult.ok, value: version);
  }
}
