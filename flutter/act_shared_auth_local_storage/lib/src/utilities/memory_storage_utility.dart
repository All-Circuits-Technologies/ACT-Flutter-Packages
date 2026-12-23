// SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:convert';

import 'package:act_foundation/act_foundation.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_shared_auth/act_shared_auth.dart';
import 'package:act_shared_auth_local_storage/src/models/auth_user_ids.dart';

/// Utility class to manage memory storage for the auth local storage
///
/// The methods which log take an optional [MixinActLogger]: when it's null, the utility logs with a
/// logger of its own. They can still be used as tear-offs, to parse the items of a storage.
sealed class MemoryStorageUtility {
  /// The logger category linked to this utility, used when the caller gives no logger
  static const _loggerCategory = "memoryStorage";

  /// This is used to identify the auth tokens element in logs
  static const _authTokensLogName = "auth tokens";

  /// This is used to identify the auth user ids element in logs
  static const _authUserIdsLogName = "auth user ids";

  /// Convert the given [tokens] to a string representation
  ///
  /// The string result can be used to store data in the secure storage
  static String convertAuthTokensForStorage(AuthTokens tokens) => jsonEncode(tokens.toJson());

  /// Try to convert the [AuthTokens] from a given string [value]
  ///
  /// Return null if the [value] is null or if we failed to convert the value (the problems are
  /// logged with [logger]).
  static AuthTokens? convertAuthTokensFromStorage(String? value, {MixinActLogger? logger}) =>
      _convertFromStorage(
        value: value,
        elementName: _authTokensLogName,
        classFactory: (json, logger) => AuthTokens.fromJson(json, logger: logger),
        logger: logger,
      );

  /// Convert [AuthUserIds] to a string which can be stored in memory
  static String convertAuthUserIdsForStorage(AuthUserIds userIds) => jsonEncode(userIds.toJson());

  /// Try to convert the [AuthUserIds] from a given string [value]
  ///
  /// Return null if the [value] is null or if we failed to convert the value (the problems are
  /// logged with [logger]).
  static AuthUserIds? convertAuthUserIdsFromStorage(String? value, {MixinActLogger? logger}) =>
      _convertFromStorage(
        value: value,
        elementName: _authUserIdsLogName,
        classFactory: (json, logger) => AuthUserIds.fromJson(json, logger: logger),
        logger: logger,
      );

  /// Convert the string [value] got from storage to a T value thanks to the [classFactory] method.
  ///
  /// We consider that the [value] contains stringified JSON object. [elementName] is the name
  /// used for logging
  ///
  /// The [classFactory] is given the logger to log the parsing problems with, which is [logger] or
  /// a logger of the utility when it's null.
  ///
  /// Return null if the [value] is null or if we failed to convert the value.
  static T? _convertFromStorage<T>({
    required String? value,
    required String elementName,
    required T? Function(Map<String, dynamic> json, MixinActLogger logger) classFactory,
    MixinActLogger? logger,
  }) {
    if (value == null) {
      // Nothing to convert
      return null;
    }

    final conversionLogger = _resolveLogger(logger);
    Map<String, dynamic>? json;
    try {
      final tmpJson = jsonDecode(value);
      if (tmpJson is Map<String, dynamic>) {
        json = tmpJson;
      } else {
        conversionLogger.w(
          "The $elementName stored in the secured storage is not a JSON object, we can't convert "
          "it",
        );
      }
    } catch (error) {
      // The error quotes an extract of the value, which is a secret: only its type is logged
      conversionLogger.w(
        "The $elementName stored in the secured storage is not a JSON, we can't convert it: "
        "${error.runtimeType}",
      );
    }

    if (json == null) {
      return null;
    }

    return classFactory(json, conversionLogger);
  }

  /// Get the logger to log with: the one given by the caller, or a logger of the utility
  static MixinActLogger _resolveLogger(MixinActLogger? logger) =>
      logger ?? LogsHelper(category: _loggerCategory);
}
