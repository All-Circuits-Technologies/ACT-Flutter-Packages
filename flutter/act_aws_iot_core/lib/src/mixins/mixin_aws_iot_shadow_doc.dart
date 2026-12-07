// SPDX-FileCopyrightText: 2024 Théo Magne <theo.magne@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:convert';

import 'package:act_aws_iot_core/src/types/shadow_error_code.dart';
import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_dart_utility/act_dart_utility.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

/// This mixin is used to add some utility functions to a class that manipulates shadow documents
/// Shadow documents are json documents that are used to interact with the AWS IoT shadow service
/// Refer to the AWS IoT shadow document here:
/// https://docs.aws.amazon.com/iot/latest/developerguide/device-shadow-document.html
mixin MixinAwsIotShadowDoc on Equatable {
  /// This is the tag that is used to identify an error code in an error document
  @protected
  static const errorCodeTag = 'code';

  /// This is the tag that is used to identify an error message in an error document
  @protected
  static const errorMessageTag = 'message';

  /// This is the tag that is used to identify the version of the shadow
  @protected
  static const versionTag = 'version';

  /// This is the tag that is used to identify the client token of the response/request
  @protected
  static const clientTokenTag = 'clientToken';

  /// This is the tag that is used to identify the timestamp of the document
  @protected
  static const timestampTag = 'timestamp';

  /// This is the tag that is used to identify the state field in a document
  @protected
  static const stateTag = 'state';

  /// This is the tag that is used to identify the desired field in a document
  @protected
  static const desiredTag = 'desired';

  /// This is the tag that is used to identify the reported field in a document
  @protected
  static const reportedTag = 'reported';

  /// The logger category linked to the mixin, used when the caller gives no logger
  static const _loggerCategory = "awsIotShadowDoc";

  /// Get the error code of the document
  ///
  /// The problems are logged with [logger], or with a logger of the mixin when it's null.
  @protected
  static ShadowErrorCode? getErrorCode(Map<String, dynamic> json, {MixinActLogger? logger}) {
    final code = _getInt(json, errorCodeTag, logger);

    if (code == null) {
      return null;
    }

    return ShadowErrorCode.fromCode(code);
  }

  /// Get the version of the document
  ///
  /// The problems are logged with [logger], or with a logger of the mixin when it's null.
  @protected
  static int? getVersion(Map<String, dynamic> json, {MixinActLogger? logger}) =>
      _getInt(json, versionTag, logger);

  /// Get the client token of the document
  ///
  /// The problems are logged with [logger], or with a logger of the mixin when it's null.
  @protected
  static String? getClientToken(Map<String, dynamic> json, {MixinActLogger? logger}) =>
      _getString(json, clientTokenTag, logger);

  /// Get the timestamp of the document
  ///
  /// The problems are logged with [logger], or with a logger of the mixin when it's null.
  @protected
  static int? getTimestamp(Map<String, dynamic> json, {MixinActLogger? logger}) =>
      _getInt(json, timestampTag, logger);

  /// Get the desired state of the document
  ///
  /// The desired state retrieved from shadow can be null
  ///
  /// The problems are logged with [logger], or with a logger of the mixin when it's null.
  @protected
  static Map<String, dynamic>? getDesiredState(
    Map<String, dynamic> json, {
    MixinActLogger? logger,
  }) {
    final result = _getNullableJsonObject(json, desiredTag, logger);
    if (result.isError) {
      return null;
    }

    return result.value ?? {};
  }

  /// Get the reported state of the document
  ///
  /// The problems are logged with [logger], or with a logger of the mixin when it's null.
  @protected
  static Map<String, dynamic>? getReportedState(
    Map<String, dynamic> json, {
    MixinActLogger? logger,
  }) => _getJsonObject(json, reportedTag, logger);

  /// Get the state of the document
  ///
  /// The problems are logged with [logger], or with a logger of the mixin when it's null.
  @protected
  static Map<String, dynamic>? getState(Map<String, dynamic> json, {MixinActLogger? logger}) =>
      _getJsonObject(json, stateTag, logger);

  /// Get the json object for an update request
  @protected
  static Map<String, dynamic> getJsonForUpdateRequest(
    Map<String, dynamic> desiredState,
    int version,
    String clientToken,
  ) => {
    stateTag: {desiredTag: desiredState},
    versionTag: version,
    clientTokenTag: clientToken,
  };

  /// Get a json from a string
  ///
  /// The problems are logged with [logger], or with a logger of the mixin when it's null.
  @protected
  static Map<String, dynamic>? getJsonFromString(String jsonStr, {MixinActLogger? logger}) =>
      JsonUtility.parseJsonBodyToObj(jsonStr, logger: _resolveLogger(logger));

  /// Get the error message of the document
  ///
  /// The problems are logged with [logger], or with a logger of the mixin when it's null.
  @protected
  static String? getErrorMessage(Map<String, dynamic> json, {MixinActLogger? logger}) =>
      _getString(json, errorMessageTag, logger);

  /// Get a json string from a json
  ///
  /// On success, the value is the json string. The status is an error when the json can't be
  /// encoded (for example when it contains an object which has no json representation): the
  /// failure is logged with [logger], or with a logger of the mixin when it's null.
  @protected
  static ResultWithBoolStatus<String> getJsonAsString(
    Map<String, dynamic> json, {
    MixinActLogger? logger,
  }) {
    String? jsonStr;
    var status = BoolResultStatus.error;
    try {
      jsonStr = jsonEncode(json);
      status = BoolResultStatus.success;
    } catch (error) {
      _resolveLogger(logger).e('Failed to encode the json document. Error: $error');
    }

    return ResultWithBoolStatus(status: status, value: jsonStr);
  }

  /// Get an integer from a json
  @protected
  static int? _getInt(Map<String, dynamic> json, String key, MixinActLogger? logger) =>
      JsonUtility.getNotNullOneElement(json: json, key: key, logger: _resolveLogger(logger));

  /// Get a string from a json
  @protected
  static String? _getString(Map<String, dynamic> json, String key, MixinActLogger? logger) =>
      JsonUtility.getNotNullOneElement(json: json, key: key, logger: _resolveLogger(logger));

  /// Get a json object from a json
  @protected
  static Map<String, dynamic>? _getJsonObject(
    Map<String, dynamic> json,
    String key,
    MixinActLogger? logger,
  ) => JsonUtility.getNotNullJsonObject(json: json, key: key, logger: _resolveLogger(logger));

  /// Get a nullabel json object from a json
  @protected
  static ResultWithBoolStatus<Map<String, dynamic>> _getNullableJsonObject(
    Map<String, dynamic> json,
    String key,
    MixinActLogger? logger,
  ) => JsonUtility.getJsonObject(
    json: json,
    key: key,
    canBeUndefined: true,
    logger: _resolveLogger(logger),
  );

  /// Get the logger to log with: the one given by the caller, or a logger of the mixin
  static MixinActLogger _resolveLogger(MixinActLogger? logger) =>
      logger ?? LogsHelper(category: _loggerCategory);
}
