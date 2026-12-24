// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_test_utility/act_dart_test_utility.dart';
// The manager builds its logs helper itself, on the external logger of the singleton
// ignore: implementation_imports
import 'package:act_logger_manager/src/services/logger_singleton.dart';
import 'package:test/test.dart';

import 'fake_websocket.dart';

/// Keep the logs the managers of the test write from now on, until the end of the test.
Future<FakeExternalLogger> keepLogs() async {
  final logs = FakeExternalLogger();
  final externalLogger = LoggerSingleton.instance.externalLogger;
  await externalLogger.addExternalLogger(FakeEvents.aThing, logs);
  addTearDown(() => externalLogger.removeExternalLogger(FakeEvents.aThing));

  return logs;
}
