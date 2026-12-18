// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_flutter_utility/act_flutter_utility.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The height of the page the list of the tests is shown in.
const _viewHeight = 200.0;

/// The height of an item of the list.
const _itemHeight = 50.0;

/// The number of items of the list.
const _itemCount = 20;

void main() {
  /// Shows a page of [_viewHeight] logical pixels holding a list of [_itemCount] focusable items,
  /// the one at [autofocusIndex] getting the focus when the page is displayed.
  ///
  /// Returns the focus nodes of the items.
  Future<List<FocusNode>> aPage(WidgetTester tester, {int? autofocusIndex}) async {
    final nodes = List<FocusNode>.generate(
      _itemCount,
      (index) => FocusNode(debugLabel: "item $index"),
      growable: false,
    );
    addTearDown(() {
      for (final node in nodes) {
        node.dispose();
      }
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 100,
              height: _viewHeight,
              child: FocusScope(
                child: FocusFollowingScrollView(
                  child: Column(
                    children: List<Widget>.generate(
                      _itemCount,
                      (index) => Focus(
                        focusNode: nodes[index],
                        autofocus: index == autofocusIndex,
                        child: const SizedBox(height: _itemHeight),
                      ),
                      growable: false,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return nodes;
  }

  /// The current scroll offset of the list.
  double offsetOf(WidgetTester tester) =>
      tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels;

  /// The scroll offset which centers the item at [index] in the page.
  double centeringOffsetOf(int index) => index * _itemHeight + (_itemHeight - _viewHeight) / 2;

  /// Pumps the frame which applies a requested focus change, then the frame which starts the
  /// scroll animation it triggers.
  Future<void> applyFocusChangeAndStartAnimation(WidgetTester tester) async {
    await tester.pump();
    await tester.pump();
  }

  group("FocusFollowingScrollView", () {
    testWidgets("centers an autofocused item from its first display, without animation", (
      tester,
    ) async {
      final nodes = await aPage(tester, autofocusIndex: 10);
      await tester.pump();

      expect(nodes[10].hasPrimaryFocus, isTrue);
      expect(offsetOf(tester), centeringOffsetOf(10));
    });

    testWidgets("leaves the list at its start when the autofocused item is visible", (
      tester,
    ) async {
      await aPage(tester, autofocusIndex: 1);
      await tester.pumpAndSettle();

      expect(offsetOf(tester), 0);
    });

    testWidgets("reveals with an animation an item focused after the first display", (
      tester,
    ) async {
      final nodes = await aPage(tester, autofocusIndex: 0);
      await tester.pumpAndSettle();

      nodes[12].requestFocus();
      await applyFocusChangeAndStartAnimation(tester);
      await tester.pump(const Duration(milliseconds: 75));

      expect(offsetOf(tester), greaterThan(0));
      expect(offsetOf(tester), lessThan(centeringOffsetOf(12)));
    });

    testWidgets("centers an item focused after the first display", (tester) async {
      final nodes = await aPage(tester, autofocusIndex: 0);
      await tester.pumpAndSettle();

      nodes[12].requestFocus();
      await tester.pumpAndSettle();

      expect(offsetOf(tester), centeringOffsetOf(12));
    });

    testWidgets("does not scroll to an item which is already fully visible", (tester) async {
      final nodes = await aPage(tester, autofocusIndex: 10);
      await tester.pumpAndSettle();

      nodes[11].requestFocus();
      await tester.pumpAndSettle();

      expect(offsetOf(tester), centeringOffsetOf(10));
    });

    testWidgets("reveals the first item when the traversal wraps around from the last one", (
      tester,
    ) async {
      final nodes = await aPage(tester, autofocusIndex: _itemCount - 1);
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();

      expect(nodes.first.hasPrimaryFocus, isTrue);
      expect(offsetOf(tester), 0);
    });
  });
}
