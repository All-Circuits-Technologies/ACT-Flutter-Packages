// SPDX-FileCopyrightText: 2025 - 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_local_storage_manager/src/models/abs_storage_item.dart';
import 'package:act_logger_manager/act_logger_manager.dart';

/// This class allows to access an item value from storage which needs to be parsed before being
/// retrieved.
/// This class has to be used, when you want to get enum, class or other complex objects from the
/// storage.
mixin MixinParserStorageItem<ParsedType, StoredType> on AbsStorageItem<ParsedType> {
  /// The logger category linked to the items which parse the stored value
  static const _loggerCategory = "storageItem";

  /// The logger of the items which parse the stored value
  ///
  /// The items are constants: they can't own a logger, they share this one.
  static final LogsHelper _logsHelper = LogsHelper(category: _loggerCategory);

  /// {@template act_local_storage_manager.AbsParserStorageItem.parser}
  /// This is used to parse the value stored to the wanted type
  ///
  /// Returns null if the `value` given is null or if the parsing has failed
  /// {@endtemplate}
  ParsedType? Function(StoredType value) get parser;

  /// {@template act_local_storage_manager.AbsParserStorageItem.castTo}
  /// Cast the `value` given to the right type
  ///
  /// A null value can be stored as null, as a class instance or not authorized to be stored;
  /// that's why we return return a tuple here.
  /// {@endtemplate}
  StoredType? Function(ParsedType value) get castTo;

  /// {@macro act_local_storage_manager.AbsStorageItem.load}
  @override
  Future<ResultWithBoolStatus<ParsedType>> load() async {
    final storedResult = await storage.load<StoredType>(key: key, extra: storageExtra);
    if (storedResult.isError) {
      return const ResultWithBoolStatus(status: BoolResultStatus.error);
    }

    final storedValue = storedResult.value;
    if (storedValue == null) {
      return const ResultWithBoolStatus(status: BoolResultStatus.success);
    }

    final parsedValue = parser(storedValue);
    if (parsedValue == null) {
      // The value may be a secret: it is never logged
      _logsHelper.e("The value of key $key cannot be parsed as type $ParsedType");
      return const ResultWithBoolStatus(status: BoolResultStatus.error);
    }

    return ResultWithBoolStatus(status: BoolResultStatus.success, value: parsedValue);
  }

  /// {@macro act_local_storage_manager.AbsStorageItem.store}
  ///
  /// Returns false, and stores nothing, when [castTo] cannot cast the [value].
  @override
  Future<bool> store(ParsedType? value) async {
    if (value == null) {
      return delete();
    }

    final toStoreResult = castTo(value);
    if (toStoreResult == null) {
      return false;
    }

    return storage.store<StoredType>(key: key, value: toStoreResult, extra: storageExtra);
  }

  /// {@macro act_local_storage_manager.AbsStorageItem.convertStoredValue}
  ///
  /// The [value] is parsed with [parser] when it is a StoredType.
  @override
  ParsedType? convertStoredValue(Object? value) {
    if (value is! StoredType) {
      return null;
    }

    return parser(value);
  }

  /// {@macro act_local_storage_manager.AbsStorageItem.props}
  @override
  List<Object?> get props => [...super.props, parser, castTo];
}
