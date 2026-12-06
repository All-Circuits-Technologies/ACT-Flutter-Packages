// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_foundation/act_foundation.dart';
import 'package:act_halo_abstract/act_halo_abstract.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_ocsigen_halo_manager/src/types/ocsigen_wifi_auth_mode.dart';
import 'package:equatable/equatable.dart';

/// Represents the result of the WiFi complete scan retrieved from Device
class OcsigenWiFiCompleteScanResult extends Equatable {
  /// The number of elements contained in the result received from device
  static const elementsNb = 4;

  /// The index of the SSID in the result received from device
  static const ssidIdx = 0;

  /// The index of the RSSI in the result received from device
  static const rssiIdx = 1;

  /// The index of the channel number in the result received from device
  static const channelNbIdx = 2;

  /// The index of the auth mode in the result received from device
  static const authModeIdx = 3;

  /// The logger category linked to the class, used when the caller gives no logger
  static const _loggerCategory = "ocsigenWiFiCompleteScanResult";

  /// The ssid contained in the WiFi complete scan
  final String ssid;

  /// The rssi contained in the WiFi complete scan
  final int rssi;

  /// The channel nb contained in the WiFi complete scan
  final int channelNb;

  /// The auth mode contained in the WiFi complete scan
  final OcsigenWiFiAuthMode authMode;

  /// The private constructor
  const OcsigenWiFiCompleteScanResult._({
    required this.ssid,
    required this.rssi,
    required this.channelNb,
    required this.authMode,
  });

  /// Parse the packet received from Device to the [OcsigenWiFiCompleteScanResult]
  ///
  /// If an error occurred in the parsing, the method returns null
  ///
  /// The parsing problems are logged with [logger], or with a logger of the class when it's null.
  static List<OcsigenWiFiCompleteScanResult>? parseFromDevice(
    HaloPayloadPacket packet, {
    MixinActLogger? logger,
  }) {
    final parsingLogger = _resolveLogger(logger);
    final length = packet.elementsNb;

    if ((length % elementsNb) != 0) {
      parsingLogger.w(
        "The list of WiFi complete info isn't well formatted, the number of elements "
        "is not a modulo of $elementsNb",
      );
      return null;
    }

    final elements = <OcsigenWiFiCompleteScanResult>[];
    for (var idx = 0; idx < length; idx = idx + elementsNb) {
      final ssid = packet.getString(idx + ssidIdx, logger: parsingLogger).data;

      if (ssid == null) {
        parsingLogger.w(
          "The element at the idx: ${idx + ssidIdx} isn't a string ssid, we can't "
          "parse the Ocsigen WiFi complete scan result",
        );
        return null;
      }

      final rssi = packet.getInt(idx + rssiIdx, logger: parsingLogger).data;

      if (rssi == null) {
        parsingLogger.w(
          "The element at the idx: ${idx + rssiIdx} isn't an int rssi, we can't "
          "parse the Ocsigen WiFi complete scan result",
        );
        return null;
      }

      final channelNb = packet.getUInt(idx + channelNbIdx, logger: parsingLogger).data;

      if (channelNb == null) {
        parsingLogger.w(
          "The element at the idx: ${idx + channelNbIdx} isn't an uint channel nb, we "
          "can't parse the Ocsigen WiFi complete scan result",
        );
        return null;
      }

      final authModeValue = packet.getUInt(idx + authModeIdx, logger: parsingLogger).data;

      if (authModeValue == null) {
        parsingLogger.w(
          "The element at the idx: ${idx + authModeIdx} isn't an uint auth mode, we "
          "can't parse the Ocsigen WiFi complete scan result",
        );
        return null;
      }

      final authMode = OcsigenWiFiAuthMode.parseValue(authModeValue);

      if (authMode == OcsigenWiFiAuthMode.wiFiAuthUnknown) {
        parsingLogger.w("The ocsigen WiFi auth mode isn't known: $authModeValue, we continue");
      }

      elements.add(
        OcsigenWiFiCompleteScanResult._(
          ssid: ssid,
          rssi: rssi,
          channelNb: channelNb,
          authMode: authMode,
        ),
      );
    }

    return elements;
  }

  /// Get the logger to log with: the one given by the caller, or a logger of the model
  static MixinActLogger _resolveLogger(MixinActLogger? logger) =>
      logger ?? LogsHelper(category: _loggerCategory);

  /// Class properties
  @override
  List<Object?> get props => [ssid, rssi, channelNb, authMode];
}
