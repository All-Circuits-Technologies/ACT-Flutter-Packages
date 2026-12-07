// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_config_manager/act_dart_config_manager.dart';
import 'package:test/test.dart';

/// Tests of the types the barrel of act_dart_config_manager exports
void main() {
  group('act_dart_config_manager', () {
    test('exports the base class of the config variables', () {
      const AbsConfigVar<int> variable = ConfigVar<int>('key');

      expect(variable.key, 'key');
    });

    test('exports the base class of the parser config variables', () {
      expect(<AbsParserConfigVar<int, String>>[], isEmpty);
    });
  });
}
