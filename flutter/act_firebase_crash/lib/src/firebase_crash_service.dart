// SPDX-FileCopyrightText: 2024 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_config_manager/act_config_manager.dart';
import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_firebase_core/act_firebase_core.dart';
import "package:act_firebase_crash/src/data/firebase_constants.dart" as firebase_constants;
import 'package:act_firebase_crash/src/loggers/crashlytics_external_logger.dart';
import 'package:act_firebase_crash/src/mixins/mixin_firebase_crash_conf.dart';
import 'package:act_firebase_crash/src/models/firebase_crash_debug_config.dart';
import 'package:act_firebase_crash/src/models/firebase_crash_debug_session_exception.dart';
import 'package:act_firebase_crash/src/types/crashlytics_logger_types.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

/// This is the service used to manage Firebase Crashlytics on the app
class FirebaseCrashService extends AbsFirebaseService {
  /// Logs category for crashlytics service
  static const _loggerCategory = "crashlytics";

  /// The service logs helper
  late final LogsHelper _logsHelper;

  /// This is env manager with the env variables needed by the firebase crash service
  final MixinFirebaseCrashConf _confManager;

  /// If given, this allows to create a session for debugging the application (to use with the
  /// user permission).
  FirebaseCrashDebugConfig? _crashDebugConfig;

  /// If true, the data collection is enabled and all the crash will be stored in the app.
  /// If false, no data collection will be stored if there are some elements left, there will be
  /// deleted.
  bool _enableDataCollection;

  /// If true, the collected logs will be sent automatically.
  /// If false, the collected logs have to be sent manually.
  bool _enableAutoDataCollection;

  /// The logger used when a failure of Crashlytics has to be logged: it only writes to the console,
  /// so the failure can't loop back into Crashlytics.
  final ConsoleExternalLogger _consoleLogger;

  /// Class constructor
  FirebaseCrashService({required this._confManager, this._crashDebugConfig})
    : _enableDataCollection = firebase_constants.defaultEnableCrashLogs,
      _enableAutoDataCollection = firebase_constants.defaultEnableAutoCrashLogs,
      _consoleLogger = ConsoleExternalLogger.withMinLevel();

  /// Called at the service initialization
  @override
  Future<void> initLifeCycle({LogsHelper? parentLogsHelper}) async {
    await super.initLifeCycle();
    _logsHelper = AbsFirebaseService.createLogsHelper(
      logCategory: _loggerCategory,
      parentLogsHelper: parentLogsHelper,
    );

    _enableDataCollection = _getConfValue(
      confVar: _confManager.firebaseCrashEnable,
      defaultValue: firebase_constants.defaultEnableCrashLogs,
      prodDefaultValue: firebase_constants.defaultProdEnableCrashLogs,
    );

    _enableAutoDataCollection = _getConfValue(
      confVar: _confManager.firebaseCrashAutoLogEnable,
      defaultValue: firebase_constants.defaultEnableAutoCrashLogs,
      prodDefaultValue: firebase_constants.defaultProdEnableAutoCrashLogs,
    );

    // When an update fails, its field takes back the state the device is in, so a later call with
    // the same value does the update instead of answering that there is nothing to do
    if (_enableDataCollection) {
      // We initialize the data collect
      final isEnabled = await _updateEnableDataCollection();
      if (!isEnabled) {
        _enableDataCollection = false;
      }
    }

    if (_crashDebugConfig != null) {
      // We initialize the config of crash debug
      final isConfigured = await _updateCrashDebugConfig();
      if (!isConfigured) {
        _crashDebugConfig = null;
      }
    }

    final isAutoUpdated = await _updateEnableAutoDataCollection();
    if (!isAutoUpdated) {
      _enableAutoDataCollection = FirebaseCrashlytics.instance.isCrashlyticsCollectionEnabled;
    }
  }

