// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_ble_manager/act_ble_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';

/// This is the abstract class for defining all the HALO characteristics
abstract class AbstractHaloCharacteristic extends AbstractCharacteristicInfo {
  /// The logger category linked to the characteristics
  static const _loggerCategory = "haloCharacteristic";

  /// The logs helper of the characteristic
  ///
  /// It's a sub logger of the parent logger given to the constructor, or a logger on its own when
  /// there is no parent logger.
  final LogsHelper logsHelper;

  /// Say if the characteristic may notify and can be subscribed
  @override
  bool get hasNotification => false;

  /// Class constructor
  ///
  /// `parentLogsHelper` is the logger the characteristic creates its own logger from (the one of
  /// the HALO BLE companion or of the BLE manager, for instance); when it's null, the
  /// characteristic logs with a logger which hasn't any parent.
  AbstractHaloCharacteristic({
    required super.name,
    required super.uuid,
    required super.scope,
    super.receiveType,
    super.sendType,
    LogsHelper? parentLogsHelper,
  }) : logsHelper =
           parentLogsHelper?.createSubLogger(subCategory: _loggerCategory) ??
           LogsHelper(category: _loggerCategory);
}
