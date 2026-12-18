// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';
import 'dart:math' as math;

import 'package:act_flutter_utility/src/types/single_child_scroll_view_type.dart';
import 'package:act_flutter_utility/src/widget/scroll_view/optional_single_child_scroll_view.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

/// A single child scroll view that keeps the currently focused descendant scrolled into view.
///
/// A descendant is revealed whatever way it gets the focus: keyboard or directional traversal,
/// `autofocus`, or [FocusNode.requestFocus]. When it is not already fully visible, it is revealed
/// with [ScrollPositionAlignmentPolicy.explicit] (which scrolls in both directions) using
/// [alignment]. Descendants that are already visible are left untouched, so stepping between
/// adjacent items stays smooth.
///
/// The first descendant focused after the scroll view is displayed is revealed at once, so that the
/// content shows it from its first frames. The next ones are revealed with a short scroll
/// animation.
///
/// Flutter's default focus traversal calls [Scrollable.ensureVisible] itself, but on a wrap-around
/// (moving from the last focusable back to the first, or the other way around) it uses the
/// [ScrollPositionAlignmentPolicy.keepVisibleAtStart] and
/// [ScrollPositionAlignmentPolicy.keepVisibleAtEnd] policies, which only scroll in a single
/// direction. The wrapped target then sits off-screen in the opposite direction and the viewport
/// does not move. This widget replaces that traversal reveal by its own.
class FocusFollowingScrollView extends StatefulWidget {
  /// Where a revealed descendant is aligned within the viewport, from 0.0 (leading edge) to 1.0
  /// (trailing edge). 0.5 centers it.
  final double alignment;

  /// Wanted scroll view type
  final SingleChildScrollViewType scrollViewType;

  /// The scroll controller of the underlying scroll view.
  final ScrollController? controller;

  /// The scroll physics of the underlying scroll view.
  final ScrollPhysics? physics;

  /// The scroll direction of the underlying scroll view.
  final Axis scrollDirection;

  /// The scrollable content. Its focusable descendants are the ones kept in view.
  final Widget child;

  /// Class constructor
  const FocusFollowingScrollView({
    super.key,
    required this.child,
    this.alignment = 0.5,
    this.scrollViewType = SingleChildScrollViewType.scroll,
    this.controller,
    this.physics,
    this.scrollDirection = Axis.vertical,
  });

  /// Create the state which follows the focus of the descendants.
  @override
  State<FocusFollowingScrollView> createState() => _FocusFollowingScrollViewState();
}

/// The state of [FocusFollowingScrollView]: it follows the focus changes and reveals the focused
/// descendant.
class _FocusFollowingScrollViewState extends State<FocusFollowingScrollView> {
  /// Duration of the scroll animation played when a focused descendant is revealed.
  static const Duration _scrollDuration = Duration(milliseconds: 150);

  /// Curve of the scroll animation played when a focused descendant is revealed.
  static const Curve _scrollCurve = Curves.easeInOut;

  /// Tolerance, in logical pixels, used when checking whether a descendant is already fully
  /// visible.
  ///
  /// It absorbs sub-pixel rounding so an item flush against a viewport edge is not needlessly
  /// scrolled.
  static const double _visibilityTolerance = 1;

  /// Debug label of the focus node of the content.
  static const String _contentNodeDebugLabel = "FocusFollowingScrollView content";

  /// The focus node of the content: it cannot be focused itself, and has the focus while one of the
  /// descendants has it.
  final FocusNode _contentNode;

  /// Whether a descendant has already had the focus since the scroll view is displayed.
  ///
  /// The first focused descendant is revealed without animation, the next ones with an animation.
  bool _descendantFocusedOnce;

  /// Class constructor
  _FocusFollowingScrollViewState()
    : _contentNode = FocusNode(
        debugLabel: _contentNodeDebugLabel,
        canRequestFocus: false,
        skipTraversal: true,
      ),
      _descendantFocusedOnce = false;