  /// Enable/disable logs collection
  ///
  /// If true, the data collection is enabled and all the crash will be stored in the app.
  /// If false, no data collection will be stored if there are some elements left, there will be
  /// deleted.
  ///
  /// Returns true if the collection is now in the state asked. Returns false if Crashlytics failed
  /// (the failure is logged): nothing is changed in that case, so the call can be retried.
  // Because this method could be a setter we use positional parameter and it's ok
  // ignore: avoid_positional_boolean_parameters
  Future<bool> setEnableDataCollection(bool value) async {
    if (value == _enableDataCollection) {
      // Nothing to do
      return true;
    }

    final previousValue = _enableDataCollection;
    _enableDataCollection = value;
    final isUpdated = await _updateEnableDataCollection();
    if (!isUpdated) {
      _enableDataCollection = previousValue;
    }

    return isUpdated;
  }

  /// Enable/disable logs collection
  ///
  /// The information is stored in the app properties (therefore, it's kept between each app launch)
  ///
  /// If true, the collected logs will be sent automatically.
  /// If false, the collected logs have to be sent manually.
  ///
  /// Returns true if the collection is now in the state asked. Returns false if Crashlytics failed
  /// (the failure is logged): the value is not kept in that case, so the call can be retried.
  // Because this method could be a setter we use positional parameter and it's ok
  // ignore: avoid_positional_boolean_parameters
  Future<bool> setEnableAutoDataCollection(bool value) async {
    if (value == _enableAutoDataCollection) {
      // Nothing to do
      return true;
    }

    final previousValue = _enableAutoDataCollection;
    _enableAutoDataCollection = value;
    final isUpdated = await _updateEnableAutoDataCollection();
    if (!isUpdated) {
      _enableAutoDataCollection = previousValue;
    }

    return isUpdated;
  }

  /// Call [FirebaseCrashlytics.sendUnsentReports] method
  ///
  /// This method is only relevant if [_enableAutoDataCollection] is equals to false
  ///
  /// Returns true if the call succeeded, false if Crashlytics failed (the failure is logged).
  Future<bool> sendUnsentReports() async {
    var isDone = false;
    try {
      await FirebaseCrashlytics.instance.sendUnsentReports();
      isDone = true;
    } catch (error) {
      _logsHelper.e("Failed to send the unsent reports. Error: $error");
    }

    return isDone;
  }

  /// Call [FirebaseCrashlytics.deleteUnsentReports] method
  ///
  /// This method is only relevant if [_enableAutoDataCollection] is equals to false
  ///
  /// Returns true if the call succeeded, false if Crashlytics failed (the failure is logged).
  Future<bool> deleteUnsentReports() async {
    var isDone = false;
    try {
      await FirebaseCrashlytics.instance.deleteUnsentReports();
      isDone = true;
    } catch (error) {
      _logsHelper.e("Failed to delete the unsent reports. Error: $error");
    }

    return isDone;
  }

  /// Call [FirebaseCrashlytics.checkForUnsentReports] method
  ///
  /// This method is only relevant if [_enableAutoDataCollection] is equals to false
  ///
  /// On success, the value is true if some reports are waiting to be sent. The status is an error
  /// when Crashlytics failed (the failure is logged).
  Future<ResultWithBoolStatus<bool>> checkForUnsentReports() async {
    bool? hasUnsentReports;
    var status = BoolResultStatus.error;
    try {
      hasUnsentReports = await FirebaseCrashlytics.instance.checkForUnsentReports();
      status = BoolResultStatus.success;
    } catch (error) {
      _logsHelper.e("Failed to check for unsent reports. Error: $error");
    }

    return ResultWithBoolStatus(status: status, value: hasUnsentReports);
  }

  /// Call [FirebaseCrashlytics.didCrashOnPreviousExecution] method
  ///
  /// Checks whether the app crashed on its previous run.
  ///
  /// On success, the value is true if the app crashed on its previous run. The status is an error
  /// when Crashlytics failed (the failure is logged).
  Future<ResultWithBoolStatus<bool>> didCrashOnPreviousExecution() async {
    bool? hasCrashed;
    var status = BoolResultStatus.error;
    try {
      hasCrashed = await FirebaseCrashlytics.instance.didCrashOnPreviousExecution();
      status = BoolResultStatus.success;
    } catch (error) {
      _logsHelper.e("Failed to check if the app crashed on its previous run. Error: $error");
    }

    return ResultWithBoolStatus(status: status, value: hasCrashed);
  }

