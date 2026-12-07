// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_licenses_manager/act_licenses_manager.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tests of the types the barrel of act_licenses_manager exports
void main() {
  group('act_licenses_manager', () {
    test('exports the element keys model the licenses keys info holds', () {
      expect(<ElementLicensesKeysModel>[], isEmpty);
    });
  });
}
