// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_foundation/act_foundation.dart';
import 'package:act_halo_abstract/act_halo_abstract.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_ocsigen_halo_manager/src/types/ocsigen_wifi_connect_status.dart';
import 'package:equatable/equatable.dart';

/// This represents the result of the WiFi connect method
class OcsigenWiFiConnectResult extends Equatable {
  /// The logger category linked to the class, used when the caller gives no logger
  static const _loggerCategory = "ocsigenWiFiConnectResult";

  /// The status of the OCSIGEN WiFi connect method
  final OcsigenWiFiConnectStatus status;

  /// Contains the real error value retrieved from the device (useful when the error isn't known by
  /// the API)
  final int errorValue;

  /// The private constructor
  const OcsigenWiFiConnectResult._({required this.status, required this.errorValue});

  /// Parse the packet received from Device to the [OcsigenWiFiConnectResult]
  ///
  /// If an error occurred in the parsing, the method returns null
  ///
  /// The parsing problems are logged with [logger], or with a logger of the class when it's null.
  static OcsigenWiFiConnectResult? parseFromDevice(
    HaloPayloadPacket packet, {
    MixinActLogger? logger,
  }) {
    final parsingLogger = _resolveLogger(logger);
    final length = packet.elementsNb;

    if (length != 1) {
      parsingLogger.w(
        "The result received after trying to connect to the WiFi isn't well formatted, "
        "we haven't received one element has expected",
      );
      return null;
    }

    final tmpErrorValue = packet.getUInt(0, logger: parsingLogger).data;

    if (tmpErrorValue == null) {
      parsingLogger.w(
        "The first element isn't an unsigned integer, we can't parse the Ocsigen WiFi "
        "connect result",
      );
      return null;
    }

    final tmpStatus = OcsigenWiFiConnectStatus.parseValue(tmpErrorValue);

    return OcsigenWiFiConnectResult._(status: tmpStatus, errorValue: tmpErrorValue);
  }

  /// Get the logger to log with: the one given by the caller, or a logger of the model
  static MixinActLogger _resolveLogger(MixinActLogger? logger) =>
      logger ?? LogsHelper(category: _loggerCategory);

  /// Class properties
  @override
  List<Object?> get props => [status, errorValue];
}
