// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_remote_local_vers_file_manager/act_remote_local_vers_file_manager.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tests of the types the barrel of act_remote_local_vers_file_manager exports
void main() {
  group('act_remote_local_vers_file_manager', () {
    test('exports the parser of the version to a file name', () {
      String apply(VersionToFileNameParser parser) => parser('1.0');

      expect(apply((version) => "$version.md"), '1.0.md');
    });
  });
}
