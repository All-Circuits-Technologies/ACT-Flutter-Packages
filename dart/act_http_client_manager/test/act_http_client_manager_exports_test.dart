// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_http_client_manager/act_http_client_manager.dart';
import 'package:test/test.dart';

/// Tests of the types the barrel of act_http_client_manager exports
void main() {
  group('act_http_client_manager', () {
    test('exports the server urls the manager exposes', () {
      expect(<ServerUrls>[], isEmpty);
    });
  });
}
