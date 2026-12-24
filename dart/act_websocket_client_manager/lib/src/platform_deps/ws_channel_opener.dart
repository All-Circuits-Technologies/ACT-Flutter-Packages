// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_websocket_client_manager/src/platform_deps/ws_channel_opener_generic.dart'
    if (dart.library.io) 'package:act_websocket_client_manager/src/platform_deps/ws_channel_opener_io.dart'
    as platform_opener;
import 'package:web_socket_channel/web_socket_channel.dart';

/// Open the channel to a WebSocket server the way the platform allows it.
sealed class WsChannelOpener {
  /// Tell whether the platform sends the headers it is given in the opening handshake.
  ///
  /// A browser doesn't.
  static bool get areHeadersSupported => platform_opener.areHeadersSupported;

  /// Open the channel to the server at [uri].
  ///
  /// The [headers] are ignored when [areHeadersSupported] is false.
  static WebSocketChannel open({
    required Uri uri,
    required Map<String, String> headers,
    Iterable<String>? protocols,
  }) => platform_opener.openChannel(uri: uri, headers: headers, protocols: protocols);
}
