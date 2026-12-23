// SPDX-FileCopyrightText: 2025 - 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_local_storage_manager/src/mixins/mixin_storage_singleton.dart';
import 'package:act_local_storage_manager/src/mixins/mixin_string_storage_singleton.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// This is the singleton used to (only) access the secrets storage.
///
/// This singleton has to only be used for internal purpose of the library.
///
/// We use singleton instead of managers because the secrets manager is an abstract class and
/// it will be complicated for the secret item to access the manager with `getIt` not knowing the
/// final type.
///
/// {@template act_local_storage_manager.SecretsSingleton.exceptions}
/// iOS: Those secrets are not accessible after a restart of the device,
/// until device is unlocked once.
///
/// Linux: Those secrets are not accessible when no keyring (a Secret Service, such as
/// `gnome-keyring`) is running, or when it stays locked.
///
/// In those cases the failure is logged, a load returns an error, and a store or a delete returns
/// false.
/// {@endtemplate}
///
/// {@macro act_local_storage_manager.MixinStringStorageSingleton.supportedTypes}
class SecretsSingleton extends AbsWithLifeCycle
    with MixinStorageSingleton, MixinStringStorageSingleton {
  /// The iOS options a secret is deleted with
  ///
  /// The iOS keychain only deletes the items which match every attribute of the query, and the
  /// default options name the `unlocked` accessibility while the secrets are written with
  /// `first_unlock` or `first_unlock_this_device`: nothing matched, and nothing was deleted.
  /// Without an accessibility, the query matches the item whatever it was written with.
  @visibleForTesting
  static const deleteIOSOptions = IOSOptions(accessibility: null);

  /// The logger category linked to the singleton
  static const _loggerCategory = "secrets";

  /// This is the singleton instance
  static SecretsSingleton? _instance;

  /// This is the instance getter
  ///
  /// If the singleton doesn't exist, this throws an exception
  static SecretsSingleton get instance {
    if (_instance == null) {
      throw ActSingletonNotCreatedError<SecretsSingleton>();
    }

    return _instance!;
  }

  /// This is the secure storage instance to use for the items
  final FlutterSecureStorage _secureStorage;

  /// The [LogsHelper] linked to the singleton
  ///
  /// The singleton has no owner when it's created, it logs with a logger of its own.
  final LogsHelper _logsHelper;

  /// {@macro act_local_storage_manager.MixinStringStorageSingleton.logsHelper}
  @override
  LogsHelper get logsHelper => _logsHelper;

  /// Private constructor
  SecretsSingleton._({required this._secureStorage})
    : _logsHelper = LogsHelper(category: _loggerCategory);

  /// {@macro act_local_storage_manager.MixinStorageSingleton.deleteImpl}
  @override
  Future<bool> deleteImpl({required String key, Object? extra}) async {
    var deleted = false;
    try {
      await _secureStorage.delete(key: key, iOptions: deleteIOSOptions);
      deleted = true;
    } catch (error) {
      _logsHelper.e("An error occurred when tried to delete the secret: $key: $error");
    }

    return deleted;
  }

  /// {@macro act_local_storage_manager.MixinStorageSingleton.deleteAllImpl}
  @override
  Future<bool> deleteAllImpl({Object? extra}) async {
    var cleared = false;
    try {
      await _secureStorage.deleteAll(iOptions: deleteIOSOptions);
      cleared = true;
    } catch (error) {
      _logsHelper.e("An error occurred when tried to delete all the secrets: $error");
    }

    return cleared;
  }

  /// {@macro act_local_storage_manager.MixinStringStorageSingleton.readValueFromExternalService}
  @override
  Future<ResultWithBoolStatus<String>> readValueFromExternalService({
    required String key,
    Object? extra,
  }) async {
    ResultWithBoolStatus<String> result;
    try {
      final value = await _secureStorage.read(key: key);
      result = ResultWithBoolStatus(status: BoolResultStatus.success, value: value);
    } catch (error) {
      _logsHelper.e("An error occurred when tried to read the secret: $key: $error");
      result = const ResultWithBoolStatus(status: BoolResultStatus.error);
    }

    return result;
  }

  /// {@macro act_local_storage_manager.MixinStringStorageSingleton.writeValueToExternalService}
  ///
  /// [extra] tells whether the secret is kept on this device only, and not migrated to a new
  /// one: see `SecretItem.doNotMigrate`. It is false when [extra] is null.
  @override
  Future<bool> writeValueToExternalService({
    required String key,
    required String value,
    Object? extra,
  }) async {
    final doNotMigrate = (extra as bool?) ?? false;
    var written = false;
    try {
      await _secureStorage.write(
        key: key,
        value: value,
        iOptions: IOSOptions(
          accessibility: doNotMigrate
              ? KeychainAccessibility.first_unlock_this_device
              : KeychainAccessibility.first_unlock,
        ),
      );
      written = true;
    } catch (error) {
      _logsHelper.e("An error occurred when tried to write the secret: $key: $error");
    }

    return written;
  }

  /// Create the [SecretsSingleton] singleton.
  static SecretsSingleton createInstance() {
    _instance ??= SecretsSingleton._(
      secureStorage: const FlutterSecureStorage(
        aOptions: AndroidOptions(encryptedSharedPreferences: true),
      ),
    );
    return _instance!;
  }
}
