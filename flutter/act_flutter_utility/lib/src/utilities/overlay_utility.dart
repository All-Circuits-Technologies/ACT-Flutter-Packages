// SPDX-FileCopyrightText: 2020 - 2023 Sami Kouatli <sami.kouatli@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_foundation/act_foundation.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:flutter/widgets.dart';

/// Defines a factory to build the widget which will overlay the current view
///
/// The [hide] callback is useful for the current overlay widget in order to
/// close the current opened overlay
typedef BuildWidgetToOverlay = Widget Function(BuildContext context, VoidCallback hide);

/// This class is helpful to display an overlay above the current page view
class OverlayUtility {
  /// This methods allows to display a widget above the current view
  ///
  /// [widgetFactory] allows to give a factory for creating an overlay widget
  ///
  /// The problems are logged with [logger], or with a logger of the utility when it's null.
  static void show(
    BuildContext context,
    BuildWidgetToOverlay widgetFactory, {
    MixinActLogger? logger,
  }) {
    final overlay = _OverlayController(widgetFactory, context, logger: logger);
    overlay.show(context);
  }
}

/// This class manages the creation, displaying and closing of the overlay
class _OverlayController {
  /// The logger category linked to the controller, used when the caller gives no logger
  static const _loggerCategory = "overlay";

  /// The entry which holds the overlay widget, inserted in the overlay of the view by [show].
  late final OverlayEntry entry;

  /// The logger of the controller
  final MixinActLogger _logger;

  /// Class constructor
  ///
  /// [widgetContext] is necessary to call function with context inside Overlay
  ///
  /// [logger] is the logger to log with, a logger of the controller is used when it's null.
  _OverlayController(
    BuildWidgetToOverlay widgetFactory,
    BuildContext widgetContext, {
    MixinActLogger? logger,
  }) : _logger = logger ?? LogsHelper(category: _loggerCategory) {
    entry = OverlayEntry(
      builder: (BuildContext context) => _OverlayContainer(
        hideCallback: _onHideAsked,
        toOverlay: widgetFactory,
        widgetContext: widgetContext,
      ),
    );
  }

  /// Call to show the overlay
  void show(BuildContext context) {
    final overlayState = Overlay.maybeOf(context);

    if (overlayState == null) {
      _logger.w(
        "Can't show overlay on the current build context owned "
        "by ${context.owner}",
      );
      return;
    }

    final notNullOverlayState = overlayState;
    notNullOverlayState.insert(entry);
  }

  /// Call when hide has been asked
  void _onHideAsked() {
    entry.remove();
  }
}

/// This class contains the widget to display in overlay
class _OverlayContainer extends StatefulWidget {
  /// The factory of the widget displayed in the overlay.
  final BuildWidgetToOverlay toOverlay;

  /// Called at the end of the fade-out animation, to remove the overlay from the view.
  final VoidCallback hideCallback;

  /// The context of the widget which asked for the overlay, given to [toOverlay].
  final BuildContext widgetContext;

  /// Class constructor
  ///
  /// [hideCallback] is called after animation when the widget has to be removed
  /// from overlay entries
  const _OverlayContainer({
    required this.toOverlay,
    required this.hideCallback,
    required this.widgetContext,
  });

  /// Create the state of the overlay container.
  @override
  State createState() => _OverlayContainerState();
}

/// State of the overlay container
class _OverlayContainerState extends State<_OverlayContainer> with TickerProviderStateMixin {
  /// The controller of the animation which fades the overlay in and out.
  late final AnimationController _controller;

  /// The opacity of the overlay, which goes from 0 to 1 while it fades in.
  late final Animation<double> _animation;

  /// Initialize the fading animation of the overlay and start fading the overlay in.
  @override
  void initState() {
    // Manage the fading
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 250));

    _animation = Tween<double>(begin: 0, end: 1).animate(_controller);

    unawaited(_controller.forward());

    super.initState();
  }

  /// Build the overlay, which fades out when it is hidden.
  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _animation,
    child: widget.toOverlay(widget.widgetContext, () {
      // Only call the hide callback at the end of animation
      _controller.reverse().whenCompleteOrCancel(widget.hideCallback);
    }),
  );

  /// Release the controller of the fading animation.
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
