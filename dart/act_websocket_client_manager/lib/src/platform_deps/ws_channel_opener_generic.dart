// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:web_socket_channel/web_socket_channel.dart';

/// Tell that the headers aren't sent: a browser has no way to give them.
const areHeadersSupported = false;

/// Open the channel to the server at [uri], without the [headers].
WebSocketChannel openChannel({
  required Uri uri,
  required Map<String, String> headers,
  Iterable<String>? protocols,
}) => WebSocketChannel.connect(uri, protocols: protocols);
