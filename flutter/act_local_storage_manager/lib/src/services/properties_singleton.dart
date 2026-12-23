// SPDX-FileCopyrightText: 2025 - 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_local_storage_manager/src/mixins/mixin_storage_singleton.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// This is the singleton used to (only) access the local storage.
///
/// This singleton has to only be used for internal purpose of the library.
///
/// We use singleton instead of managers because the properties manager is an abstract class and
/// it will be complicated for the property item to access the manager with `getIt` not knowing the
/// final type.
///
/// {@template act_local_storage_manager.PropertiesSingleton.details}
/// Not suitable for secrets
/// ------------------------
///
/// This class uses SharedPreferences storage backend, which uses a clear-text
/// XML file within application private storage. This storage is normally  not
/// accessible to other apps, but can be read back by advanced users or by any
/// app on a rooted device.
///
/// For secret data, please see `SecretsManager`.
///
/// Can be removed by user
/// ----------------------
///
/// Backend storage is removed when user uninstalls the application.
/// It is also removed when user clears application data.
///
/// In those two case, all defined properties are lost.
/// {@endtemplate}
///
/// {@template act_local_storage_manager.PropertiesSingleton.supportedTypes}
/// The cast and types supported by this singleton are:
///
/// - bool
/// - int
/// - double
/// - String
/// - List\<String\>
/// {@endtemplate}
class PropertiesSingleton extends AbsWithLifeCycle with MixinStorageSingleton {
  /// The logger category linked to the singleton
  static const _loggerCategory = "properties";

  /// This is the singleton instance
  static PropertiesSingleton? _instance;

  /// This is the instance getter
  ///
  /// If the singleton doesn't exist, this throws an exception
  static PropertiesSingleton get instance {
    if (_instance == null) {
      throw ActSingletonNotCreatedError<PropertiesSingleton>();
    }

    return _instance!;
  }

  /// This is the properties storage instance to use for the items
  final SharedPreferencesAsync _prefs;

  /// The [LogsHelper] linked to the singleton
  ///
  /// The singleton has no owner when it's created, it logs with a logger of its own.
  final LogsHelper _logsHelper;

  /// Private constructor
  PropertiesSingleton._({required this._prefs})
    : _logsHelper = LogsHelper(category: _loggerCategory);

  /// {@macro act_local_storage_manager.MixinStorageSingleton.load}
  @override
  Future<ResultWithBoolStatus<T>> load<T>({required String key, Object? extra}) async {
    switch (T) {
      case const (bool):
        final boolResult = await _getElement<bool, bool>(key: key, prefsGetter: _prefs.getBool);
        return boolResult as ResultWithBoolStatus<T>;
      case const (int):
        final intResult = await _getElement<int, int>(key: key, prefsGetter: _prefs.getInt);
        return intResult as ResultWithBoolStatus<T>;
      case const (double):
        final doubleResult = await _getElement<double, double>(
          key: key,
          prefsGetter: _prefs.getDouble,
        );
        return doubleResult as ResultWithBoolStatus<T>;
      case const (String):
        final stringResult = await _getElement<String, String>(
          key: key,
          prefsGetter: _prefs.getString,
        );
        return stringResult as ResultWithBoolStatus<T>;
      case const (List<String>):
        final stringListResult = await _getElement<List<String>, List<String>>(
          key: key,
          prefsGetter: _prefs.getStringList,
        );
        return stringListResult as ResultWithBoolStatus<T>;

      default:
        // An unsupported T item was added to PropertiesManager.
        // Dear developer, please add the support for your specific T.
        _logsHelper.e("Unsupported type $T for key $key");
        throw ActUnsupportedTypeError<T>(context: "key: $key");
    }
  }

