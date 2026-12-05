// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_config_manager/act_config_manager.dart';
import 'package:act_firebase_crash/act_firebase_crash.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:firebase_crashlytics_platform_interface/firebase_crashlytics_platform_interface.dart';
import 'package:flutter/foundation.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

/// The channel Crashlytics reads the constants of the application from.
const _crashlyticsChannel = "plugins.flutter.io/firebase_crashlytics";

/// The asset key of the configuration file the tests serve.
const _configKey = "assets/config/default.yaml";

/// The options of the application under test.
final _options = CoreFirebaseOptions(
  apiKey: "aKey",
  appId: "anApp",
  messagingSenderId: "aSender",
  projectId: "aProject",
);

/// The Firebase of a test, which starts an application Crashlytics can hang under.
///
/// The Firebase which the tests of the other packages use says nothing of Crashlytics, and
/// Crashlytics refuses to start under an application which does not tell whether it collects.
class _FakeFirebaseCore implements TestFirebaseCoreHostApi {
  /// Gives an app of the given name, as if it was initialized.
  @override
  Future<CoreInitializeResponse> initializeApp(
    String appName,
    CoreFirebaseOptions initializeAppRequest,
  ) async => _anApp(appName);

  /// Gives the default app, as if the core was initialized.
  @override
  Future<List<CoreInitializeResponse>> initializeCore() async => [_anApp(defaultFirebaseAppName)];

  /// Gives the options the fake holds.
  @override
  Future<CoreFirebaseOptions> optionsFromResource() async => _options;

  /// The application Firebase answers with.
  CoreInitializeResponse _anApp(String name) => CoreInitializeResponse(
    name: name,
    options: _options,
    pluginConstants: {
      _crashlyticsChannel: {"isCrashlyticsCollectionEnabled": false},
    },
  );
}

/// The Crashlytics of a device, answered by the test.
///
/// It records what it was told, which is what a test reads instead of looking at a console nothing
/// writes to.
class FakeCrashlytics extends FirebaseCrashlyticsPlatform with MockPlatformInterfaceMixin {
  /// The messages which were logged, in the order they were logged.
  final List<String> logs;

  /// The errors which were recorded, in the order they were recorded.
  final List<({String exception, bool fatal})> errors;

  /// The identifiers of the user which were set, in the order they were set.
  final List<String> identifiers;

  /// The number of times the reports which were not sent were asked for.
  int sendUnsentReportsCount;

  /// The number of times the reports which were not sent were dropped.
  int deleteUnsentReportsCount;

  /// Whether the device holds reports which were not sent.
  bool unsentReports;

  /// Whether the application crashed the last time it ran.
  bool crashedOnPreviousExecution;

  /// Whether the device collects the crashes.
  bool collectionEnabled;

  /// What Crashlytics throws instead of answering, when the test gave one.
  Object? failure;

  /// What Crashlytics throws instead of sending the reports, when the test gave one.
  Object? sendUnsentReportsFailure;

  /// Tells whether the collection is enabled.
  @override
  bool get isCrashlyticsCollectionEnabled => collectionEnabled;

  /// Class constructor
  FakeCrashlytics({required super.appInstance})
    : logs = [],
      errors = [],
      identifiers = [],
      sendUnsentReportsCount = 0,
      deleteUnsentReportsCount = 0,
      unsentReports = false,
      crashedOnPreviousExecution = false,
      collectionEnabled = false,
      failure = null,
      sendUnsentReportsFailure = null;

  /// Puts the device back in the state it is in when a test starts.
  void reset() {
    logs.clear();
    errors.clear();
    identifiers.clear();
    sendUnsentReportsCount = 0;
    deleteUnsentReportsCount = 0;
    unsentReports = false;
    crashedOnPreviousExecution = false;
    collectionEnabled = false;
    failure = null;
    sendUnsentReportsFailure = null;
  }

  /// Remembers whether the collection is enabled.
  @override
  FirebaseCrashlyticsPlatform setInitialValues({required bool isCrashlyticsCollectionEnabled}) {
    collectionEnabled = isCrashlyticsCollectionEnabled;

    return this;
  }

  /// Tells whether reports are waiting to be sent.
  @override
  Future<bool> checkForUnsentReports() async {
    _failIfAsked();

    return unsentReports;
  }

  /// Counts the deletions and forgets the reports waiting.
  @override
  Future<void> deleteUnsentReports() async {
    _failIfAsked();
    deleteUnsentReportsCount++;
    unsentReports = false;
  }

  /// Tells whether the test says the application crashed on its previous execution.
  @override
  Future<bool> didCrashOnPreviousExecution() async {
    _failIfAsked();

    return crashedOnPreviousExecution;
  }

  /// Records the exception and whether it was fatal.
  @override
  Future<void> recordError({
    required String exception,
    required String information,
    required String? reason,
    bool fatal = false,
    String? buildId,
    List<String> loadingUnits = const [],
    List<Map<String, String>>? stackTraceElements,
  }) async {
    _failIfAsked();
    errors.add((exception: exception, fatal: fatal));
  }

  /// Records the message.
  @override
  Future<void> log(String message) async {
    _failIfAsked();
    logs.add(message);
  }

