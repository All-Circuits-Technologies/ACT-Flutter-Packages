// SPDX-FileCopyrightText: 2025 - 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_local_storage_manager/act_local_storage_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:web/web.dart';

/// Allows to store and load session cookies.
///
/// The only way to remove a cookie is to set its expiration date to a non valid date. And so the
/// cookie is removed when the browser when we reopen it. But this is what we already does because
/// we explicitly want session cookie.
///
/// Therefore, we consider that an empty value it's like we want the element to be removed.
///
/// Because, we aren't the only ones which manage the cookies list, we don't want to delete all.
/// Therefore, the method does nothing.
class CookieSessionSingleton extends AbsWithLifeCycle
    with MixinStorageSingleton, MixinStringStorageSingleton {
  /// The logger category linked to the singleton
  static const _loggerCategory = "cookieSession";

  /// This is the separator between cookie elements
  static const _cookieElementSeparator = ";";

  /// This is the separator between cookie key and value
  static const _cookieValueSeparator = "=";

  /// This is the singleton instance
  static CookieSessionSingleton? _instance;

  /// This is the instance getter
  ///
  /// If the singleton doesn't exist, this throws an exception
  static CookieSessionSingleton get instance {
    if (_instance == null) {
      throw ActSingletonNotCreatedError<CookieSessionSingleton>();
    }

    return _instance!;
  }

  /// The [LogsHelper] linked to the singleton
  ///
  /// The singleton has no owner when it's created, it logs with a logger of its own.
  final LogsHelper _logsHelper;

  /// {@macro act_local_storage_manager.MixinStringStorageSingleton.logsHelper}
  @override
  LogsHelper get logsHelper => _logsHelper;

  /// Class constructor
  CookieSessionSingleton._() : _logsHelper = LogsHelper(category: _loggerCategory);

  /// {@macro act_local_storage_manager.MixinStringStorageSingleton.isReadValueValid}
  @override
  bool isReadValueValid({required String? value}) =>
      // We know that the super isReadValue tests for nullity
      super.isReadValueValid(value: value) && value!.isNotEmpty;

  /// {@macro act_local_storage_manager.MixinStorageSingleton.deleteImpl}
  @override
  Future<bool> deleteImpl({required String key, Object? extra}) async =>
      // We set an empty value
      _setCookieValue(name: key, value: "");

  /// {@macro act_local_storage_manager.MixinStorageSingleton.deleteAllImpl}
  ///
  /// The cookies are not cleared: this returns false.
  @override
  Future<bool> deleteAllImpl({Object? extra}) async {
    // We don't know to update cookies we don't manage; therefore, we don't do anything in this
    // method
    _logsHelper.w("The delete all for cookie session doesn't work, don't use it");
    return false;
  }

  /// {@macro act_local_storage_manager.MixinStringStorageSingleton.readValueFromExternalService}
  @override
  Future<ResultWithBoolStatus<String>> readValueFromExternalService({
    required String key,
    Object? extra,
  }) async {
    ResultWithBoolStatus<String> result;
    try {
      final value = _getCookieValue(name: key);
      result = ResultWithBoolStatus(status: BoolResultStatus.success, value: value);
    } catch (error) {
      // The browser refuses the access to the cookies of a document in a sandbox
      _logsHelper.e("An error occurred when tried to read the cookie: $key: $error");
      result = const ResultWithBoolStatus(status: BoolResultStatus.error);
    }

    return result;
  }

  /// {@macro act_local_storage_manager.MixinStringStorageSingleton.writeValueToExternalService}
  @override
  Future<bool> writeValueToExternalService({
    required String key,
    required String value,
    Object? extra,
  }) async => _setCookieValue(name: key, value: value);

  /// Get the value of the cookie named: [name]
  String? _getCookieValue({required String name}) {
    final cookie = document.cookie;
    final cookiesElements = cookie.split(_cookieElementSeparator);

    String? cookieValue;
    for (final cookie in cookiesElements) {
      // The browser separates the cookies with a separator and a space, so every cookie but the
      // first one begins with a space
      final trimmedCookie = cookie.trim();
      final prefix = "$name$_cookieValueSeparator";

      if (!trimmedCookie.startsWith(prefix)) {
        // We haven't found it
        continue;
      }

      // The value is taken as a whole, because it may contain the separator itself
      cookieValue = trimmedCookie.substring(prefix.length);
      break;
    }

    return cookieValue;
  }

  /// Set the value of the cookie.
  ///
  /// If we set an empty value, it means that the cookie doesn't exist.
  ///
  /// Returns false if the browser refused to set the cookie.
  bool _setCookieValue({required String name, required String value}) {
    var isSet = false;
    try {
      document.cookie = "$name$_cookieValueSeparator$value";
      isSet = true;
    } catch (error) {
      // The browser refuses the access to the cookies of a document in a sandbox
      _logsHelper.e("An error occurred when tried to set the cookie: $name: $error");
    }

    return isSet;
  }

  /// Create the [CookieSessionSingleton] singleton.
  static CookieSessionSingleton createInstance() {
    _instance ??= CookieSessionSingleton._();
    return _instance!;
  }
}