  /// Enable/disable the debugging of the app through Crashlytics
  ///
  /// This allows to send the application logs to Firebase Crashlytics with an identifier to
  /// identify the user. The identifier may be random and not linked to the user (in the view you
  /// can display the id to user to return it to you)
  ///
  /// The information is stored in the app properties (therefore, it's kept between each app
  /// launch).
  ///
  /// If [value] is null, the debugging is disabled.
  ///
  /// Returns true if the debugging is now in the state asked. Returns false if Crashlytics failed
  /// (the failure is logged): the value is not kept in that case, so the call can be retried.
  Future<bool> setCrashDebugConfig(FirebaseCrashDebugConfig? value) async {
    if (_crashDebugConfig == value) {
      // Nothing to do
      return true;
    }

    final previousValue = _crashDebugConfig;
    _crashDebugConfig = value;
    final isUpdated = await _updateCrashDebugConfig();
    if (!isUpdated) {
      _crashDebugConfig = previousValue;
    }

    return isUpdated;
  }

  /// This method generates a specific error to send all the crash debug logs kept since the last
  /// crash.
  ///
  /// The logs are only sent at the app restart. Therefore, if you are debugging live you have to
  /// ask the distant user to restart its app.
  ///
  /// Return false, if you haven't set the crash debug config or if Crashlytics failed (the failure
  /// is logged)
  Future<bool> sendCrashDebugReport({bool forceCrash = false}) async {
    final crashDebugConfig = _crashDebugConfig;
    if (crashDebugConfig == null) {
      // There is no crash debug config set; therefore nothing has to be sent
      _logsHelper.e(
        "We can't send a crash debug report, if you haven't set the crash debug "
        "config",
      );
      return false;
    }

    var isSent = false;
    try {
      await FirebaseCrashlytics.instance.recordError(
        FirebaseCrashDebugSessionException(crashDebugConfig.identifier),
        null,
      );
      isSent = true;
    } catch (error) {
      _logsHelper.e("Failed to send the crash debug report. Error: $error");
    }

    return isSent;
  }

  /// The method manages the init/deinit of the data collection depending of
  /// [_enableDataCollection].
  ///
  /// The method doesn't test if the updating has already be done (therefore it's better to do tests
  /// before calling it).
  ///
  /// Returns false if Crashlytics failed (the failure is logged): the collection is not changed in
  /// that case.
  Future<bool> _updateEnableDataCollection() async {
    final globalManager = AbsGlobalManager.instance! as MixinUiGlobalManager;
    final loggerManager = globalGetIt().get<LoggerManager>();
    final crashlytics = FirebaseCrashlytics.instance;

    var isUpdated = false;
    if (_enableDataCollection) {
      globalManager.addFlutterExceptionHandler(_recordFlutterFatalError);
      loggerManager.addPlatformErrorCallback(_recordErrorCrash);
      isUpdated = true;
    } else {
      // We don't want to manage crash data collection any more; therefore we delete the unsent
      // reports. We do it first, so the collection stays as it was if it fails.
      try {
        await crashlytics.deleteUnsentReports();
        globalManager.removeFlutterExceptionHandler(_recordFlutterFatalError);
        loggerManager.removePlatformErrorCallback(_recordErrorCrash);
        isUpdated = true;
      } catch (error) {
        _logsHelper.e("Failed to delete the unsent reports. Error: $error");
      }
    }

    return isUpdated;
  }

  /// The method manages the init/deinit of the auto data collection depending of
  /// [_enableAutoDataCollection].
  ///
  /// The method doesn't test if the updating has already be done (therefore it's better to do tests
  /// before calling it).
  ///
  /// Returns false if Crashlytics failed to change the collection (the failure is logged). Once the
  /// collection is enabled, a failure to send the unsent reports is only logged.
  Future<bool> _updateEnableAutoDataCollection() async {
    final crashlytics = FirebaseCrashlytics.instance;

    final realState = crashlytics.isCrashlyticsCollectionEnabled;
    if (realState == _enableAutoDataCollection) {
      // Nothing to do
      return true;
    }

    var isUpdated = false;
    try {
      await crashlytics.setCrashlyticsCollectionEnabled(_enableAutoDataCollection);
      isUpdated = true;
    } catch (error) {
      _logsHelper.e("Failed to update the auto data collection. Error: $error");
    }

    if (isUpdated && _enableAutoDataCollection) {
      // Send unsent reports if not already done; the collection is enabled even if it fails
      await sendUnsentReports();
    }

    return isUpdated;
  }

