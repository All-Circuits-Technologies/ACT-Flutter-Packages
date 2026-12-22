// SPDX-FileCopyrightText: 2024 Théo Magne <theo.magne@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_amplify_cognito/act_amplify_cognito.dart';
import 'package:act_aws_iot_core/src/mixins/mixin_aws_iot_conf.dart';
import 'package:act_aws_iot_core/src/services/aws_iot_mqtt_service.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:equatable/equatable.dart';

/// The configuration used by the [AwsIotMqttService]
class AwsIotMqttConfigModel extends Equatable {
  /// The logger category linked to the class, used when the caller gives no logger
  static const _loggerCategory = "awsIotMqttConfigModel";

  /// The default port number used for MQTT connections.
  static const _defaultMqttPort = 443;

  /// The default duration for which the signer validity is maintained.
  static const _defaultSignerValidityDuration = Duration(minutes: 15);

  /// The default time between two keep alive messages sent to the broker.
  static const _defaultKeepAlivePeriod = Duration(seconds: 30);

  /// The default time after which the client is disconnected when the broker does not answer.
  static const _defaultNoResponseDisconnectionPeriod = Duration(seconds: 45);

  /// The region to use to connect to the mqtt server
  final String region;

  /// The endpoint to use to connect to the mqtt server
  final String endpoint;

  /// This is the cognito service to use
  final AmplifyCognitoService cognitoService;

  /// The duration for which the signer validity is maintained.
  final Duration signerValidityDuration;

  /// The port number used for MQTT connections.
  final int mqttPort;

  /// The time between two keep alive messages sent to the broker.
  final Duration keepAlivePeriod;

  /// The time after which the client is disconnected when the broker does not answer.
  final Duration noResponseDisconnectionPeriod;

  /// Class constructor
  const AwsIotMqttConfigModel._({
    required this.region,
    required this.endpoint,
    required this.cognitoService,
    required this.signerValidityDuration,
    required this.mqttPort,
    required this.keepAlivePeriod,
    required this.noResponseDisconnectionPeriod,
  });

  /// This method tries to get the configuration from the
  ///
  /// The missing values are logged with [logger], or with a logger of the class when it's null.
  static AwsIotMqttConfigModel? get<ConfigManager extends MixinAwsIotConf>({
    required AmplifyCognitoService cognitoService,
    Duration? signerValidityDuration,
    int? mqttPort,
    Duration? keepAlivePeriod,
    Duration? noResponseDisconnectionPeriod,
    MixinActLogger? logger,
  }) {
    final configManager = globalGetIt().get<ConfigManager>();

    final region = configManager.awsIotRegion.load();
    if (region == null) {
      _resolveLogger(logger).e('AwsIotMqttConfigModel: The region is not set in the configuration');
      return null;
    }

    final endpoint = configManager.awsIotEndpoint.load();
    if (endpoint == null) {
      _resolveLogger(logger)
          .e('AwsIotMqttConfigModel: The endpoint is not set in the configuration');
      return null;
    }

    return AwsIotMqttConfigModel._(
      region: region,
      endpoint: endpoint,
      cognitoService: cognitoService,
      signerValidityDuration: signerValidityDuration ?? _defaultSignerValidityDuration,
      mqttPort: mqttPort ?? _defaultMqttPort,
      keepAlivePeriod: keepAlivePeriod ?? _defaultKeepAlivePeriod,
      noResponseDisconnectionPeriod:
          noResponseDisconnectionPeriod ?? _defaultNoResponseDisconnectionPeriod,
    );
  }

  /// Get the logger to log with: the one given by the caller, or a logger of the class
  static MixinActLogger _resolveLogger(MixinActLogger? logger) =>
      logger ?? LogsHelper(category: _loggerCategory);

  /// Properties of the model
  @override
  List<Object?> get props => [
    region,
    endpoint,
    cognitoService,
    signerValidityDuration,
    mqttPort,
    keepAlivePeriod,
    noResponseDisconnectionPeriod,
  ];
}
