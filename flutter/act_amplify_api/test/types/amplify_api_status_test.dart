// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_amplify_api/act_amplify_api.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tests of the status of the requests sent to a REST API.
void main() {
  group("AmplifyApiStatus", () {
    test("is a success for ok only", () {
      final successes = AmplifyApiStatus.values.where((status) => status.isSuccess);

      expect(successes, [AmplifyApiStatus.ok]);
    });

    test("is an error for every status but ok", () {
      final errors = AmplifyApiStatus.values.where((status) => status.isError);

      expect(errors.length, AmplifyApiStatus.values.length - 1);
    });

    test("can be retried when the failure may be transient", () {
      final retriable = AmplifyApiStatus.values.where((status) => status.canBeRetried);

      expect(retriable, [
        AmplifyApiStatus.ok,
        AmplifyApiStatus.networkError,
        AmplifyApiStatus.genericError,
      ]);
    });
  });
}
