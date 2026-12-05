// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_http_client_manager/act_http_client_manager.dart';
import 'package:test/test.dart';

void main() {
  group("RequestStatus.isSuccess", () {
    test("says that a request which is ok is the only success", () {
      expect(RequestStatus.values.where((status) => status.isSuccess), [RequestStatus.ok]);
    });

    test("is the opposite of isError", () {
      for (final status in RequestStatus.values) {
        expect(status.isError, !status.isSuccess);
      }
    });
  });

  group("RequestStatus.canBeRetried", () {
    test("says which statuses can be retried", () {
      expect(RequestStatus.values.where((status) => status.canBeRetried), [
        RequestStatus.ok,
        RequestStatus.timeoutError,
        RequestStatus.failedToFetchError,
      ]);
    });
  });
}
