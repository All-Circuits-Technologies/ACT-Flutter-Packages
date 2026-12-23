// SPDX-FileCopyrightText: 2020 - 2023 Sami Kouatli <sami.kouatli@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_intl/act_intl.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:material_ui/material_ui.dart';

/// The widget loads and display an asset file which contains translated text
///
/// The [textPath] given is the raw path without the language tag. Thanks to the
/// context, the method will get the current language and try to load the file
/// with the right translation.
class TranslatedHtmlText extends StatefulWidget {
  /// This is the path of the HTML text to translate
  final String textPath;

  /// This is the text displayed when the file has no translation in any locale of the
  /// application. It is given by the application, which knows the language of its users.
  final String fallbackText;

  /// This is the alignment of the translated HTML text
  final AlignmentGeometry alignment;

  /// Horizontal padding around the widget
  final double horizontalPadding;

  /// html body tag font size
  final FontSize? bodyFontSize;

  /// html p tag font size
  final FontSize? pFontSize;

  /// Default constructor
  ///
  /// [textPath] is an absolute path to the file. [fallbackText] is displayed when the file has no
  /// translation in any locale of the application.
  const TranslatedHtmlText({
    super.key,
    required this.textPath,
    required this.fallbackText,
    this.alignment = Alignment.center,
    this.horizontalPadding = 0,
    this.bodyFontSize,
    this.pFontSize,
  });

  /// Create the state of the widget.
  @override
  State createState() => _TranslatedHtmlTextState();
}

/// This is the state of [TranslatedHtmlText]
class _TranslatedHtmlTextState extends State<TranslatedHtmlText> {
  /// The text retrieved from file and already translated
  late final ScrollController _scrollController;

  /// This is used to load the text at the first build
  bool _first;

  /// This is the retrieved translated text
  String? _txtTranslated;

  /// Class constructor
  _TranslatedHtmlTextState() : _first = true;

  /// Initialize the scroll controller of the text.
  @override
  void initState() {
    _scrollController = ScrollController();

    super.initState();
  }

  /// Load the translated text file to display in the page
  Future<void> loadTxtFile(BuildContext context) async {
    final fileText = await IntlFileUtility.loadTransAssetFileText(context, widget.textPath);
    final translated = fileText ?? widget.fallbackText;

    if (mounted) {
      setState(() {
        _txtTranslated = translated;
      });
    } else {
      _txtTranslated = translated;
    }
  }

  /// Build the HTML text, and load its translated file the first time it is built.
  @override
  Widget build(BuildContext context) {
    if (_first) {
      _first = false;
      unawaited(loadTxtFile(context));
    }

    /* TODO(brolandeau): The text scaling problem and the right overflow is currently fixing
                         in the flutter_html package:
                         https://github.com/Sub6Resources/flutter_html/issues/308
     */

    return Container(
      padding: EdgeInsets.symmetric(horizontal: widget.horizontalPadding),
      alignment: widget.alignment,
      child: (_txtTranslated == null)
          ? const CircularProgressIndicator()
          : Scrollbar(
              controller: _scrollController,
              thumbVisibility: true,
              child: SingleChildScrollView(
                controller: _scrollController,
                child: Html(
                  data: _txtTranslated,
                  style: {
                    "body": Style(
                      fontSize: widget.bodyFontSize,
                      width: Width(
                        MediaQuery.of(context).size.width - (widget.horizontalPadding * 2),
                      ),
                      padding: HtmlPaddings.zero,
                      margin: Margins.zero,
                    ),
                    "p": Style(fontSize: widget.pFontSize),
                  },
                ),
              ),
            ),
    );
  }

  /// Release the scroll controller of the text.
  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }
}
