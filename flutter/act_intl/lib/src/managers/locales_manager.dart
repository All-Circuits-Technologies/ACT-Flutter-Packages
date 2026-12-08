// SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_config_manager/act_config_manager.dart';
import 'package:act_dart_value_keeper/act_dart_value_keeper.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_intl/src/mixins/mixin_locale_config.dart';
import 'package:act_intl/src/mixins/mixin_locale_properties.dart';
import 'package:act_intl/src/observers/locales_observer_widget.dart';
import 'package:act_intl/src/utilities/locale_utility.dart';
import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:flutter/foundation.dart' show internal;
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

/// This is the builder for the [LocalesManager].
class LocalesManagerBuilder<C extends MixinLocaleConfig, P extends MixinLocaleProperties>
    extends AbsLifeCycleFactory<LocalesManager> {
  /// Class constructor
  LocalesManagerBuilder({required List<Locale> Function() getSupportedLocales})
    : super(
        () => LocalesManager(
          getSupportedLocales: getSupportedLocales,
          propertiesGetter: globalGetIt().get<P>,
          configGetter: globalGetIt().get<C>,
        ),
      );

  /// {@macro act_life_cycle.AbsLifeCycleFactory.dependsOn}
  @override
  Iterable<Type> dependsOn() => [LoggerManager, P, C];
}

/// This is the manager that handles the current locale of the application.
/// It allows to subscribe to locale changes and provides the current locale.
///
/// To use this manager, you have to add the [LocalesObserverWidget] in the root
/// tree of your main widget. This widget will catch the locale modification and update
/// the [LocalesManager]. Therefore, if you don't add the widget, you won't be advised of locale
/// update.
///
/// If you want to use this manager to update the wanted locale, you have to use the [wantedLocale]
/// getter with the locale property of the MaterialApp widget.
class LocalesManager extends AbsWithLifeCycleAndUi {
  /// This is the category used for logging
  static const _loggerCategory = "locales";

  /// This is the locale used when Intl reports a locale which can't be parsed and the application
  /// supports no locale
  static const _defaultLocale = Locale("en", "US");

  /// This is the list of supported locales in the app.
  late final List<Locale> supportedLocales;

  /// This is the current locale of the application, or null until [initAfterView] has resolved it,
  /// and the stream which allows subscribing to its changes.
  final ValueKeeperWithStreamAndNullInit<Locale> _currentLocaleKeeper;

  /// This is the locale wanted by the user, and the stream which allows subscribing to its changes
  ///
  /// {@template act_intl.LocalesManager.wantedLocale.brief}
  /// This may not match the current locale value, in case where the wanted locale is not yet
  /// loaded of if it doesn't exist in the files.
  /// {@endtemplate}
  final ValueKeeperWithStream<Locale?> _wantedLocaleKeeper;

  /// This function is used to get the list of supported locales in the app
  final List<Locale> Function() _getSupportedLocales;

  /// This function is used to get the properties manager
  final MixinLocaleProperties Function() _propertiesGetter;

  /// This function is used to get the config manager
  final MixinLocaleConfig Function() _configGetter;

  /// This is the helper used to log messages
  late final LogsHelper _logsHelper;

  /// This is the stream of the current locale.
  Stream<Locale> get currentLocaleStream => _currentLocaleKeeper.valueStream;

  /// This is the current locale of the application.
  ///
  /// Before [initAfterView] has resolved it, this falls back to the wanted locale, or to the one
  /// Intl reports, so it never exposes an unresolved value. Listen to [currentLocaleStream] to
  /// follow changes, including the one emitted when [initAfterView] resolves the locale.
  Locale get currentLocale => _currentLocaleKeeper.value ?? _resolveCurrentLocale();

  /// This is the current locale of the application, formatted for date formatting.
  ///
  /// DateFormat in Intl package requires locale in the format "en_US" instead of "en-US". This
  /// method provides the current locale in the correct format for date formatting.
  String get currentLocaleStrForDateFormat => LocaleUtility.localeToString(
    locale: currentLocale,
    separator: LocaleUtility.underscoreSeparator,
  );

  /// This is the stream of the wanted locale.
  Stream<Locale?> get wantedLocaleStream => _wantedLocaleKeeper.valueStream;

  /// This is the wanted locale of the application.
  ///
  /// {@macro act_intl.LocalesManager.wantedLocale.brief}
  Locale? get wantedLocale => _wantedLocaleKeeper.value;

  /// This method is used to set the wanted locale of the application.
  set wantedLocale(Locale? newLocale) {
    final newLocaleLanguageTag = newLocale?.toLanguageTag();
    if (newLocaleLanguageTag == wantedLocale?.toLanguageTag()) {
      // Nothing to do
      return;
    }

    Locale? newLocaleInSupported;
    if (newLocaleLanguageTag != null) {
      newLocaleInSupported = _findLocaleFromSupportedLocales(newLocaleLanguageTag);
      if (newLocaleInSupported == null) {
        // This wanted locale isn't supported, we don't go further
        _logsHelper.w(
          "The user wants the locale: $newLocaleLanguageTag, but this language "
          "isn't in the supported list; therefore, we do nothing",
        );
        return;
      }
    }

    _wantedLocaleKeeper.value = newLocaleInSupported;
    // We save the wanted locale in property without waiting for an answer
    unawaited(_propertiesGetter().wantedLocale.store(newLocaleLanguageTag));

    if (newLocaleInSupported == null) {
      // Nothing more to do
      return;
    }

    // The wanted locale is in the supported locale, so we know that it will become current
    // locale and so we set the current locale.
    setCurrentLocale(newLocaleInSupported);
  }

