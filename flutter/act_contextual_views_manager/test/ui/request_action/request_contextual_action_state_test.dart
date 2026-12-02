// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_contextual_views_manager/act_contextual_views_manager.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group("RequestContextualActionState", () {
    test("starts loading, not ended, with the given answer", () {
      const state = RequestContextualActionState.init(isOk: true);

      expect(state.isOk, isTrue);
      expect(state.loading, isTrue);
      expect(state.isEnded, isFalse);
    });

    test("copies the loading value only", () {
      const state = RequestContextualActionState.init(isOk: false);

      final copy = state.copyWithLoadingState(loading: false);

      expect(copy.loading, isFalse);
      expect(copy.isOk, isFalse);
      expect(copy.isEnded, isFalse);
    });

    test("copies the result and keeps the loading value", () {
      const state = RequestContextualActionState.init(isOk: false);

      final copy = state.copyWithResultState(isOk: true);

      expect(copy.isOk, isTrue);
      expect(copy.loading, isTrue);
    });

    test("copies to the answered state, which isn't loading anymore", () {
      const state = RequestContextualActionState.init(isOk: false);

      final copy = state.copyToAnsweredState(isOk: true);

      expect(copy.isOk, isTrue);
      expect(copy.loading, isFalse);
      expect(copy.isEnded, isFalse);
    });

    test("copies to the ended state and keeps the other values", () {
      const state = RequestContextualActionState(isOk: true, loading: false, isEnded: false);

      final copy = state.copyToEndedState();

      expect(copy.isEnded, isTrue);
      expect(copy.isOk, isTrue);
      expect(copy.loading, isFalse);
    });

    test("is another state once it has ended", () {
      const state = RequestContextualActionState.init(isOk: true);

      expect(state.copyToEndedState(), isNot(state));
    });
  });
}