  /// The method manages the init/deinit of the crash debugging depending of [_crashDebugConfig].
  ///
  /// The method doesn't test if the updating has already be done (therefore it's better to do tests
  /// before calling it).
  ///
  /// Returns false if Crashlytics failed to set the identifier of the user (the failure is logged):
  /// the debugging is not changed in that case. Once the identifier is set, a failure to replace
  /// the logger of the session is only logged.
  Future<bool> _updateCrashDebugConfig() async {
    final crashlytics = FirebaseCrashlytics.instance;
    final loggerManager = globalGetIt().get<LoggerManager>();
    final crashDebugConfig = _crashDebugConfig;

    var isIdentifierSet = false;
    try {
      // An empty identifier removes the existing one
      await crashlytics.setUserIdentifier(crashDebugConfig?.identifier ?? "");
      isIdentifierSet = true;
    } catch (error) {
      _logsHelper.e(
        "Failed to update the user identifier of the crash debug config. Error: $error",
      );
    }

    if (!isIdentifierSet) {
      return false;
    }

    try {
      if (crashDebugConfig == null) {
        await loggerManager.removeExternalLogger(CrashlyticsLoggerType.crash);
      } else {
        // The logger keeps the config it was built with, and the level of that config is the level
        // it logs from; therefore it is replaced as soon as the config changes.
        await loggerManager.addExternalLogger(
          CrashlyticsLoggerType.crash,
          CrashlyticsExternalLogger(crashDebugConfig: crashDebugConfig),
        );
      }
    } catch (error) {
      _logsHelper.e("Failed to update the logger of the crash debug config. Error: $error");
    }

    return true;
  }

  /// Called when an error crash is recorded
  ///
  /// A failure of Crashlytics is only logged to the console: logging it with the logger of the
  /// application could end up in Crashlytics again.
  Future<void> _recordErrorCrash(Object exception, StackTrace stackTrace) async {
    try {
      await FirebaseCrashlytics.instance.recordError(exception, stackTrace, fatal: true);
    } catch (error, errorStackTrace) {
      _logToConsole("Failed to record the crash in Crashlytics", error, errorStackTrace);
    }
  }

  /// Called when Flutter reports an error which nothing caught
  ///
  /// A failure of Crashlytics is only logged to the console: logging it with the logger of the
  /// application could end up in Crashlytics again.
  Future<void> _recordFlutterFatalError(FlutterErrorDetails details) async {
    try {
      await FirebaseCrashlytics.instance.recordFlutterFatalError(details);
    } catch (error, errorStackTrace) {
      _logToConsole("Failed to record the Flutter error in Crashlytics", error, errorStackTrace);
    }
  }

  /// Log the [message] and its [error] to the console only
  void _logToConsole(String message, Object error, StackTrace stackTrace) {
    _consoleLogger.log(
      message: message,
      level: LogsLevel.error,
      error: error,
      stackTrace: stackTrace,
    );
  }

  /// Get the env value depending of the default value and the prod default value
  T _getConfValue<T>({
    required ConfigVar<T> confVar,
    required T defaultValue,
    T? prodDefaultValue,
  }) {
    final tmpValue = confVar.load();

    if (tmpValue != null) {
      return tmpValue;
    }

    if (prodDefaultValue != null && _confManager.env == Environment.production) {
      return prodDefaultValue;
    }

    return defaultValue;
  }

  /// {@macro act_foundation.MixinWithLifeCycleDispose.disposeLifeCycle}
  ///
  /// Unregisters the error handlers and the external logger the service registered.
  @override
  Future<void> disposeLifeCycle() async {
    final globalManager = AbsGlobalManager.instance! as MixinUiGlobalManager;
    final loggerManager = globalGetIt().get<LoggerManager>();

    globalManager.removeFlutterExceptionHandler(_recordFlutterFatalError);
    loggerManager.removePlatformErrorCallback(_recordErrorCrash);
    await loggerManager.removeExternalLogger(CrashlyticsLoggerType.crash);

    await super.disposeLifeCycle();
  }
}
