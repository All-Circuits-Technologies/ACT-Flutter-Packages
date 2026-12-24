// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:convert';

/// Carry a token in the sub protocols of the opening handshake.
///
/// A browser lets no application choose the headers of the handshake: the sub protocols are the
/// only value the client gives which reaches the server before the connection is accepted.
sealed class WsTokenProtocolUtility {
  /// The sub protocol which comes with the token, and which the server can answer with.
  ///
  /// A browser closes the connection when the server answers with none of the sub protocols it
  /// asked for, and the server must not send the token back.
  static const authProtocol = "act.auth";

  /// The start of the sub protocol which carries the token
  static const _tokenProtocolPrefix = "$authProtocol.bearer.";

  /// The padding of the base 64, which a sub protocol doesn't accept
  static const _base64Padding = "=";

  /// Get the sub protocols which carry the [token].
  static List<String> toProtocols({required String token}) {
    final encodedToken = base64Url.encode(utf8.encode(token)).replaceAll(_base64Padding, "");

    return [authProtocol, "$_tokenProtocolPrefix$encodedToken"];
  }

  /// Read the token the [protocols] carry, and the protocols which are left without it.
  ///
  /// The token is null when the [protocols] carry none, several ones, or one which can't be
  /// decoded.
  static ({String? token, List<String> otherProtocols}) extractToken(Iterable<String> protocols) {
    final encodedTokens = <String>[];
    final otherProtocols = <String>[];
    for (final protocol in protocols) {
      if (protocol.startsWith(_tokenProtocolPrefix)) {
        encodedTokens.add(protocol.substring(_tokenProtocolPrefix.length));
      } else {
        otherProtocols.add(protocol);
      }
    }

    return (
      token: encodedTokens.length == 1 ? _tryToDecode(encodedTokens.single) : null,
      otherProtocols: otherProtocols,
    );
  }

  /// Decode the [encodedToken], or return null if it isn't well formatted.
  static String? _tryToDecode(String encodedToken) {
    String? token;
    try {
      token = utf8.decode(base64Url.decode(base64Url.normalize(encodedToken)));
    } on FormatException {
      // The caller tells that the token isn't readable: it knows which client sent it
      token = null;
    }

    return token;
  }
}
