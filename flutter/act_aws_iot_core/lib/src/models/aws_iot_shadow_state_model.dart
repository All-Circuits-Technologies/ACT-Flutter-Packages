// SPDX-FileCopyrightText: 2024 Théo Magne <theo.magne@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_aws_iot_core/src/mixins/mixin_aws_iot_shadow_doc.dart';
import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:equatable/equatable.dart';

/// This models is based on the AWS IoT Device Shadow service and represents the data that is stored
/// in the shadow. It is used by the AwsIotNamedShadow class to store the state of the shadow.
/// Some fields are ignored (like the delta field) since we have no use of them.
class AwsIotShadowStateModel extends Equatable with MixinAwsIotShadowDoc {
  /// The logger category linked to the class, used when the caller gives no logger
  static const _loggerCategory = "awsIotShadowStateModel";

  /// This is the latest known version of the shadow
  final int version;

  /// This is the desired state of the shadow
  final Map<String, dynamic> desiredState;

  /// This is the reported state of the shadow
  final Map<String, dynamic> reportedState;

  /// Class constructor
  const AwsIotShadowStateModel({
    required this.version,
    required this.desiredState,
    required this.reportedState,
  });

  /// Class contructor with empty values
  AwsIotShadowStateModel.empty() : version = 0, desiredState = {}, reportedState = {};

  /// Copy with method
  AwsIotShadowStateModel copyWith({
    int? version,
    Map<String, dynamic>? desiredState,
    Map<String, dynamic>? reportedState,
  }) => AwsIotShadowStateModel(
    version: version ?? this.version,
    desiredState: desiredState ?? this.desiredState,
    reportedState: reportedState ?? this.reportedState,
  );

  /// This method is used to update the state of the shadow after an accepted get request or an
  /// accepted update request
  ///
  /// [jsonStr] is the json string received from the AWS IoT Device Shadow service
  /// Null will be returned if the json string is invalid
  /// The current state is returned if the version is not above the current one.
  ///
  /// The problems are logged with [logger], or with a logger of the class when it's null.
  AwsIotShadowStateModel? copyAfterAcceptedGetUpdate(String jsonStr, {MixinActLogger? logger}) {
    final resolvedLogger = _resolveLogger(logger);
    final json = MixinAwsIotShadowDoc.getJsonFromString(jsonStr, logger: resolvedLogger);

    if (json == null) {
      return null;
    }

    // Get the state and the version which are mandatory for an accepted response
    final state = MixinAwsIotShadowDoc.getState(json, logger: resolvedLogger);
    if (state == null) {
      resolvedLogger.w('The state or the version is missing in the accepted response');
      return null;
    }
    final version = MixinAwsIotShadowDoc.getVersion(json, logger: resolvedLogger);
    if (version == null) {
      resolvedLogger.w('The version is missing in the accepted response');
      return null;
    }

    // Check if the version is above the current one
    if (version < this.version) {
      resolvedLogger.d(
        'Received version ($version) of shadow document is '
        'not above the current one (${this.version}), we do nothing.',
      );
      return this;
    }

    final desired = MixinAwsIotShadowDoc.getDesiredState(state, logger: resolvedLogger);
    final reported = MixinAwsIotShadowDoc.getReportedState(state, logger: resolvedLogger);

    if (version == this.version) {
      desired?.addAll(desiredState);
      reported?.addAll(reportedState);
    }

    return copyWith(version: version, desiredState: desired, reportedState: reported);
  }

  /// This method generates a jsonString to be sent to the AWS IoT Device Shadow service when
  /// requesting an update. [newDesiredState] is a map that contains the attributes to be updated.
  /// [clientToken] is a unique identifier for the request.
  ///
  /// On success, the value is the json string, or `null` if there is no change between the current
  /// desired state and the new one. The status is an error when the json can't be encoded, which
  /// happens when [newDesiredState] contains an object which has no json representation.
  ///
  /// The problems are logged with [logger], or with a logger of the class when it's null.
  ResultWithBoolStatus<String> getJsonForUpdateRequest(
    Map<String, dynamic> newDesiredState,
    String clientToken, {
    MixinActLogger? logger,
  }) {
    // Merge the desired state with the current one and check if there is at least one change
    var hasChange = false;
    final mergedDesiredState = Map<String, dynamic>.from(desiredState);

    newDesiredState.forEach((key, value) {
      if (mergedDesiredState[key] != value) {
        hasChange = true;
        mergedDesiredState[key] = value;
      }
    });

    if (!hasChange) {
      return const ResultWithBoolStatus(status: BoolResultStatus.success);
    }

    final json = MixinAwsIotShadowDoc.getJsonForUpdateRequest(
      mergedDesiredState,
      version,
      clientToken,
    );

    return MixinAwsIotShadowDoc.getJsonAsString(json, logger: _resolveLogger(logger));
  }

  /// This method checks if the provided accepted response [jsonString] contains the client token
  /// specified in the [expectedClientToken] parameter
  ///
  /// The problems are logged with [logger], or with a logger of the class when it's null.
  static bool isClientTokenValid(
    String jsonString,
    String expectedClientToken, {
    MixinActLogger? logger,
  }) {
    final resolvedLogger = _resolveLogger(logger);

    // Get the json object from the string
    final json = MixinAwsIotShadowDoc.getJsonFromString(jsonString, logger: resolvedLogger);
    if (json == null) {
      return false;
    }

    // Get the client token from the json object
    final responseToken = MixinAwsIotShadowDoc.getClientToken(json, logger: resolvedLogger);

    return responseToken == expectedClientToken;
  }

  /// Get the logger to log with: the one given by the caller, or a logger of the class
  static MixinActLogger _resolveLogger(MixinActLogger? logger) =>
      logger ?? LogsHelper(category: _loggerCategory);

  /// Class properties
  @override
  List<Object?> get props => [version, desiredState, reportedState];
}
