// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:typed_data';

import 'package:act_foundation/act_foundation.dart';
import 'package:act_halo_abstract/act_halo_abstract.dart';
import 'package:act_logger_manager/act_logger_manager.dart';

/// The HALO BLE request result
class HaloBleRequestResult extends HaloRequestResult {
  /// Fixed number of bytes in data received
  static const fixedNumberOfBytesInDataReceived = 4;

  /// The index of cmd id
  static const cmdIdIdx = 0;

  /// The index of error enum
  static const errorEnumIdx = 1;

  /// The index of value number
  static const valueNbIdx = 2;

  /// The index of request id
  static const requestIdIdx = 3;

  /// The logger category linked to the class, used when the caller gives no logger
  static const _loggerCategory = "haloBleRequestResult";

  /// The command id received with the result
  final HaloCmdId cmdId;

  /// Class constructor
  const HaloBleRequestResult({
    required this.cmdId,
    required super.requestId,
    required super.status,
    super.value,
    super.nbValues,
  });

  /// Helpful constructor to manage success request result
  const HaloBleRequestResult.success({required super.requestId, required super.value})
    : cmdId = HaloCmdId.ack,
      super(status: HaloErrorType.noError, nbValues: 0);

  /// Helpful constructor to manager error in the request result
  const HaloBleRequestResult.error({required super.requestId, required super.status})
    : cmdId = HaloCmdId.unknown,
      super.error();

  /// Parse the result received from device and create [HaloBleRequestResult] from it
  ///
  /// The problems are logged with [logger], or with a logger of the class when it's null.
  static HaloBleRequestResult? parseResultFromDevice({
    required MixinHaloRequestId requestId,
    required Uint8List deviceResult,
    MixinActLogger? logger,
  }) {
    final parsingLogger = _resolveLogger(logger);

    if (deviceResult.length != fixedNumberOfBytesInDataReceived) {
      parsingLogger.w(
        "The size of the response received (after an HALO request) isn't equal of what "
        "we expect: $fixedNumberOfBytesInDataReceived",
      );
      return null;
    }

    final cmdId = HaloCmdId.parseValue(deviceResult[cmdIdIdx]);
    if (cmdId == HaloCmdId.unknown) {
      parsingLogger.w("The command id received is unknown: $cmdId");
    }

    final error = HaloErrorType.parseValue(deviceResult[errorEnumIdx]);
    if (error == HaloErrorType.unknown) {
      parsingLogger.w("An error occurred in the device but its unknown: $error");
    }

    if (requestId.rawValue != deviceResult[requestIdIdx]) {
      parsingLogger.w(
        "We expect an answer to the request: $requestId, but we received a result for "
        "the request: ${deviceResult[requestIdIdx]}, can't proceed",
      );
      return null;
    }

    return HaloBleRequestResult(
      status: error,
      requestId: requestId,
      cmdId: cmdId,
      nbValues: deviceResult[valueNbIdx],
    );
  }

  /// Get the logger to log with: the one given by the caller, or a logger of the class
  static MixinActLogger _resolveLogger(MixinActLogger? logger) =>
      logger ?? LogsHelper(category: _loggerCategory);

  /// Class properties
  @override
  List<Object?> get props => [...super.props, cmdId];
}
