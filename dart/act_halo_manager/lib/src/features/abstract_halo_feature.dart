// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_foundation/act_foundation.dart';
import 'package:act_halo_manager/src/models/halo_manager_config.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:meta/meta.dart';

/// Defines the abstract for all HALO features
abstract class AbstractHaloFeature<HardwareType> {
  /// The logger category linked to the features
  static const _loggerCategory = "haloFeature";

  /// The expected HALO manager config
  final HaloManagerConfig<HardwareType> haloManagerConfig;

  /// The logger of the feature.
  ///
  /// It's a sub logger of the parent logger given to the constructor, or a logger on its own when
  /// there is no parent logger.
  @protected
  final MixinActLogger logger;

  /// Class constructor
  ///
  /// [parentLogger] is the logger the feature creates its own logger from (the one of the HALO
  /// manager, for instance); when it's null, the feature logs with a logger which hasn't any
  /// parent.
  AbstractHaloFeature({required this.haloManagerConfig, MixinActLogger? parentLogger})
    : logger =
          parentLogger?.createAbsSubLogger(subCategory: _loggerCategory) ??
          LogsHelper(category: _loggerCategory);
}
