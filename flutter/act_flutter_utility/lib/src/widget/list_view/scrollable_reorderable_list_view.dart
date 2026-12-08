// SPDX-FileCopyrightText: 2024 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// This is a custom [ReorderableListView] to manage scroll when the listview is embedded in a
/// scrolling page.
///
/// If [scrollable] is equal to true, this is a classical [ReorderableListView].
/// If [scrollable] is equal to false, the [ReorderableListView] isn't scrollable by itself. But, by
/// default, when the users drags elements the all view doesn't scroll. To do that this widget
/// listen the drag position and force scrolling thanks to the given [parentScrollController].
/// Therefore, the given controller has to be the scroll controller of the page.
///
/// The scrolling code is copied from
/// https://geekyants.com/blog/creating-nested-reorderable-lists-with-custom-scrolling-in-flutter
class ScrollableReorderableListView extends StatelessWidget {
  /// This is the parent scroll controller
  ///
  /// If [scrollable] is equal to false and if you want to scroll the page when dragging elements,
  /// this has to be the page scroll controller.
  final ScrollController? parentScrollController;

  /// True if the [ReorderableListView] is scrollable by itself.
  /// False if we want to expand the list view items in a scrollable page.
  final bool scrollable;

  /// This is called when the user releases the dragging of an items. It contains the old and new
  /// index of the item in the children list
  ///
  /// This is an example of how to manage the reorder for the list:
  ///
  /// ```dart
  /// final child = children.removeAt(oldIndex);
  /// children.insert(newIndex, child);
  /// ```
  ///
  /// This method already managed the case when the new index is after the old index, so you don't
  /// have to manage it.
  final ReorderCallback onReorderItem;

  /// True to use the default drag handle (it's not the same behaviour on windows and phone).
  /// False to disable the dragging
  final bool buildDefaultDragHandles;

  /// The children to display
  ///
  /// Be sure that each child has an unique key: this is needed to allow dragging of elements.
  final List<Widget> children;

  /// Class constructor
  const ScrollableReorderableListView({
    super.key,
    required this.children,
    required this.onReorderItem,
    this.parentScrollController,
    this.scrollable = true,
    this.buildDefaultDragHandles = true,
  });

  /// Build the reorderable list view, which moves the scroll of the parent while an item is dragged
  /// when the list is not scrollable itself.
  @override
  Widget build(BuildContext context) {
    final listView = ReorderableListView(
      shrinkWrap: !scrollable,
      physics: scrollable ? null : const ClampingScrollPhysics(),
      onReorderItem: onReorderItem,
      buildDefaultDragHandles: buildDefaultDragHandles,
      children: children,
    );

    if (scrollable || parentScrollController == null) {
      return listView;
    }

    return _ParentAutoScrollListener(
      parentScrollController: parentScrollController!,
      child: listView,
    );
  }
}

/// Add a listener to the [child], in order to move the scroll of the parent with the user dragging.
class _ParentAutoScrollListener extends StatefulWidget {
  /// This is the scroll controller of the parent to scroll
  final ScrollController parentScrollController;

  /// The widget the user drags the elements in
  final Widget child;

  /// Class constructor
  const _ParentAutoScrollListener({required this.parentScrollController, required this.child});

  /// Create the state which holds the timer of the auto scroll
  @override
  State<_ParentAutoScrollListener> createState() => _ParentAutoScrollListenerState();
}

/// The state of [_ParentAutoScrollListener], it owns the timer which scrolls the parent
class _ParentAutoScrollListenerState extends State<_ParentAutoScrollListener> {
  /// This is the step to automatically scroll with
  static const _scrollStep = 10.0;

  /// This is the threshold to detect the need of scrolling
  static const _scrollThreshold = 100.0;

  /// This is the duration to wait between each automatic scroll
  static const _scrollDuration = Duration(milliseconds: 20);

  /// The timer which scrolls the parent periodically, null when there is no scroll running
  Timer? _timer;

  /// Build the listener of the user dragging, which scrolls the parent when the user drags near
  /// the edges of the screen.
  @override
  Widget build(BuildContext context) => Listener(
    onPointerMove: _onPointerMove,
    onPointerUp: _onPointerEnd,
    onPointerCancel: _onPointerEnd,
    child: widget.child,
  );

  /// Called when the pointer moves: start, keep or stop the auto scroll depending on its position
  void _onPointerMove(PointerMoveEvent event) => _startAutoScroll(event.position.dy);

  /// Called when the user stops dragging
  void _onPointerEnd(PointerEvent event) => _stopScrolling();

  /// Start the auto scroll process
  void _startAutoScroll(double dy) {
    final screenHeight = MediaQuery.maybeOf(context)?.size.height;
    if (screenHeight == null) {
      // We can't start auto scroll: we can't get the media query
      _stopScrolling();
      return;
    }

    if (dy < _scrollThreshold) {
      _startScrolling(-_scrollStep);
    } else if (dy > screenHeight - _scrollThreshold) {
      _startScrolling(_scrollStep);
    } else {
      _stopScrolling();
    }
  }

  /// Start scrolling and move the scroller periodically
  void _startScrolling(double step) {
    _stopScrolling();

    _timer = Timer.periodic(_scrollDuration, (timer) => _scrollParent(step));
  }

  /// Move the scroll of the parent by [step], without going out of its extent
  void _scrollParent(double step) {
    final scrollController = widget.parentScrollController;
    final newOffset = (scrollController.offset + step).clamp(
      0.0,
      scrollController.position.maxScrollExtent,
    );
    scrollController.jumpTo(newOffset);
  }

  /// Stop the timer which manage the auto scrolling
  void _stopScrolling() {
    _timer?.cancel();
    _timer = null;
  }

  /// Cancel the timer when the widget is removed from the tree
  @override
  void dispose() {
    _stopScrolling();

    super.dispose();
  }
}
