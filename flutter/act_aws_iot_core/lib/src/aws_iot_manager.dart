// SPDX-FileCopyrightText: 2024 Théo Magne <theo.magne@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_amplify_cognito/act_amplify_cognito.dart';
import 'package:act_amplify_core/act_amplify_core.dart';
import 'package:act_aws_iot_core/src/mixins/mixin_aws_iot_conf.dart';
import 'package:act_aws_iot_core/src/mixins/mixin_aws_iot_shadow_enum.dart';
import 'package:act_aws_iot_core/src/models/aws_iot_mqtt_config_model.dart';
import 'package:act_aws_iot_core/src/models/aws_iot_shadows_config_model.dart';
import 'package:act_aws_iot_core/src/services/aws_iot_mqtt_service.dart';
import 'package:act_aws_iot_core/src/services/aws_iot_shadows_service.dart';
import 'package:act_dart_utility/act_dart_utility.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_internet_connectivity_manager/act_internet_connectivity_manager.dart';
import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_shared_auth/act_shared_auth.dart';
import 'package:flutter/foundation.dart';

/// Builder class to create an [AwsIotManager] instance.
/// You must specify the [AuthManager] and [AmplifyManager] types to use in the
/// [AwsIotManager] instance.
class AwsIotBuilder<
  T extends AwsIotManager<AuthManager, AmplifyManager, ConfigManager>,
  AuthManager extends AbsAuthManager,
  AmplifyManager extends AbsAmplifyManager,
  ConfigManager extends MixinAwsIotConf
>
    extends AbsLifeCycleFactory<T> {
  /// Class constructor
  AwsIotBuilder(super.factory);

  /// {@macro act_life_cycle.AbsLifeCycleFactory.dependsOn}
  @override
  @mustCallSuper
  Iterable<Type> dependsOn() => [
    LoggerManager,
    ConfigManager,
    InternetConnectivityManager,
    AmplifyManager,
    AuthManager,
  ];
}

/// Abstract class to store aws iot services and manage them in an application.
abstract class AwsIotManager<
  AuthManager extends AbsAuthManager,
  AmplifyManager extends AbsAmplifyManager,
  ConfigManager extends MixinAwsIotConf
>
    extends AbsWithLifeCycle {
  /// Class logger category
  static const _loggerCategory = 'aws_iot';

  /// Mqtt client iot service.
  late final AwsIotMqttService mqttService;

  /// Shadows service
  late final AwsIotShadowsService shadowsService;

  /// Logs helper
  @protected
  late final LogsHelper logsHelper;

  /// Return the [AmplifyCognitoService] to use for the aws iot services.
  /// Must be impleted in the concrete class.
  @protected
  AmplifyCognitoService get cognitoService;

  /// Return the list of shadow types to use for the aws iot services.
  /// Must be impleted in the concrete class.
  @protected
  List<MixinAwsIotShadowEnum> get shadowTypesList;

  /// Class constructor
  AwsIotManager();

  /// Start the aws iot services.
  @override
  @mustCallSuper
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    logsHelper = LogsHelper(category: _loggerCategory);
    logsHelper.d('Starting aws iot services...');

    // Create the configuration for the services
    final mqttConfig = AwsIotMqttConfigModel.get<ConfigManager>(
      cognitoService: cognitoService,
      logger: logsHelper,
    );
    if (mqttConfig == null) {
      const configName = "AWS IoT MQTT";
      logsHelper.e("The configuration value: $configName, is missing or hasn't been given");
      throw ActMissingConfigException(configName);
    }

    final shadowConfig = AwsIotShadowsConfigModel(shadowsList: shadowTypesList);

    final observers = await getExtraMqttObserversForConnection();

    // Create the services
    mqttService = AwsIotMqttService<AuthManager, AmplifyManager>(
      iotManagerLogsHelper: logsHelper,
      config: mqttConfig,
      extraStreamObservers: observers,
    );
    shadowsService = AwsIotShadowsService(
      iotManagerLogsHelper: logsHelper,
      config: shadowConfig,
      mqttService: mqttService,
    );

    // Initialize the services
    await mqttService.initLifeCycle();
    await shadowsService.initLifeCycle();
  }

  /// This can be used by the derived class to add extra stream observers for managing the
  /// connection
  @protected
  Future<List<StreamObserver>> getExtraMqttObserversForConnection() async => const [];

  /// Dispose the aws iot services.
  @override
  Future<void> disposeLifeCycle() async {
    await shadowsService.disposeLifeCycle();
    await mqttService.disposeLifeCycle();

    return super.disposeLifeCycle();
  }
}
