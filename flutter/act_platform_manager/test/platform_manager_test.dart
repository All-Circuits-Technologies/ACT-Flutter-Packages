// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_dart_test_utility/act_dart_test_utility.dart';
import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_platform_manager/act_platform_manager.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A platform manager of an Android or iOS device, whatever the platform the tests run on.
class _MobilePlatformManager extends PlatformManager {
  /// Whether the device is an Android one
  @override
  final bool isAndroid;

  /// Whether the device is an iOS one
  @override
  final bool isIos;

  /// Creates the manager of an Android device when [isAndroid] is true, of an iOS one otherwise
  _MobilePlatformManager({required this.isAndroid}) : isIos = !isAndroid;
}

/// Runs [body] and returns the lines it wrote to the console.
Future<List<String>> _consoleLines(Future<void> Function() body) async {
  final lines = <String>[];

  await runZoned(
    body,
    zoneSpecification: ZoneSpecification(print: (self, parent, zone, line) => lines.add(line)),
  );

  return lines;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group("PlatformManager", () {
    test("is a manager with a life cycle", () {
      expect(PlatformManager(), isA<AbsWithLifeCycle>());
    });

    test("reports the same platform as the platform singleton", () {
      final manager = PlatformManager();
      final platform = ActPlatform.instance;

      expect(manager.isAndroid, platform.isAndroid);
      expect(manager.isIos, platform.isIos);
      expect(manager.isFuchsia, platform.isFuchsia);
      expect(manager.isLinux, platform.isLinux);
      expect(manager.isMacOS, platform.isMacOS);
      expect(manager.isWindows, platform.isWindows);
      expect(manager.isWeb, platform.isWeb);
    });

    test("returns the environment of the platform", () {
      expect(PlatformManager().environment, ActPlatform.instance.environment);
    });
  });

  group("PlatformManager.isMobile", () {
    test("gathers the two mobile platforms", () {
      final manager = PlatformManager();

      expect(manager.isMobile, manager.isAndroid || manager.isIos);
    });

    test("is false on a desktop platform", () {
      final manager = PlatformManager();

      expect(manager.isDesktop && manager.isMobile, isFalse);
    });
  });

  group("PlatformManager.isDesktop", () {
    test("gathers the three desktop platforms", () {
      final manager = PlatformManager();

      expect(manager.isDesktop, manager.isLinux || manager.isMacOS || manager.isWindows);
    });
  });

  group("PlatformManager.version", () {
    test("is unknown before the initialisation", () {
      expect(PlatformManager().version, isNull);
    });

    test("stays unknown on a platform which has no SDK version to read", () async {
      final globalManager = FakeGlobalManager.install();
      addTearDown(globalManager.reset);
      final manager = PlatformManager();

      if (manager.isMobile) {
        // The version is read from a native plugin, which is out of reach here.
        return;
      }

      await manager.initLifeCycle();

      expect(manager.version, isNull);
    });
  });

  group("PlatformManager.initLifeCycle", () {
    const channel = MethodChannel("dev.fluttercommunity.plus/device_info");

    late FakeGlobalManager globalManager;

    setUp(() {
      globalManager = FakeGlobalManager.install();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (call) async => throw PlatformException(code: "failed"),
      );
    });

    tearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      );
      await globalManager.reset();
    });

    test("logs the error and keeps no version when the Android device can't be read", () async {
      final manager = _MobilePlatformManager(isAndroid: true);

      final lines = await _consoleLines(manager.initLifeCycle);

      expect(manager.version, isNull);
      expect(lines, hasLength(1));
    });

    test("logs the error and keeps no version when the iOS device can't be read", () async {
      final manager = _MobilePlatformManager(isAndroid: false);

      final lines = await _consoleLines(manager.initLifeCycle);

      expect(manager.version, isNull);
      expect(lines, hasLength(1));
    });

    test("logs the error under its own category", () async {
      final manager = _MobilePlatformManager(isAndroid: true);

      final lines = await _consoleLines(manager.initLifeCycle);

      expect(lines.single, allOf(contains("[error]"), contains("[platform]")));
    });
  });

  group("PlatformBuilder", () {
    test("depends on the logger manager", () {
      expect(const PlatformBuilder().dependsOn(), [LoggerManager]);
    });

    test("builds a platform manager", () {
      expect(const PlatformBuilder().factory(), isA<PlatformManager>());
    });

    test("builds a new manager at every call", () {
      const builder = PlatformBuilder();

      expect(builder.factory(), isNot(same(builder.factory())));
    });
  });
}
