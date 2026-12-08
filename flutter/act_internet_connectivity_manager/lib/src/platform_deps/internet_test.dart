// SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_foundation/act_foundation.dart';
import "package:act_internet_connectivity_manager/src/platform_deps/internet_test_generic.dart"
    if (dart.library.io) "package:act_internet_connectivity_manager/src/platform_deps/internet_test_io.dart"
    as internet_test;

/// This is the internet test class, used to test if the device is connected to the internet.
sealed class InternetTest {
  /// This method tests if the device is connected to the internet.
  ///
  /// To do so, it requests a distant server and returns true if the distant server responds
  ///
  /// The server has [timeout] to answer. The failure of the request is logged with [logger].
  static Future<bool> requestUriAndTestIfConnectionOk({
    required Uri uri,
    required Duration timeout,
    required MixinActLogger logger,
  }) async =>
      internet_test.requestUriAndTestIfConnectionOk(uri: uri, timeout: timeout, logger: logger);
}
