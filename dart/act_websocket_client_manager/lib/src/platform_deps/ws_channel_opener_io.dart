// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Tell that the headers are sent.
const areHeadersSupported = true;

/// Open the channel to the server at [uri], with the [headers] in the opening handshake.
WebSocketChannel openChannel({
  required Uri uri,
  required Map<String, String> headers,
  Iterable<String>? protocols,
}) => IOWebSocketChannel.connect(uri, headers: headers, protocols: protocols);
