// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_licenses_manager/src/models/abs_license_packages.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:flutter/foundation.dart';

/// {@macro act_licenses_manager.AbsLicensePackages}
///
/// This class is a concrete implementation of [AbsLicensePackages] with a license loaded from an
/// asset file.
class AssetLicensePackages extends AbsLicensePackages {
  /// The logger category linked to the class, used when the caller gives no logger
  static const _loggerCategory = "assetLicense";

  /// The path of the license file.
  final String licensePath;

  /// Class constructor
  const AssetLicensePackages({
    required super.licenseKey,
    required super.packageNames,
    required this.licensePath,
  });

  /// {@macro act_licenses_manager.abs_license_packages.paragraphs_loader}
  @override
  Future<LicenseEntry?> paragraphsLoader({MixinActLogger? logger}) async {
    final loadingLogger = _resolveLogger(logger);
    final assetBundle = await AssetsBundleUtility.loadStringFromAssetBundle(
      licensePath,
      logger: loadingLogger,
    );

    if (assetBundle.status != AssetsBundleResult.ok || assetBundle.value == null) {
      loadingLogger.w("The license file at path $licensePath could not be loaded, skipping it.");
      return null;
    }

    return LicenseEntryWithLineBreaks(packageNames, assetBundle.value!);
  }

  /// Get the logger to log with: the one given by the caller, or a logger of the class
  static MixinActLogger _resolveLogger(MixinActLogger? logger) =>
      logger ?? LogsHelper(category: _loggerCategory);

  /// {@macro act_licenses_manager.AbsLicensePackages.props}
  @override
  List<Object?> get props => [...super.props, licensePath];
}
