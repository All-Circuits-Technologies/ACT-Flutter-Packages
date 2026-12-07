// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_oauth2_core/act_oauth2_core.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tests of the types the barrel of act_oauth2_core exports
void main() {
  group('act_oauth2_core', () {
    test('exports the provider url configuration of the default configuration', () {
      expect(<ProviderUrlConf>[], isEmpty);
    });
  });
}