  /// Counts the sendings and forgets the reports waiting.
  @override
  Future<void> sendUnsentReports() async {
    _failIfAsked();
    final sendFailure = sendUnsentReportsFailure;
    if (sendFailure != null) {
      Error.throwWithStackTrace(sendFailure, StackTrace.current);
    }

    sendUnsentReportsCount++;
    unsentReports = false;
  }

  /// Remembers whether the collection is enabled.
  @override
  Future<void> setCrashlyticsCollectionEnabled(bool enabled) async {
    _failIfAsked();
    collectionEnabled = enabled;
  }

  /// Records the identifier.
  @override
  Future<void> setUserIdentifier(String identifier) async {
    _failIfAsked();
    identifiers.add(identifier);
  }

  /// Does nothing.
  @override
  Future<void> setCustomKey(String key, String value) async {}

  /// Throws what the test gave as the failure of Crashlytics, when it gave one.
  void _failIfAsked() {
    final failure = this.failure;
    if (failure != null) {
      Error.throwWithStackTrace(failure, StackTrace.current);
    }
  }

  /// Starts the Firebase of the test and answers for the Crashlytics of its device.
  ///
  /// Crashlytics only works under the default application, and both that application and the
  /// Crashlytics which serves it are kept for the whole test file: the plugin caches them the first
  /// time it is asked for one, and never looks them up again. So this is called once for the file,
  /// and a test which needs a device in a given state sets it on the Crashlytics it returns rather
  /// than by installing another one.
  static Future<FakeCrashlytics> install() async {
    TestFirebaseCoreHostApi.setUp(_FakeFirebaseCore());
    final app = await Firebase.initializeApp();

    final crashlytics = FakeCrashlytics(appInstance: app);
    FirebaseCrashlyticsPlatform.instance = crashlytics;

    return crashlytics;
  }
}

/// The configuration of an application which reports its crashes.
///
/// A real configuration reads its environment from the value the application was built with, and a
/// test cannot build itself twice. This one takes the environment as an argument and drops the one
/// the build gives it.
class FakeCrashConfig extends AbstractConfigManager with MixinFirebaseCrashConf, MixinLoggerConfig {
  /// The environment the test wants the application to run in.
  final Environment _env;

  /// The environment the test chose.
  @override
  Environment get env => _env;

  /// Class constructor
  FakeCrashConfig({this._env = Environment.development}) : super(logger: const SilentLogger());

  /// Serves [content] as the configuration file of an application which runs in [env], and returns
  /// the manager which reads it.
  ///
  /// The caller has to stop serving the assets and to dispose the manager once the test is over.
  static Future<FakeCrashConfig> withContent(
    String content, {
    Environment env = Environment.development,
  }) async {
    FakeAssets.serve({_configKey: content});

    final manager = FakeCrashConfig(env: env);
    await manager.initLifeCycle();

    return manager;
  }
}

/// The logger manager of an application which reports its crashes.
class FakeLoggerManager extends LoggerManager {
  /// What adding an external logger throws, when the test gave one.
  Object? addExternalLoggerFailure;

  /// Class constructor
  FakeLoggerManager({required FakeCrashConfig config}) : super(loggerConfigGetter: (() => config));

  /// Throws [addExternalLoggerFailure] when the test gave one, adds the [externalLogger] otherwise.
  @override
  Future<void> addExternalLogger(Enum loggerKey, MixinExternalLogger externalLogger) async {
    final failure = addExternalLoggerFailure;
    if (failure != null) {
      Error.throwWithStackTrace(failure, StackTrace.current);
    }

    await super.addExternalLogger(loggerKey, externalLogger);
  }
}

/// The global manager of an application with a view, which keeps the handlers of the errors of
/// Flutter it is given.
///
/// The hooks which give the errors of Flutter to those handlers are installed when the application
/// runs, which a test of the crash service doesn't do: the test gives the errors to the handlers
/// itself.
class FakeCrashGlobalManager extends AbsGlobalManager with MixinUiGlobalManager {
  /// The handlers of the errors of Flutter, in the order they were added.
  final List<FlutterExceptionHandler> flutterExceptionHandlers;

  /// Class constructor
  ///
  /// The manager sets itself as the instance of the application.
  FakeCrashGlobalManager() : flutterExceptionHandlers = [], super.create() {
    AbsGlobalManager.setInstance = this;
  }

  /// Give [details] to the handlers, the way the hook of Flutter does.
  void reportFlutterError(FlutterErrorDetails details) {
    for (final handler in flutterExceptionHandlers.toList()) {
      handler(details);
    }
  }

  /// Keep the [handler] to give it the errors later.
  @override
  void addFlutterExceptionHandler(FlutterExceptionHandler handler) =>
      flutterExceptionHandlers.add(handler);

  /// Forget the [handler].
  @override
  void removeFlutterExceptionHandler(FlutterExceptionHandler handler) =>
      flutterExceptionHandlers.remove(handler);

  /// {@macro act_global_manager.AbsGlobalManager.registerManagers}
  @override
  Future<void> registerManagers() async {}
}
