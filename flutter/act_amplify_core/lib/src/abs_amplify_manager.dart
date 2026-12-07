// SPDX-FileCopyrightText: 2024 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:convert';

import 'package:act_amplify_core/src/abs_amplify_service.dart';
import 'package:act_amplify_core/src/errors/act_amplify_init_exception.dart';
import 'package:act_amplify_core/src/models/amplify_manager_config.dart';
import 'package:act_config_manager/act_config_manager.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:amplify_flutter/amplify_flutter.dart';
import 'package:flutter/widgets.dart';

/// This is the abstract builder for the AbsAmplifyManager manager
abstract class AbsAmplifyBuilder<T extends AbsAmplifyManager, C extends AbstractConfigManager>
    extends AbsLifeCycleFactory<T> {
  /// Class constructor
  AbsAmplifyBuilder(super.factory);

  /// {@macro act_life_cycle.AbsLifeCycleFactory.dependsOn}
  @override
  Iterable<Type> dependsOn() => [LoggerManager, C];
}

/// This is the abstract manager for Amplify features
abstract class AbsAmplifyManager extends AbsWithLifeCycle {
  /// This is the category for the amplify logs helper
  static const _loggerCategory = "amplify";

  /// The manager for logs helper
  late final LogsHelper _logsHelper;

  /// This contains the amplify services managed by the amplify manager
  late final List<AbsAmplifyService> _services;

  /// Init manager method
  ///
  /// Throws an [ActAmplifyInitException] if the Amplify configuration can't be decoded, updated by
  /// the services or applied: the services can't work without it.
  ///
  /// An Amplify which is already configured, as when Android restarts the application, keeps its
  /// configuration, and the services are initialized with it.
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    final config = await getAmplifyConfig();
    _logsHelper = LogsHelper(
      category: _loggerCategory,
      minLevel: config.loggerEnabled ? null : LogsLevel.off,
    );
    _services = config.amplifyServices;

    // Update the config by the services if needed
    final updatedAmplifyConfig = await _manageAmplifyConfigUpdate(config);

    if (updatedAmplifyConfig == null) {
      throw ActAmplifyInitException("The Amplify configuration can't be decoded or updated");
    }

    try {
      // Add plugins needed by the services.
      //
      // If two services need the same plugin that could create errors, but that what we want.
      // Because two plugins could be configured differently between the services, in that case we
      // want Amplify to fail to give us the information.
      for (final service in _services) {
        final pluginsList = await service.getLinkedPluginsList();
        await Amplify.addPlugins(pluginsList);
      }

      await Amplify.configure(updatedAmplifyConfig);
    } on AmplifyAlreadyConfiguredException catch (error) {
      // Amplify can't be configured twice; it happens when Android restarts the application
      _logsHelper.w("Amplify is already configured, it keeps its configuration: $error");
    } catch (error) {
      _logsHelper.e("An error occurred while configuring Amplify: $error");
      throw ActAmplifyInitException("Amplify can't be configured: $error");
    }

    for (final service in _services) {
      await service.initLifeCycle(parentLogsHelper: _logsHelper);
    }
  }

  /// {@template act_amplify_core.AbsAmplifyManager.getAmplifyConfig}
  /// Get the configuration linked to Amplify
  /// This has to be overridden by the derived class
  /// {@endtemplate}
  @protected
  Future<AmplifyManagerConfig> getAmplifyConfig();

  /// Iterate on the amplify services to update, if needed, the amplify configuration object
  Future<String?> _manageAmplifyConfigUpdate(AmplifyManagerConfig managerConfig) async {
    if (managerConfig.amplifyServices.isEmpty) {
      // If there are no services, we don't need to go further
      return managerConfig.amplifyConfig;
    }

    AmplifyConfig? decodedConfig;

    try {
      final jsonConfig = jsonDecode(managerConfig.amplifyConfig) as Map<String, dynamic>;
      decodedConfig = AmplifyConfig.fromJson(jsonConfig);
    } catch (error) {
      _logsHelper.e(
        "An error occurred when tried to decode the JSON amplify configuration: $error",
      );
      decodedConfig = null;
    }

    if (decodedConfig == null) {
      return null;
    }

    var config = decodedConfig;

    for (final service in managerConfig.amplifyServices) {
      final tmpConfig = await service.updateAmplifyConfig(config);
      if (tmpConfig == null) {
        _logsHelper.e("An error occurred when tried to update the amplify config in a service");
        return null;
      }

      config = tmpConfig;
    }

    return jsonEncode(config.toJson());
  }

  /// Default dispose for manager
  @override
  Future<void> disposeLifeCycle() async {
    for (final service in _services) {
      await service.disposeLifeCycle();
    }

    await super.disposeLifeCycle();
  }
}
