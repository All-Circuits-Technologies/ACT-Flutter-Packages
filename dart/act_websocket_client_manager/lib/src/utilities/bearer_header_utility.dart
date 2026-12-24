// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_http_core/act_http_core.dart';

/// Write and read a bearer token in the headers of the opening handshake.
sealed class BearerHeaderUtility {
  /// Get the header which carries the [token].
  static Map<String, String> toHeader({required String token}) => {
    HeaderConstants.authorizationHeaderKey: HeaderConstants.authBearer.replaceFirst(
      HeaderConstants.tokenBearerKey,
      token,
    ),
  };

  /// Read the bearer token of the [headers].
  ///
  /// Return null when the [headers] hold anything else than a bearer token.
  static String? extractOnlyToken(Map<String, String> headers) {
    if (headers.length != 1) {
      return null;
    }

    final header = headers.entries.single;
    const valueStart = "${HeaderConstants.authBearerKey} ";
    if (header.key.toLowerCase() != HeaderConstants.authorizationHeaderKey.toLowerCase() ||
        !header.value.startsWith(valueStart)) {
      return null;
    }

    return header.value.substring(valueStart.length);
  }
}
