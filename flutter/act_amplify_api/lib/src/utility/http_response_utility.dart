// SPDX-FileCopyrightText: 2024 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:convert';

import 'package:act_foundation/act_foundation.dart';
import 'package:act_http_core/act_http_core.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:amplify_flutter/amplify_flutter.dart';

/// Contains utility methods to help the management of the [AWSHttpResponse] class
sealed class HttpResponseUtility {
  /// The logger category linked to the class, used when the caller gives no logger
  static const _loggerCategory = "httpResponseUtility";

  /// Try to decode the body of the response
  ///
  /// If a problem occurred, the method returns null. The problem is logged with [logger], or with
  /// a logger of the class when it's null.
  static String? tryDecodeBody(
    AWSHttpResponse response, {
    Encoding encoding = utf8,
    MixinActLogger? logger,
  }) {
    String? decoded;
    try {
      decoded = response.decodeBody(encoding: encoding);
    } catch (error) {
      _resolveLogger(logger).w(
        "An error occurred when tried to decode a response received from AWS server: "
        "$error",
      );
      decoded = null;
    }

    return decoded;
  }

  /// Get the server response status from the [response] given
  static ServerResponseStatus getStatus(AWSHttpResponse response) =>
      ServerResponseStatus.parseFromHttpStatus(response.statusCode);

  /// Get the logger to log with: the one given by the caller, or a logger of the class
  static MixinActLogger _resolveLogger(MixinActLogger? logger) =>
      logger ?? LogsHelper(category: _loggerCategory);
}
