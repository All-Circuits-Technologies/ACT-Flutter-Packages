// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_router_manager/act_router_manager.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tests of the types the barrel of act_router_manager exports
void main() {
  group('act_router_manager', () {
    test('exports the pop until predicate and its actions', () {
      PopUntilAction apply(PopUntilPredicate predicate) => predicate('/a');

      expect(apply((path) => PopUntilAction.nothingMoreToDo).isFinished, isTrue);
    });

    test('exports the push and remove until predicate and its actions', () {
      PushAndRemoveUntilAction apply(PushAndRemoveUntilPredicate predicate) => predicate('/a');

      expect(apply((path) => PushAndRemoveUntilAction.pushPage), PushAndRemoveUntilAction.pushPage);
    });
  });
}
