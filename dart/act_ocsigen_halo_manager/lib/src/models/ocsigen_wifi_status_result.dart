// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_foundation/act_foundation.dart';
import 'package:act_halo_abstract/act_halo_abstract.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_ocsigen_halo_manager/src/types/ocsigen_wifi_urc.dart';
import 'package:equatable/equatable.dart';

/// Represents the result of the WiFi status retrieved from Device
class OcsigenWiFiStatusResult extends Equatable {
  /// The number of elements contained in the result received from device
  static const elementsNb = 5;

  /// The index of the SSID in the result received from device
  static const ssidIdx = 0;

  /// The index of the ip in the result received from device
  static const ipIdx = 1;

  /// The index of the netmask in the result received from device
  static const netmaskIdx = 2;

  /// The index of the gateway in the result received from device
  static const gatewayIdx = 3;

  /// The index of the urc in the result received from device
  static const urcIdx = 4;

  /// The logger category linked to the class, used when the caller gives no logger
  static const _loggerCategory = "ocsigenWiFiStatusResult";

  /// The ssid contained in the WiFi status
  final String ssid;

  /// The ip contained in the WiFi status
  final String ip;

  /// The netmask contained in the WiFi status
  final String netmask;

  /// The gateway contained in the WiFi status
  final String gateway;

  /// The urc contained in the WiFi status
  final OcsigenWiFiUrc urc;

  /// Private constructor
  const OcsigenWiFiStatusResult._({
    required this.ssid,
    required this.ip,
    required this.netmask,
    required this.gateway,
    required this.urc,
  });

  /// Parse the packet received from Device to the [OcsigenWiFiStatusResult]
  ///
  /// If an error occurred in the parsing, the method returns null
  ///
  /// The parsing problems are logged with [logger], or with a logger of the class when it's null.
  static List<OcsigenWiFiStatusResult>? parseFromDevice(
    HaloPayloadPacket packet, {
    MixinActLogger? logger,
  }) {
    final parsingLogger = _resolveLogger(logger);
    final length = packet.elementsNb;

    if ((length % elementsNb) != 0) {
      parsingLogger.w(
        "The list of WiFi status isn't well formatted, the number of elements "
        "is not a modulo of $elementsNb",
      );
      return null;
    }

    final elements = <OcsigenWiFiStatusResult>[];
    for (var idx = 0; idx < length; idx = idx + elementsNb) {
      final ssid = packet.getString(idx + ssidIdx, logger: parsingLogger).data;

      if (ssid == null) {
        parsingLogger.w(
          "The element at the idx: ${idx + ssidIdx} isn't a string ssid, we can't "
          "parse the Ocsigen WiFi status result",
        );
        return null;
      }

      final ip = packet.getString(idx + ipIdx, logger: parsingLogger).data;

      if (ip == null) {
        parsingLogger.w(
          "The element at the idx: ${idx + ipIdx} isn't a string ip, we can't "
          "parse the Ocsigen WiFi status result",
        );
        return null;
      }

      final netmask = packet.getString(idx + netmaskIdx, logger: parsingLogger).data;

      if (netmask == null) {
        parsingLogger.w(
          "The element at the idx: ${idx + netmaskIdx} isn't a string netmask, we "
          "can't parse the Ocsigen WiFi status result",
        );
        return null;
      }

      final gateway = packet.getString(idx + gatewayIdx, logger: parsingLogger).data;

      if (gateway == null) {
        parsingLogger.w(
          "The element at the idx: ${idx + gatewayIdx} isn't a string gateway, we "
          "can't parse the Ocsigen WiFi status result",
        );
        return null;
      }

      final urcValue = packet.getUInt(idx + urcIdx, logger: parsingLogger).data;

      if (urcValue == null) {
        parsingLogger.w(
          "The element at the idx: ${idx + gatewayIdx} isn't a uint8 urc, we "
          "can't parse the Ocsigen WiFi status result",
        );
        return null;
      }

      final urc = OcsigenWiFiUrc.parseValue(urcValue);

      if (urc == OcsigenWiFiUrc.unknown) {
        parsingLogger.w("The ocsigen WiFi urc isn't known, we continue");
      }

      elements.add(
        OcsigenWiFiStatusResult._(ssid: ssid, ip: ip, netmask: netmask, gateway: gateway, urc: urc),
      );
    }

    return elements;
  }

  /// Get the logger to log with: the one given by the caller, or a logger of the model
  static MixinActLogger _resolveLogger(MixinActLogger? logger) =>
      logger ?? LogsHelper(category: _loggerCategory);

  /// Class properties
  @override
  List<Object?> get props => [ssid, ip, netmask, gateway, urc];
}