  /// Start following the focus changes.
  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onPrimaryFocusChanged);
  }

  /// Build the scroll view, with the content node around the content.
  @override
  Widget build(BuildContext context) => _TraversalGroupWhenScrolling(
    scrollViewType: widget.scrollViewType,
    requestFocusCallback: _requestFocus,
    child: Focus(
      focusNode: _contentNode,
      child: OptionalSingleChildScrollView(
        scrollViewType: widget.scrollViewType,
        scrollDirection: widget.scrollDirection,
        controller: widget.controller,
        physics: widget.physics,
        child: widget.child,
      ),
    ),
  );

  /// Reveal the newly focused node when it is one of the descendants.
  void _onPrimaryFocusChanged() {
    final focusedNode = FocusManager.instance.primaryFocus;
    if (focusedNode == null ||
        !_contentNode.hasFocus ||
        widget.scrollViewType == SingleChildScrollViewType.noScroll) {
      return;
    }

    final animate = _descendantFocusedOnce;
    _descendantFocusedOnce = true;

    if (_isLaidOut(focusedNode)) {
      _revealIfStillFocused(node: focusedNode, animate: animate);
      return;
    }

    // The descendant is focused before its first layout, as with an autofocus: wait for the layout
    // to know where it is.
    SchedulerBinding.instance.addPostFrameCallback(
      (_) => _revealIfStillFocused(node: focusedNode, animate: animate),
    );
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  /// Request the focus on [node], without scrolling: the focus listener reveals it.
  ///
  /// This replaces the framework default, which scrolls only in one direction on a traversal
  /// wrap-around. The incoming alignment hints are ignored on purpose so that both the normal and
  /// the wrap-around moves land the node at the same [FocusFollowingScrollView.alignment].
  void _requestFocus(
    FocusNode node, {
    ScrollPositionAlignmentPolicy? alignmentPolicy,
    double? alignment,
    Duration? duration,
    Curve? curve,
  }) => node.requestFocus();

  /// Scroll [node] into view when it still has the focus, is laid out and is not fully visible.
  ///
  /// The scroll is animated when [animate] is true, and immediate otherwise.
  void _revealIfStillFocused({required FocusNode node, required bool animate}) {
    if (!mounted || !node.hasPrimaryFocus || !_isLaidOut(node)) {
      return;
    }

    final nodeContext = node.context!;
    if (_isFullyVisible(nodeContext)) {
      // Already visible: leave the offset untouched so stepping between adjacent items stays
      // smooth.
      return;
    }

    // The default alignment policy is already [ScrollPositionAlignmentPolicy.explicit], which
    // scrolls in both directions and so reveals a wrapped-around target the framework default
    // would skip.
    unawaited(
      Scrollable.ensureVisible(
        nodeContext,
        alignment: widget.alignment,
        duration: animate ? _scrollDuration : Duration.zero,
        curve: _scrollCurve,
      ),
    );
  }

  /// Whether the render object of [node] is attached and has been laid out.
  static bool _isLaidOut(FocusNode node) {
    final renderObject = node.context?.findRenderObject();
    return renderObject is RenderBox && renderObject.attached && renderObject.hasSize;
  }

  /// Whether the render object behind [context] is currently fully visible inside its enclosing
  /// viewport.
  ///
  /// Returns true when there is no enclosing scrollable, since there is then nothing to scroll.
  static bool _isFullyVisible(BuildContext context) {
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.attached) {
      return false;
    }

    final viewport = RenderAbstractViewport.maybeOf(renderObject);
    final scrollable = Scrollable.maybeOf(context);
    if (viewport == null || scrollable == null) {
      return true;
    }

    // Offsets that would bring the object's leading and trailing edges onto the viewport edges. The
    // object is fully visible while the current offset sits between them.
    final leadingReveal = viewport.getOffsetToReveal(renderObject, 0).offset;
    final trailingReveal = viewport.getOffsetToReveal(renderObject, 1).offset;
    final minReveal = math.min(leadingReveal, trailingReveal);
    final maxReveal = math.max(leadingReveal, trailingReveal);

    final pixels = scrollable.position.pixels;
    return pixels >= minReveal - _visibilityTolerance && pixels <= maxReveal + _visibilityTolerance;
  }

  /// Stop following the focus changes and release the content node.
  @override
  void dispose() {
    FocusManager.instance.removeListener(_onPrimaryFocusChanged);
    _contentNode.dispose();
    super.dispose();
  }
}

/// A focus traversal group around [child] when the scroll view scrolls, whose policy requests the
/// focus through [requestFocusCallback].
///
/// When the scroll view does not scroll, [child] is used as is: there is nothing to reveal.
class _TraversalGroupWhenScrolling extends StatelessWidget {
  /// The type of the scroll view: the group is added only when it scrolls.
  final SingleChildScrollViewType scrollViewType;

  /// The callback the traversal policy calls to give the focus to a descendant.
  final TraversalRequestFocusCallback requestFocusCallback;

  /// The content of the group.
  final Widget child;

  /// Class constructor
  const _TraversalGroupWhenScrolling({
    required this.scrollViewType,
    required this.requestFocusCallback,
    required this.child,
  });

  /// Build the traversal group, or return [child] when the scroll view does not scroll.
  @override
  Widget build(BuildContext context) {
    if (scrollViewType == SingleChildScrollViewType.noScroll) {
      return child;
    }

    return FocusTraversalGroup(
      policy: ReadingOrderTraversalPolicy(requestFocusCallback: requestFocusCallback),
      child: child,
    );
  }
}
