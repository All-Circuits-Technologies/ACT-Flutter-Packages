// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_foundation/act_foundation.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_splash_screen_manager/src/abs_splash_screen_manager.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Splash screen manager of the desktop applications.
///
/// The splash screen of a desktop application is drawn by its runner, in the window of the
/// application and before the engine is started, and the runner keeps drawing it until it is asked
/// to stop. The manager asks it once the application is ready.
class DesktopSplashScreenManager extends AbsSplashScreenManager {
  /// Channel the runner of the application is reached through.
  @visibleForTesting
  static const channel = MethodChannel("act_splash_screen");

  /// Category the messages of the manager are logged under.
  static const _loggerCategory = "splashScreen";

  /// Logger of the manager.
  ///
  /// It is created in the constructor and not in [initLifeCycle]: the splash screen is also removed
  /// when the initialization of another manager fails, which may happen before this one is
  /// initialized.
  final MixinActLogger _logger;

  /// Class constructor
  ///
  /// A logger is only given by a test which asserts on what the manager says.
  DesktopSplashScreenManager({MixinActLogger? logger})
    : _logger = logger ?? LogsHelper(category: _loggerCategory);

  /// {@macro act_splash_screen_manager.AbsSplashScreenManager.hideNativeSplashScreen}
  ///
  /// The application has to start anyway: a runner which draws no splash screen, or which fails to
  /// remove it, is logged and the splash screen is left as it is.
  @override
  Future<void> hideNativeSplashScreen() async {
    try {
      await channel.invokeMethod<void>("hide");
    } on MissingPluginException {
      // The runner of the application draws no splash screen: there is nothing to remove, and the
      // application has to start anyway.
      _logger.w("The runner of the application draws no splash screen to remove");
    } on PlatformException catch (error) {
      // The runner failed to remove its splash screen: the application has to start anyway
      _logger.e("The runner of the application failed to remove the splash screen: $error");
    }
  }
}
