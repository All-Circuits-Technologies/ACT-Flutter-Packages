// SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:ui';

import 'package:act_dart_utility/act_dart_utility.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_intl/act_intl.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_remote_local_vers_file_manager/src/constants/remote_local_vers_file_constants.dart';
import 'package:equatable/equatable.dart';

/// This class is used to store the options for a server local directory.
class RemoteLocalDirOptions extends Equatable {
  /// The logger category linked to the class, used when the caller gives no logger
  static const _loggerCategory = "remoteLocalDirOptions";

  /// The key used to store the locales in the JSON.
  static const _localesKey = "locales";

  /// The key used to store the cache version option in the JSON.
  static const _cacheVersionKey = "cacheVersion";

  /// The key used to store the cache file option in the JSON.
  static const _cacheFileKey = "cacheFile";

  /// Optional locales to search localized files with.
  final List<Locale>? locales;

  /// Optional function for the computation of a file name given a version
  final VersionToFileNameParser? versionToFileName;

  /// Optional caching of version files requests
  final bool? cacheVersion;

  /// Optional caching of final files requests
  final bool? cacheFile;

  /// Class constructor
  const RemoteLocalDirOptions({
    this.locales,
    this.versionToFileName,
    this.cacheVersion,
    this.cacheFile,
  });

  /// Returns a copy of this [RemoteLocalDirOptions] with the given parameters.
  RemoteLocalDirOptions copyWith({
    List<Locale>? locales,
    bool forceLocalesValue = false,
    VersionToFileNameParser? versionToFileName,
    bool forceVersionToFileNameValue = false,
    bool? cacheVersion,
    bool forceCacheVersionValue = false,
    bool? cacheFile,
    bool forceCacheFileValue = false,
  }) => RemoteLocalDirOptions(
    locales: locales ?? (forceLocalesValue ? null : this.locales),
    versionToFileName:
        versionToFileName ?? (forceVersionToFileNameValue ? null : this.versionToFileName),
    cacheVersion: cacheVersion ?? (forceCacheVersionValue ? null : this.cacheVersion),
    cacheFile: cacheFile ?? (forceCacheFileValue ? null : this.cacheFile),
  );

  /// Parses a [RemoteLocalDirOptions] from a JSON map.
  /// Returns `null` if the parsing fails.
  ///
  /// The problems are logged with [logger], or with a logger of the class when it's null.
  static RemoteLocalDirOptions? parseFromJson(Map<String, dynamic> json, {MixinActLogger? logger}) {
    final loggerManager = _resolveLogger(logger);
    final localsResult = JsonUtility.getElementsList<Locale, String>(
      json: json,
      key: _localesKey,
      canBeUndefined: true,
      castElemValueFunc: (toCast) => LocaleUtility.localeFromString(string: toCast),
      logger: loggerManager,
    );

    final cacheVersionResult = JsonUtility.getOnePrimaryElement<bool>(
      json: json,
      key: _cacheVersionKey,
      canBeUndefined: true,
      logger: loggerManager,
    );

    final cacheFileResult = JsonUtility.getOnePrimaryElement<bool>(
      json: json,
      key: _cacheFileKey,
      canBeUndefined: true,
      logger: loggerManager,
    );

    if (localsResult.isError || cacheVersionResult.isError || cacheFileResult.isError) {
      loggerManager.w("We failed to parse the RemoteLocalDirOptions model from JSON");
      return null;
    }

    return RemoteLocalDirOptions(
      locales: localsResult.value,
      cacheFile: cacheFileResult.value,
      cacheVersion: cacheVersionResult.value,
    );
  }

  /// Get the logger to log with: the one given by the caller, or a logger of the class
  static MixinActLogger _resolveLogger(MixinActLogger? logger) =>
      logger ?? LogsHelper(category: _loggerCategory);

  /// Contains the class properties
  @override
  List<Object?> get props => [locales, versionToFileName, cacheVersion, cacheFile];
}
