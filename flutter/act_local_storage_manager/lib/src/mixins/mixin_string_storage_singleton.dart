// SPDX-FileCopyrightText: 2025 - 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_dart_utility/act_dart_utility.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_local_storage_manager/act_local_storage_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:flutter/foundation.dart';

/// This is a helpful mixin to define a storage singleton which only store string values
///
/// {@template act_local_storage_manager.MixinStringStorageSingleton.supportedTypes}
/// The cast and types supported by this singleton are:
///
/// - bool
/// - int
/// - double
/// - String
/// {@endtemplate}
mixin MixinStringStorageSingleton on MixinStorageSingleton {
  /// {@template act_local_storage_manager.MixinStringStorageSingleton.logsHelper}
  /// The logs helper the singleton logs with
  /// {@endtemplate}
  @protected
  LogsHelper get logsHelper;

  /// {@macro act_local_storage_manager.MixinStorageSingleton.load}
  @override
  Future<ResultWithBoolStatus<T>> load<T>({required String key, Object? extra}) async {
    final readResult = await readValueFromExternalService(key: key, extra: extra);
    if (readResult.isError) {
      return const ResultWithBoolStatus(status: BoolResultStatus.error);
    }

    final value = readResult.value;
    if (!isReadValueValid(value: value)) {
      return const ResultWithBoolStatus(status: BoolResultStatus.success);
    }

    final parsedValue = StringUtility.parseStrValue<T>(value);
    if (parsedValue == null) {
      // The value may be a secret: it is never logged
      logsHelper.e("The value of key $key cannot be parsed as type $T");
      return const ResultWithBoolStatus(status: BoolResultStatus.error);
    }

    return ResultWithBoolStatus(status: BoolResultStatus.success, value: parsedValue);
  }

  /// {@macro act_local_storage_manager.MixinStorageSingleton.storeImpl}
  @override
  Future<bool> storeImpl<T>({required String key, required T value, Object? extra}) async {
    String? toStoreResult;
    if (value is String) {
      toStoreResult = value;
    } else {
      toStoreResult = _castTo(key, value);
    }

    if (toStoreResult == null) {
      return false;
    }

    return writeValueToExternalService(key: key, value: toStoreResult, extra: extra);
  }

  /// {@template act_local_storage_manager.MixinStringStorageSingleton.readValueFromExternalService}
  /// Read value from external service.
  ///
  /// If the status is a success, the value is the one read, or null if there is none. The status is
  /// an error if the read failed.
  /// {@endtemplate}
  @protected
  Future<ResultWithBoolStatus<String>> readValueFromExternalService({
    required String key,
    Object? extra,
  });

  /// {@template act_local_storage_manager.MixinStringStorageSingleton.isReadValueValid}
  /// Check if the read value is valid.
  /// {@endtemplate}
  @protected
  bool isReadValueValid({required String? value}) => (value != null);

  /// {@template act_local_storage_manager.MixinStringStorageSingleton.writeValueToExternalService}
  /// Write value to external service.
  /// {@endtemplate}
  @protected
  Future<bool> writeValueToExternalService({
    required String key,
    required String value,
    Object? extra,
  });

  /// This is the method used to cast the value to be stored in storage
  String? _castTo<T>(String key, T value) {
    final valueStrResult = StringUtility.castToString<T>(value);
    if (valueStrResult.isError) {
      // A _SecretItem<unsupported T> member was added to SecretsManager.
      // Dear developer, please add the support for your specific T.
      logsHelper.e('Unsupported type $T');
      throw ActUnsupportedTypeError<T>(context: "key: $key");
    }

    return valueStrResult.value;
  }
}
