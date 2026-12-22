// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_config_manager/act_config_manager.dart';
import 'package:act_firebase_crash/act_firebase_crash.dart';
import 'package:act_firebase_crash/src/types/crashlytics_logger_types.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_crash.dart';

/// The configuration of an application which says nothing of its crashes.
const _quietConf = "logs:\n  level: trace";

/// The configuration of an application which asks for its crashes to be collected and sent.
const _collectingConf = """
logs:
  level: trace
firebase:
  crash:
    enable: true
    autoLogEnable: true
""";

/// The configuration of an application which refuses to collect its crashes.
const _notCollectingConf = """
logs:
  level: trace
firebase:
  crash:
    enable: false
    autoLogEnable: false
""";

/// The session a test opens to gather the logs of an application.
const _aSession = FirebaseCrashDebugConfig(identifier: "anId");

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeCrashlytics crashlytics;
  late FakeCrashGlobalManager globalManager;
  late FakeExternalLogger logs;
  late FakeCrashConfig config;
  late FakeLoggerManager loggerManager;

  setUpAll(() async => crashlytics = await FakeCrashlytics.install());

  setUp(() {
    crashlytics.reset();
    logs = FakeExternalLogger();
    globalManager = FakeCrashGlobalManager();
  });

  tearDown(() async {
    // The loggers live in the logger of the application, which the whole test file shares, so the
    // one a session added has to go before the next test opens another one
    await loggerManager.removeExternalLogger(CrashlyticsLoggerType.crash);
    await globalManager.managers.reset();
    await config.disposeLifeCycle();
    FakeAssets.stop();
  });

  /// Builds the crash service of an application which reads [content] as its configuration and runs
  /// in the environment [env], and initializes it.
  ///
  /// The service is given [session] to gather the logs of the application from the start when one
  /// is given.
  Future<FirebaseCrashService> aService({
    String content = _quietConf,
    Environment env = Environment.development,
    FirebaseCrashDebugConfig? session,
  }) async {
    config = await FakeCrashConfig.withContent(content, env: env);
    loggerManager = FakeLoggerManager(config: config);
    await loggerManager.initLifeCycle();
    globalManager.managers.registerSingleton<LoggerManager>(loggerManager);

    final service = FirebaseCrashService(confManager: config, crashDebugConfig: session);
    await service.initLifeCycle(parentLogsHelper: logs.buildHelper(category: "firebase"));

    return service;
  }

  /// Reports an error of the platform the way the global manager does when nothing caught it.
  void aPlatformError() => loggerManager.logUncaughtError(Exception("a failure"), StackTrace.empty);

  group("FirebaseCrashService.initLifeCycle", () {
    test("leaves the crashes on the device of an application which says nothing of them", () async {
      await aService();

      expect(crashlytics.collectionEnabled, isFalse);
    });

    test("records nothing of an application which says nothing of its crashes", () async {
      await aService();

      aPlatformError();
      await pumpEventQueue();

      expect(crashlytics.errors, isEmpty);
    });

    test("collects the crashes of a production application which says nothing of them", () async {
      await aService(env: Environment.production);

      expect(crashlytics.collectionEnabled, isTrue);
    });

    test("sends the reports of a production application which were left on the device", () async {
      await aService(env: Environment.production);

      expect(crashlytics.sendUnsentReportsCount, 1);
    });

    test(
      "follows the configuration of a production application which refuses to collect",
      () async {
        await aService(content: _notCollectingConf, env: Environment.production);

        expect(crashlytics.collectionEnabled, isFalse);
      },
    );

    test("collects the crashes of an application which asks for it", () async {
      await aService(content: _collectingConf);

      expect(crashlytics.collectionEnabled, isTrue);
    });

    test("records the errors of the platform as fatal ones", () async {
      await aService(content: _collectingConf);

      aPlatformError();
      await pumpEventQueue();

      expect(crashlytics.errors, [(exception: "Exception: a failure", fatal: true)]);
    });

    test("records the errors of Flutter which nothing caught", () async {
      await aService(content: _collectingConf);

      globalManager.reportFlutterError(FlutterErrorDetails(exception: Exception("a failure")));
      await pumpEventQueue();

      expect(crashlytics.errors, isNotEmpty);
    });

    test("names the session it is given to gather the logs of the application", () async {
      await aService(session: _aSession);

      expect(crashlytics.identifiers, ["anId"]);
    });

    test("writes the logs of the application to the session it is given", () async {
      await aService(session: _aSession);

      loggerManager.w("a message");
      await pumpEventQueue();

      expect(crashlytics.logs.single, endsWith("a message"));
    });

    test("turns the automatic sending on later when the device refused it at start", () async {
      crashlytics.failure = StateError("a failure");
      final service = await aService(content: _collectingConf);
      crashlytics.failure = null;

      final isSet = await service.setEnableAutoDataCollection(true);
      expect(isSet, isTrue);
      expect(crashlytics.collectionEnabled, isTrue);
    });

    test("opens the session later when the device refused to name the user at start", () async {
      crashlytics.failure = StateError("a failure");
      final service = await aService(session: _aSession);
      crashlytics.failure = null;

      final isSet = await service.setCrashDebugConfig(_aSession);
      expect(isSet, isTrue);
      expect(crashlytics.identifiers, ["anId"]);
    });
  });

  group("FirebaseCrashService when the device fails to record an error", () {
    test("keeps the application running when it cannot record an error of the platform", () async {
      await aService(content: _collectingConf);
      crashlytics.failure = StateError("a failure");

      aPlatformError();
      await pumpEventQueue();

      expect(crashlytics.errors, isEmpty);
    });

    test("keeps the application running when it cannot record an error of Flutter", () async {
      await aService(content: _collectingConf);
      crashlytics.failure = StateError("a failure");

      globalManager.reportFlutterError(FlutterErrorDetails(exception: Exception("a failure")));
      await pumpEventQueue();

      expect(crashlytics.errors, isEmpty);
    });

    test("writes the failure to the console and not to the logs of the application", () async {
      await aService(content: _collectingConf);
      final printed = <String>[];
      crashlytics.failure = StateError("a failure");

      await runZoned(
        () async {
          aPlatformError();
          await pumpEventQueue();
        },
        zoneSpecification: ZoneSpecification(
          print: (self, parent, zone, line) => printed.add(line),
        ),
      );

      expect(printed.join("\n"), contains("Failed to record the crash in Crashlytics"));
      expect(logs.recordsAtLevel(LogsLevel.error), isEmpty);
    });
  });

  group("FirebaseCrashService.setEnableDataCollection", () {
    test("records the errors of the platform once the collection is turned on", () async {
      final service = await aService();

      await service.setEnableDataCollection(true);
      aPlatformError();
      await pumpEventQueue();

      expect(crashlytics.errors, [(exception: "Exception: a failure", fatal: true)]);
    });

    test("stops recording the errors of the platform once the collection is turned off", () async {
      final service = await aService(content: _collectingConf);

      await service.setEnableDataCollection(false);
      aPlatformError();
      await pumpEventQueue();

      expect(crashlytics.errors, isEmpty);
    });

    test("drops the reports left on the device once the collection is turned off", () async {
      final service = await aService(content: _collectingConf);

      await service.setEnableDataCollection(false);

      expect(crashlytics.deleteUnsentReportsCount, 1);
    });

    test("leaves the device alone when the collection is already in the asked state", () async {
      final service = await aService();

      await service.setEnableDataCollection(false);

      expect(crashlytics.deleteUnsentReportsCount, 0);
    });

    test("answers that the collection is in the asked state", () async {
      final service = await aService();

      final isSet = await service.setEnableDataCollection(true);
      expect(isSet, isTrue);
    });

    test(
      "answers a failure and keeps collecting when the device cannot drop the reports",
      () async {
        final service = await aService(content: _collectingConf);
        crashlytics.failure = StateError("a failure");

        final isDone = await service.setEnableDataCollection(false);
        crashlytics.failure = null;
        aPlatformError();
        await pumpEventQueue();

        expect(isDone, isFalse);
        expect(crashlytics.errors, [(exception: "Exception: a failure", fatal: true)]);
      },
    );

    test("can turn the collection off again once the device works", () async {
      final service = await aService(content: _collectingConf);
      crashlytics.failure = StateError("a failure");
      await service.setEnableDataCollection(false);
      crashlytics.failure = null;

      final isSet = await service.setEnableDataCollection(false);
      expect(isSet, isTrue);
      expect(crashlytics.deleteUnsentReportsCount, 1);
    });
  });

  group("FirebaseCrashService.setEnableAutoDataCollection", () {
    test("tells the device to collect once the automatic sending is turned on", () async {
      final service = await aService();

      await service.setEnableAutoDataCollection(true);

      expect(crashlytics.collectionEnabled, isTrue);
    });

    test("sends the reports left on the device once the automatic sending is on", () async {
      final service = await aService();

      await service.setEnableAutoDataCollection(true);

      expect(crashlytics.sendUnsentReportsCount, 1);
    });

    test("tells the device to stop collecting once the automatic sending is off", () async {
      final service = await aService(content: _collectingConf);

      await service.setEnableAutoDataCollection(false);

      expect(crashlytics.collectionEnabled, isFalse);
    });

    test("leaves the device alone when the sending is already in the asked state", () async {
      final service = await aService();

      await service.setEnableAutoDataCollection(false);

      expect(crashlytics.sendUnsentReportsCount, 0);
    });

    test("answers that the sending is in the asked state", () async {
      final service = await aService();

      final isSet = await service.setEnableAutoDataCollection(true);
      expect(isSet, isTrue);
    });

    test("answers a failure when the device cannot change the collection", () async {
      final service = await aService();
      crashlytics.failure = StateError("a failure");

      final isSet = await service.setEnableAutoDataCollection(true);
      expect(isSet, isFalse);
      expect(crashlytics.collectionEnabled, isFalse);
    });

    test("keeps the automatic sending on when the reports left cannot be sent", () async {
      final service = await aService();
      crashlytics.sendUnsentReportsFailure = StateError("a failure");

      final isSet = await service.setEnableAutoDataCollection(true);
      expect(isSet, isTrue);
      expect(crashlytics.collectionEnabled, isTrue);
    });

    test("can turn the automatic sending on again once the device works", () async {
      final service = await aService();
      crashlytics.failure = StateError("a failure");
      await service.setEnableAutoDataCollection(true);
      crashlytics.failure = null;

      final isSet = await service.setEnableAutoDataCollection(true);
      expect(isSet, isTrue);
      expect(crashlytics.collectionEnabled, isTrue);
    });
  });

  group("FirebaseCrashService reports left on the device", () {
    test("sends the reports the device kept", () async {
      final service = await aService();

      await service.sendUnsentReports();

      expect(crashlytics.sendUnsentReportsCount, 1);
    });

    test("drops the reports the device kept", () async {
      final service = await aService();

      await service.deleteUnsentReports();

      expect(crashlytics.deleteUnsentReportsCount, 1);
    });

    test("tells whether the device kept reports which were not sent", () async {
      final service = await aService();
      crashlytics.unsentReports = true;

      final result = await service.checkForUnsentReports();

      expect(result.isSuccess, isTrue);
      expect(result.value, isTrue);
    });

    test("tells whether the application crashed the last time it ran", () async {
      final service = await aService();
      crashlytics.crashedOnPreviousExecution = true;

      final result = await service.didCrashOnPreviousExecution();

      expect(result.isSuccess, isTrue);
      expect(result.value, isTrue);
    });

    test("answers that the device was not asked when it cannot send the reports", () async {
      final service = await aService();
      crashlytics.failure = StateError("a failure");

      final isAsked = await service.sendUnsentReports();
      expect(isAsked, isFalse);
    });

    test("answers that the reports were kept when the device cannot drop them", () async {
      final service = await aService();
      crashlytics.failure = StateError("a failure");

      final isDeleted = await service.deleteUnsentReports();
      expect(isDeleted, isFalse);
    });

    test("answers an error when the device cannot tell whether it kept reports", () async {
      final service = await aService();
      crashlytics.failure = StateError("a failure");

      final result = await service.checkForUnsentReports();

      expect(result.isError, isTrue);
      expect(result.value, isNull);
    });

    test("answers an error when the device cannot tell whether the application crashed", () async {
      final service = await aService();
      crashlytics.failure = StateError("a failure");

      final result = await service.didCrashOnPreviousExecution();

      expect(result.isError, isTrue);
      expect(result.value, isNull);
    });

    test("logs the failure of the device with its error", () async {
      final service = await aService();
      crashlytics.failure = StateError("a failure");

      await service.sendUnsentReports();

      final record = logs.recordsAtLevel(LogsLevel.error).single;
      expect(record.categories, ["firebase", "crashlytics"]);
      expect(record.message.toString(), contains("a failure"));
    });
  });

  group("FirebaseCrashService.sendCrashDebugReport", () {
    test("records the session the logs belong to, which is what sends them", () async {
      final service = await aService(session: _aSession);

      await service.sendCrashDebugReport();

      expect(crashlytics.errors.single.exception, contains("identifier: anId"));
    });

    test("answers that the report of the session was recorded", () async {
      final service = await aService(session: _aSession);

      final isRecorded = await service.sendCrashDebugReport();
      expect(isRecorded, isTrue);
    });

    test("records nothing when no session was opened", () async {
      final service = await aService();

      await service.sendCrashDebugReport();

      expect(crashlytics.errors, isEmpty);
    });

    test("answers that nothing was recorded when no session was opened", () async {
      final service = await aService();

      final isRecorded = await service.sendCrashDebugReport();
      expect(isRecorded, isFalse);
    });

    test("answers that nothing was recorded when the device cannot record it", () async {
      final service = await aService(session: _aSession);
      crashlytics.failure = StateError("a failure");

      final isRecorded = await service.sendCrashDebugReport();
      expect(isRecorded, isFalse);
    });

    test("logs under the logs it hangs from that no session was opened", () async {
      final service = await aService();

      await service.sendCrashDebugReport();

      expect(logs.records.single.categories, ["firebase", "crashlytics"]);
    });
  });

  group("FirebaseCrashService.sendCrashDebugReport level (RFL27)", () {
    test("logs at error level that no session was opened", () async {
      final service = await aService();

      await service.sendCrashDebugReport();

      expect(logs.recordsAtLevel(LogsLevel.error), hasLength(1));
    });
  });

  group("FirebaseCrashService.disposeLifeCycle", () {
    test("stops recording the errors of the platform", () async {
      final service = await aService(content: _collectingConf);

      await service.disposeLifeCycle();
      aPlatformError();
      await pumpEventQueue();

      expect(crashlytics.errors, isEmpty);
    });

    test("stops recording the errors of Flutter which nothing caught", () async {
      final service = await aService(content: _collectingConf);

      await service.disposeLifeCycle();
      globalManager.reportFlutterError(FlutterErrorDetails(exception: Exception("a failure")));
      await pumpEventQueue();

      expect(crashlytics.errors, isEmpty);
    });

    test("stops writing the logs of the application to the session", () async {
      final service = await aService(session: _aSession);

      await service.disposeLifeCycle();
      loggerManager.w("a message");
      await pumpEventQueue();

      expect(crashlytics.logs, isEmpty);
    });
  });

  group("FirebaseCrashService.setCrashDebugConfig", () {
    test("keeps the session named when its logger cannot be added", () async {
      final service = await aService();
      loggerManager.addExternalLoggerFailure = StateError("a failure");

      final isSet = await service.setCrashDebugConfig(_aSession);
      expect(isSet, isTrue);
      expect(crashlytics.identifiers, ["anId"]);
    });

    test("names the session the logs are gathered for", () async {
      final service = await aService();

      await service.setCrashDebugConfig(_aSession);

      expect(crashlytics.identifiers, ["anId"]);
    });

    test("writes the logs of the application to the session which was opened", () async {
      final service = await aService();

      await service.setCrashDebugConfig(_aSession);
      loggerManager.w("a message");
      await pumpEventQueue();

      expect(crashlytics.logs.single, endsWith("a message"));
    });

    test("forgets the user of the application once the session is closed", () async {
      final service = await aService(session: _aSession);

      await service.setCrashDebugConfig(null);

      expect(crashlytics.identifiers, ["anId", ""]);
    });

    test("stops writing the logs of the application once the session is closed", () async {
      final service = await aService(session: _aSession);

      await service.setCrashDebugConfig(null);
      loggerManager.w("a message");
      await pumpEventQueue();

      expect(crashlytics.logs, isEmpty);
    });

    test("leaves the device alone when no session was opened and none is asked for", () async {
      final service = await aService();

      await service.setCrashDebugConfig(null);

      expect(crashlytics.identifiers, isEmpty);
    });

    test("leaves the device alone when the session which is asked for is the open one", () async {
      final service = await aService(session: _aSession);

      await service.setCrashDebugConfig(_aSession);

      expect(crashlytics.identifiers, ["anId"]);
    });

    test("answers a failure and opens no session when the device cannot name the user", () async {
      final service = await aService();
      crashlytics.failure = StateError("a failure");

      final isDone = await service.setCrashDebugConfig(_aSession);
      crashlytics.failure = null;
      loggerManager.w("a message");
      await pumpEventQueue();

      expect(isDone, isFalse);
      expect(crashlytics.logs, isEmpty);
    });

    test("can open the session again once the device works", () async {
      final service = await aService();
      crashlytics.failure = StateError("a failure");
      await service.setCrashDebugConfig(_aSession);
      crashlytics.failure = null;

      final isSet = await service.setCrashDebugConfig(_aSession);
      expect(isSet, isTrue);
      expect(crashlytics.identifiers, ["anId"]);
    });

    test("answers a failure and keeps the session when the device cannot close it", () async {
      final service = await aService(session: _aSession);
      crashlytics.failure = StateError("a failure");

      final isDone = await service.setCrashDebugConfig(null);
      crashlytics.failure = null;
      loggerManager.w("a message");
      await pumpEventQueue();

      expect(isDone, isFalse);
      expect(crashlytics.logs.single, endsWith("a message"));
    });

    test("keeps the logs of the level of the session which takes over", () async {
      final service = await aService(
        session: const FirebaseCrashDebugConfig(identifier: "anId", level: LogsLevel.error),
      );

      await service.setCrashDebugConfig(
        const FirebaseCrashDebugConfig(identifier: "anId", level: LogsLevel.info),
      );
      loggerManager.i("a message");
      await pumpEventQueue();

      expect(crashlytics.logs.single, endsWith("a message"));
    });
  });
}