  /// Class constructor
  LocalesManager({
    required this._getSupportedLocales,
    required this._propertiesGetter,
    required this._configGetter,
  }) : _currentLocaleKeeper = ValueKeeperWithStreamAndNullInit<Locale>(value: null),
       _wantedLocaleKeeper = ValueKeeperWithStream<Locale?>(value: null);

  /// {@macro act_life_cycle.MixinWithLifeCycle.initLifeCycle}
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();

    _logsHelper = LogsHelper(category: _loggerCategory);
    supportedLocales = _getSupportedLocales();
    await _initWantedLocale();
  }

  /// {@macro act_life_cycle.MixinUiLifeCycle.initAfterView}
  @override
  Future<void> initAfterView(BuildContext context) async {
    await super.initAfterView(context);

    // We only search for ancestor and we know that context is still relevant for what we do
    // ignore: use_build_context_synchronously
    final observer = context.findAncestorWidgetOfExactType<LocalesObserverWidget>();
    if (observer == null) {
      _logsHelper.w(
        "To be fully functional you have to add the LocalesObserverWidget in the root "
        "tree of your main widget. The widget catches the locale modification and update the "
        "LocalesManager. Therefore, if you don't add the widget, you won't be advised of local "
        "update",
      );
    }

    // Resolve the authoritative value. Readers that used the currentLocale fallback before this
    // point are notified through the stream, so they can pick up the resolved value.
    setCurrentLocale(_resolveCurrentLocale());
  }

  /// This method is used to set the current locale of the application.
  /// It will emit an event on the [currentLocaleStream] stream if the locale is different.
  ///
  /// It is used internally by the [LocalesObserverWidget] to set the current locale.
  @internal
  // Public method of the manager, kept as a method
  // ignore: use_setters_to_change_properties
  void setCurrentLocale(Locale locale) => _currentLocaleKeeper.value = locale;

  /// Resolves the locale to expose before [initAfterView] has resolved the current locale: the
  /// locale the user asked for when there is one, otherwise the one Intl reports.
  ///
  /// If the locale Intl reports can't be parsed (it has three sub tags or more), a warning is
  /// logged and the method falls back on the first supported locale, or on `en_US` if the
  /// application supports none.
  Locale _resolveCurrentLocale() {
    final currentWantedLocale = wantedLocale;
    if (currentWantedLocale != null) {
      return currentWantedLocale;
    }

    final intlLocaleStr = Intl.getCurrentLocale();
    final intlLocale = LocaleUtility.localeFromString(string: intlLocaleStr);
    if (intlLocale != null) {
      return intlLocale;
    }

    final fallbackLocale = supportedLocales.firstOrNull ?? _defaultLocale;
    _logsHelper.w(
      "The locale reported by Intl: '$intlLocaleStr' can't be parsed, we fall back on the "
      "locale: ${fallbackLocale.toLanguageTag()}",
    );

    return fallbackLocale;
  }

  /// This method tries to find the given locale in the supported locales.
  ///
  /// This is useful to know if the wantedLocale is supported
  Locale? _findLocaleFromSupportedLocales(String wantedLocaleLanguageTag) {
    for (final locale in supportedLocales) {
      if (locale.toLanguageTag() == wantedLocaleLanguageTag) {
        return locale;
      }
    }

    return null;
  }

  /// This method is used to initialize the wanted locale from the saved properties.
  ///
  /// The supported locales have to be set before calling this method.
  Future<void> _initWantedLocale() async {
    final config = _configGetter();

    var initWantedLocale = config.defaultWantedLocale.load();
    final forceWantedLocaleInDev =
        config.env == Environment.development && config.forceWantedLocaleInDev.load();

    if (initWantedLocale == null || !forceWantedLocaleInDev) {
      // If the read failed, the storage logged it and we use the default wanted locale
      final tmpStoredLocaleResult = await _propertiesGetter().wantedLocale.load();
      final tmpStoredLocale = tmpStoredLocaleResult.value;
      if (tmpStoredLocale != null) {
        // If there is no stored locale, we want to use the default wanted locale if it exists
        initWantedLocale = tmpStoredLocale;
      }
    }

    if (initWantedLocale == null) {
      // Nothing to do
      return;
    }

    final localeFound = _findLocaleFromSupportedLocales(initWantedLocale);
    if (localeFound == null) {
      _logsHelper.w(
        "The saved wanted locale: $initWantedLocale, isn't supported by the app; "
        "therefore we don't use it",
      );
      return;
    }

    _wantedLocaleKeeper.value = localeFound;
  }

  /// {@macro act_foundation.MixinWithLifeCycleDispose.disposeLifeCycle}
  @override
  Future<void> disposeLifeCycle() async {
    await Future.wait([
      _currentLocaleKeeper.disposeLifeCycle(),
      _wantedLocaleKeeper.disposeLifeCycle(),
    ]);
    return super.disposeLifeCycle();
  }
}
