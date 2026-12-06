// SPDX-FileCopyrightText: 2023 Nicolas Butet <nicolas.butet@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_foundation/act_foundation.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:url_launcher/url_launcher.dart';

/// Contains useful methods to launch url
///
/// The methods which log take an optional [MixinActLogger]: when it's null, the utility logs with a
/// logger of its own.
sealed class UrlLauncherUtility {
  /// The logger category linked to this utility, used when the caller gives no logger
  static const _loggerCategory = "urlLauncher";

  /// Open the given URL in the app browser
  ///
  /// Returns false if the URI can't be open (for instance, if you haven't added the needed info
  /// in the Android manifest or Info.plist) or if the url launcher plugin failed (the error is
  /// logged with [logger])
  static Future<bool> openUrlInBrowser(Uri uri, {MixinActLogger? logger}) async {
    final launchLogger = _resolveLogger(logger);
    var isLaunched = false;
    try {
      final canLaunch = await canLaunchUrl(uri);
      if (canLaunch) {
        isLaunched = await launchUrl(uri);
      } else {
        launchLogger.w("We can't launch the url: ${uri.path}");
      }
    } catch (error) {
      launchLogger.e("An error occurred when tried to launch the url ${uri.path}: $error");
      isLaunched = false;
    }

    return isLaunched;
  }

  /// Get the logger to log with: the one given by the caller, or a logger of the utility
  static MixinActLogger _resolveLogger(MixinActLogger? logger) =>
      logger ?? LogsHelper(category: _loggerCategory);
}
