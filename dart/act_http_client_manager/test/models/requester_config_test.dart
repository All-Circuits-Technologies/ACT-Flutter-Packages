// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_http_client_manager/act_http_client_manager.dart';
import 'package:test/test.dart';

/// The configuration of a requester which reaches a local server, waiting [timeout] for an answer.
RequesterConfig _config({Duration timeout = const Duration(seconds: 10)}) => RequesterConfig(
  loggerEnabled: true,
  loggerCategory: "aClient",
  defaultTimeout: timeout,
  defaultServerInfo: const RequesterServerUrlConfig(
    isUsingSsl: false,
    hostname: "localhost",
    port: 8080,
  ),
);

/// Tests of the requester configuration
void main() {
  group("RequesterConfig", () {
    test("is the same configuration as another one which carries the same parameters", () {
      expect(_config(), _config());
      expect(_config().hashCode, _config().hashCode);
    });

    test("is another configuration when only its default timeout differs", () {
      expect(_config(), isNot(_config(timeout: const Duration(seconds: 30))));
    });
  });
}
