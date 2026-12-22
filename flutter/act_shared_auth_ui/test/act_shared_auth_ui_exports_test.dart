// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_shared_auth/act_shared_auth.dart';
import 'package:act_shared_auth_ui/act_shared_auth_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_auth_ui.dart';

/// Tests of the types the barrel of act_shared_auth_ui exports
void main() {
  group('act_shared_auth_ui', () {
    test('exports the base class of the auth page extras', () {
      const AbsAuthPageExtra<FakeAuthRoute, AuthSignInStatus> extra =
          SignInPageExtra<FakeAuthRoute>(nextRouteWhenSuccess: FakeAuthRoute.profile);

      expect(extra.nextRouteWhenSuccess, FakeAuthRoute.profile);
    });
  });
}
