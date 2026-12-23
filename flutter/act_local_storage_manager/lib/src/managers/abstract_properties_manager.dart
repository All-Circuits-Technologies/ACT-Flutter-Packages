// SPDX-FileCopyrightText: 2020 - 2023 Sami Kouatli <sami.kouatli@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023, 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_local_storage_manager/src/models/shared_preferences_item.dart';
import 'package:act_local_storage_manager/src/services/properties_singleton.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:flutter/foundation.dart';

/// Builder for creating the PropertiesManager
abstract class AbstractPropertiesBuilder<T extends AbstractPropertiesManager>
    extends AbsLifeCycleFactory<T> {
  /// A factory to create a manager instance
  const AbstractPropertiesBuilder(super.factory);

  /// List of manager dependence
  @override
  Iterable<Type> dependsOn() => [LoggerManager];
}

/// [AbstractPropertiesManager] handles non-secret settings and preferences storage.
///
/// Each supported property is accessible through a public member,
/// which provides a getter and a setter to read from settings and
/// save to settings respectively.
///
/// {@macro act_local_storage_manager.PropertiesSingleton.details}
abstract class AbstractPropertiesManager extends AbsWithLifeCycle {
  /// The logger category linked to the manager
  static const _loggerCategory = "propertiesManager";

  /// True if it's the first start of the application
  ///
  /// It is false when the storage can't tell it: an application which has already run must not be
  /// taken for a new one, because the secrets are cleared on the first start.
  bool isFirstStart;

  /// Tell if it's the first start of the app after install
  final SharedPreferencesItem<bool> _isFirstStart;

  /// The [LogsHelper] linked to the manager
  ///
  /// It is created in [initLifeCycle].
  late final LogsHelper _logsHelper;

  /// Builds an instance of [AbstractPropertiesManager].
  ///
  /// You may want to use created instance as a singleton
  /// in order to save memory.
  AbstractPropertiesManager()
    : _isFirstStart = const SharedPreferencesItem<bool>("isFirstStart"),
      isFirstStart = true,
      super();

  /// {@macro act_life_cycle.MixinWithLifeCycle.initLifeCycle}
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    _logsHelper = LogsHelper(category: _loggerCategory);
    PropertiesSingleton.createInstance();

    // If the read failed, the singleton logged it. We store nothing, so if it really is the first
    // start, the next one will be considered as the first
    final isFirstStartResult = await _isFirstStart.load();
    isFirstStart = isFirstStartResult.isSuccess && (isFirstStartResult.value ?? isFirstStart);

    // Check if app has already been run
    if (isFirstStart) {
      // Next app start will no more be first one.
      // We keep isFirstStart true so app can say we are currently in the first start
      final isStored = await _isFirstStart.store(false);
      if (!isStored) {
        _logsHelper.w(
          "The first start couldn't be stored, the next start of the application will be "
          "considered as a first start too",
        );
      }
    }
  }

  /// {@template act_local_storage_manager.AbstractPropertiesManager.deleteAll}
  /// Delete all stored properties.
  ///
  /// Returns false if the properties have not been deleted.
  /// {@endtemplate}
  @mustCallSuper
  Future<bool> deleteAll() async => PropertiesSingleton.instance.deleteAll();
}