  /// {@macro act_local_storage_manager.MixinStorageSingleton.storeImpl}
  @override
  Future<bool> storeImpl<T>({required String key, required T value, Object? extra}) async {
    var success = false;

    switch (T) {
      case const (bool):
        success = await _setElement(key: key, prefsSetter: _prefs.setBool, value: value as bool);
        break;
      case const (int):
        success = await _setElement(key: key, prefsSetter: _prefs.setInt, value: value as int);
        break;
      case const (double):
        success = await _setElement(
          key: key,
          prefsSetter: _prefs.setDouble,
          value: value as double,
        );
        break;
      case const (String):
        success = await _setElement(
          key: key,
          prefsSetter: _prefs.setString,
          value: value as String,
        );
        break;
      case const (List<String>):
        success = await _setElement(
          key: key,
          prefsSetter: _prefs.setStringList,
          value: value as List<String>,
        );
        break;
      default:
        // An unsupported T item was added to PropertiesManager.
        // Dear developer, please add the support for your specific T.
        _logsHelper.e("Unsupported type $T");
        throw ActUnsupportedTypeError<T>(context: "key: $key");
    }

    return success;
  }

  /// {@macro act_local_storage_manager.MixinStorageSingleton.deleteImpl}
  @override
  Future<bool> deleteImpl({required String key, Object? extra}) async {
    var deleted = false;
    try {
      await _prefs.remove(key);
      deleted = true;
    } catch (error) {
      _logsHelper.e(
        "An error occurred when tried to delete the key: $key, from the properties: $error",
      );
    }

    return deleted;
  }

  /// {@macro act_local_storage_manager.MixinStorageSingleton.deleteAllImpl}
  @override
  Future<bool> deleteAllImpl({Object? extra}) async {
    var cleared = false;
    try {
      await _prefs.clear();
      cleared = true;
    } catch (error) {
      _logsHelper.e("An error occurred when tried to clear the properties: $error");
    }

    return cleared;
  }

  /// Useful method to get an element from memory
  ///
  /// If the [castMethod] param is set, this allows to cast a value from the one retrieved from
  /// memory to the expected type
  ///
  /// The status is a success, with a null value if there is no element for [key]. It is an error
  /// if the read failed or if the element has not the expected type.
  Future<ResultWithBoolStatus<ResultType>> _getElement<ResultType, RetrievedFromPrefsType>({
    required String key,
    required Future<RetrievedFromPrefsType?> Function(String key) prefsGetter,
    ResultType Function(RetrievedFromPrefsType)? castMethod,
  }) async {
    RetrievedFromPrefsType? result;
    var hasFailed = false;
    try {
      result = await prefsGetter(key);
    } catch (error) {
      _logsHelper.e(
        "An error occurred when tried to get the shared preferences from key: $key, "
        "the error: $error",
      );
      hasFailed = true;
    }

    if (hasFailed) {
      return const ResultWithBoolStatus(status: BoolResultStatus.error);
    }

    // We need to test if value is equals to null, because the test:
    // value is T, isn't right when the value is equal to null
    if (result == null) {
      return const ResultWithBoolStatus(status: BoolResultStatus.success);
    }

    if (castMethod == null) {
      if (result is! ResultType) {
        // An application may keep tokens in the properties: the value is never logged
        _logsHelper.e("The value of key $key is not of type $ResultType");
        return const ResultWithBoolStatus(status: BoolResultStatus.error);
      }

      return ResultWithBoolStatus(status: BoolResultStatus.success, value: result as ResultType);
    }

    return ResultWithBoolStatus(status: BoolResultStatus.success, value: castMethod(result));
  }

  /// Useful method to set an element to memory
  Future<bool> _setElement<StoredType>({
    required String key,
    required Future<void> Function(String key, StoredType value) prefsSetter,
    required StoredType value,
  }) async {
    var result = false;
    try {
      await prefsSetter(key, value);
      result = true;
    } catch (error) {
      // An application may keep tokens in the properties: the value is never logged, and only the
      // type of the error is, because the error may quote the value
      _logsHelper.e(
        "An error occurred when tried to store the key: $key, into the properties: "
        "${error.runtimeType}",
      );
    }
    return result;
  }

  /// Create the [PropertiesSingleton] singleton.
  static PropertiesSingleton createInstance() {
    _instance ??= PropertiesSingleton._(prefs: SharedPreferencesAsync());
    return _instance!;
  }
}
