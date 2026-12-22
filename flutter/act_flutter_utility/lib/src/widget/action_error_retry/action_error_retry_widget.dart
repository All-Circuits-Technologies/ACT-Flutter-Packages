// SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_utility/act_dart_utility.dart';
import 'package:act_flutter_utility/src/widget/action_error_retry/action_error_retry_theme.dart';
import 'package:material_ui/material_ui.dart';

/// This widget is used to display a message when an error occurred with a retry button.
class ActionErrorRetryWidget extends StatelessWidget {
  /// An icon to display before the content widget
  /// If null, nothing is displayed
  final IconData? headerIcon;

  /// This is a header title to display before the content widget
  /// If null, nothing is displayed
  final String? headerTitle;

  /// This is the theme of the [ActionErrorRetryWidget]
  final ActionErrorRetryTheme theme;

  /// This is the list of buttons to display in the end of the retry widget
  final List<Widget> buttons;

  /// This is the content widget to display in the view
  final Widget content;

  /// Class constructor
  const ActionErrorRetryWidget({
    super.key,
    required this.theme,
    required this.content,
    required this.buttons,
    this.headerIcon,
    this.headerTitle,
  });

  /// This is the factory to create a view with a text as [content]
  factory ActionErrorRetryWidget.textContent({
    Key? key,
    required ActionErrorRetryTheme theme,
    required String text,
    required List<Widget> buttons,
  }) => ActionErrorRetryWidget(
    key: key,
    theme: theme,
    content: Text(text, style: theme.contentTextStyle),
    buttons: buttons,
  );

  /// This is the factory to create a view with a text as [content] and a header text/icon
  factory ActionErrorRetryWidget.textContentWithHeader({
    Key? key,
    required ActionErrorRetryTheme theme,
    required String text,
    required List<Widget> buttons,
    IconData? headerIcon,
    String? headerTitle,
  }) => ActionErrorRetryWidget(
    key: key,
    headerIcon: headerIcon ?? Icons.error_outline,
    headerTitle: headerTitle,
    theme: theme,
    content: Text(text, style: theme.contentTextStyle),
    buttons: buttons,
  );

  /// Build the error message, with its optional header and its buttons.
  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);

    return Column(
      children: [
        _SizedBoxOrSpacer(
          expandInParent: theme.expandInParent,
          userHeight: theme.topPadding,
          defaultHeight: 90,
          defaultFlexSpacer: 6,
        ),
        if (headerIcon != null || headerTitle != null) ...[
          _OptionalPadding(
            padding: theme.headerPadding,
            child: Column(
              children: [
                if (headerIcon != null)
                  Icon(headerIcon, color: theme.headerContentColor, size: 100),
                if (headerTitle != null)
                  Text(
                    headerTitle!,
                    style:
                        theme.headerTitleStyle ??
                        themeData.textTheme.headlineMedium?.copyWith(
                          color: theme.headerContentColor,
                        ),
                  ),
              ],
            ),
          ),
          if (theme.headerPadding == null)
            _SizedBoxOrSpacer(
              expandInParent: theme.expandInParent,
              userHeight: null,
              defaultHeight: 130,
              defaultFlexSpacer: 6,
            ),
        ],
        _OptionalPadding(padding: theme.contentPadding, child: content),
        // We add a default spacer between the buttons and the content if [expandInParent] is equals
        // to true, because the user can't add himself a flex spacer.
        if (theme.expandInParent && theme.contentPadding == null) const Spacer(flex: 4),
        ...ListUtility.interleaveWithBuilder(
          buttons,
          () => SizedBox(height: theme.buttonsSeparator ?? 15),
        ),
        _SizedBoxOrSpacer(
          expandInParent: theme.expandInParent,
          userHeight: theme.bottomPadding,
          defaultHeight: 15,
          defaultFlexSpacer: 1,
        ),
      ],
    );
  }
}

/// Wrap the [child] with a [Padding] widget if the given [padding] is not null
class _OptionalPadding extends StatelessWidget {
  /// The padding to add around the [child], if null the [child] is displayed as it is
  final EdgeInsets? padding;

  /// The widget to wrap
  final Widget child;

  /// Class constructor
  const _OptionalPadding({required this.padding, required this.child});

  /// Build the [child], wrapped with the [padding] if there is one.
  @override
  Widget build(BuildContext context) {
    if (padding == null) {
      return child;
    }

    return Padding(padding: padding!, child: child);
  }
}

/// Add a space between elements.
///
/// If [expandInParent] is equals to true, this tries to add a Spacer, with the
/// [defaultFlexSpacer] as flex value.
/// If [expandInParent] is equals to false, this adds a SizedBox, with the [userHeight] or
/// the [defaultHeight] (if [userHeight] is null) as height value.
///
/// If [userHeight] is different than null, this adds a SizedBox (even if [expandInParent]
/// is equals to true).
class _SizedBoxOrSpacer extends StatelessWidget {
  /// True if the widget expands in its parent: a Spacer is then used, unless [userHeight] is given
  final bool expandInParent;

  /// The height wanted by the user, if null, the default values are used
  final double? userHeight;

  /// The height of the SizedBox when [userHeight] is null and [expandInParent] is false
  final double defaultHeight;

  /// The flex value of the Spacer
  final int defaultFlexSpacer;

  /// Class constructor
  const _SizedBoxOrSpacer({
    required this.expandInParent,
    required this.userHeight,
    required this.defaultHeight,
    required this.defaultFlexSpacer,
  });

  /// Build the SizedBox, or the Spacer, to add a space between elements.
  @override
  Widget build(BuildContext context) {
    if (userHeight != null || !expandInParent) {
      return SizedBox(height: userHeight ?? defaultHeight);
    }

    return Spacer(flex: defaultFlexSpacer);
  }
}
