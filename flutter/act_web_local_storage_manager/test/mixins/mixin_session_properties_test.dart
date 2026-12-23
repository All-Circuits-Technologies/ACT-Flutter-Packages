@TestOn('browser')
// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1
library;

import 'dart:async';

import 'package:act_local_storage_manager/act_local_storage_manager.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:act_web_local_storage_manager/act_web_local_storage_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// The properties of an application which keeps some of them in the cookies of the session.
class _Properties extends AbstractPropertiesManager with MixinSessionProperties {
  /// The value the application keeps for as long as the session lasts.
  final CookieSessionItem<String> aSessionValue;

  /// The value the application keeps from one session to the next.
  final SharedPreferencesItem<String> aStoredValue;

  /// Class constructor
  _Properties()
    : aSessionValue = const CookieSessionItem<String>("aSessionValue"),
      aStoredValue = const SharedPreferencesItem<String>("aStoredValue");
}

/// Runs [body] and returns what it returned, with the lines it wrote to the console.
Future<(T, List<String>)> _withConsoleLines<T>(Future<T> Function() body) async {
  final lines = <String>[];

  final result = await runZoned(
    body,
    zoneSpecification: ZoneSpecification(print: (self, parent, zone, line) => lines.add(line)),
  );

  return (result, lines);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() => SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty());

  late _Properties properties;

  setUp(() async {
    FakeGlobalManager.install();
    properties = _Properties();
    await properties.initLifeCycle();
  });

  group("MixinSessionProperties.initLifeCycle", () {
    test("opens the cookies of the session to the application", () async {
      await properties.aSessionValue.store("a value");

      final loadResult = await properties.aSessionValue.load();
      expect(loadResult.value, "a value");
    });
  });

  group("MixinSessionProperties.deleteAll", () {
    test("clears what the application keeps from one session to the next", () async {
      await properties.aStoredValue.store("a value");

      final isDeleted = await properties.deleteAll();

      expect(isDeleted, isTrue);
      final loadResult = await properties.aStoredValue.load();
      expect(loadResult.value, isNull);
    });

    test("keeps the cookies of the page, which are not all its own", () async {
      await properties.aSessionValue.store("a value");

      final (_, lines) = await _withConsoleLines(properties.deleteAll);

      final loadResult = await properties.aSessionValue.load();
      expect(loadResult.value, "a value");
      expect(lines.where((line) => line.contains("[error]")), hasLength(1));
    });
  });
}
