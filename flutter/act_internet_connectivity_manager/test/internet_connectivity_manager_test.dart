// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_foundation/act_foundation.dart';
import 'package:act_internet_connectivity_manager/act_internet_connectivity_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:connectivity_plus_platform_interface/connectivity_plus_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'fakes/fake_internet_config.dart';

/// The platform side of the connectivity plugin, which tells what the test pushes.
class _FakeConnectivityPlatform extends ConnectivityPlatform with MockPlatformInterfaceMixin {
  /// The stream the changes of the connectivity are pushed on.
  final StreamController<List<ConnectivityResult>> changes;

  /// The changes pushed on [changes].
  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged => changes.stream;

  /// Creates the fake, with a stream nobody listens to yet.
  _FakeConnectivityPlatform() : changes = StreamController<List<ConnectivityResult>>.broadcast();

  /// Always tells that the device is connected to a wifi.
  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => [ConnectivityResult.wifi];
}

/// A manager which tells the time it waits for the server, as it reads it from the configuration.
class _TimeoutProbe extends InternetConnectivityManager {
  /// The time the manager waits for the answer of the server.
  Future<Duration> get requestTimeout => getRequestTimeout();

  /// Creates the probe, which reads the configuration [configGetter] returns.
  _TimeoutProbe({required super.configGetter});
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

  late FakeGlobalManager globalManager;

  setUp(() {
    globalManager = FakeGlobalManager.install();
    // The manager logs the debug messages too, which the logger of the application skips by default
    (LoggerManager.getSafeLogger() as LogsHelper).externalLogger.minLevel = LogsLevel.all;
  });

  tearDown(() async {
    FakeAssets.stop();
    await globalManager.reset();
  });

  /// Builds the manager of an application which tests [host], and initializes it.
  ///
  /// [extra] is added to the configuration of the application.
  Future<InternetConnectivityManager> aManager({
    String host = reachableHost,
    String extra = "",
  }) async {
    final config = await FakeInternetConfig.build(host: host, extra: extra);
    addTearDown(config.disposeLifeCycle);
    globalManager.managers.registerSingleton<FakeInternetConfig>(config);

    final manager = InternetConnectivityManager(configGetter: () => config);
    await manager.initLifeCycle();
    addTearDown(manager.disposeLifeCycle);

    return manager;
  }

  group("InternetConnectivityBuilder", () {
    test("depends on the logger manager and on the configuration", () {
      expect(InternetConnectivityBuilder<FakeInternetConfig>().dependsOn(), [
        LoggerManager,
        FakeInternetConfig,
      ]);
    });
  });

  group("InternetConnectivityManager", () {
    test("assumes there is a connection before it has tested one", () {
      final manager = InternetConnectivityManager(configGetter: FakeInternetConfig.new);

      expect(manager.hasConnection, isTrue);
    });

    test("says there is a connection when the server answers", () async {
      final manager = await aManager();

      expect(manager.hasConnection, isTrue);
    });

    test("says there is none when the server does not answer", () async {
      final manager = await aManager(host: unreachableHost);

      expect(manager.hasConnection, isFalse);
    });

    test("waits for the server the time the configuration gives", () async {
      final config = await FakeInternetConfig.build(extra: "  requestTimeoutInS: 3\n");
      addTearDown(config.disposeLifeCycle);

      final manager = _TimeoutProbe(configGetter: () => config);

      final requestTimeout = await manager.requestTimeout;
      expect(requestTimeout, const Duration(seconds: 3));
    });

    test("logs the failure of the lookup of the server and says there is no connection", () async {
      late InternetConnectivityManager manager;

      final lines = await _consoleLines(() async {
        manager = await aManager(host: unreachableHost);
      });

      expect(manager.hasConnection, isFalse);
      expect(lines.where((line) => line.contains("tried to test internet")), isNotEmpty);
    });

    test("logs under the category of the manager", () async {
      final lines = await _consoleLines(() async {
        await aManager(host: unreachableHost);
      });

      expect(lines, isNotEmpty);
      expect(lines, everyElement(contains("[internet]")));
    });

    test("logs the error of the connectivity stream and goes on", () async {
      final platform = _FakeConnectivityPlatform();
      addTearDown(platform.changes.close);
      ConnectivityPlatform.instance = platform;
      late InternetConnectivityManager manager;

      // The manager listens to the stream in the zone which captures the console
      final lines = await _consoleLines(() async {
        manager = await aManager();
        platform.changes.addError(Exception("the plugin failed"));
        await pumpEventQueue();
      });

      expect(lines, hasLength(1));
      expect(manager.hasConnection, isTrue);
    });

    test("pushes the loss of the connection on its stream", () async {
      final config = await FakeInternetConfig.build(host: unreachableHost);
      addTearDown(config.disposeLifeCycle);
      final manager = InternetConnectivityManager(configGetter: () => config);
      addTearDown(manager.disposeLifeCycle);
      final lost = expectLater(manager.hasInternetStream, emits(isFalse));

      await manager.initLifeCycle();

      await lost;
    });

    test("pushes nothing when the connection is the one it already knew about", () async {
      final config = await FakeInternetConfig.build();
      addTearDown(config.disposeLifeCycle);
      final manager = InternetConnectivityManager(configGetter: () => config);
      addTearDown(manager.disposeLifeCycle);
      final pushed = <bool>[];
      manager.hasInternetStream.listen(pushed.add);

      await manager.initLifeCycle();
      await pumpEventQueue();

      expect(pushed, isEmpty);
    });
  });

  group("InternetConnectivityManager.hasInternetStream", () {
    test("tells each connection state once, and the getter follows", () async {
      final platform = _FakeConnectivityPlatform();
      addTearDown(platform.changes.close);
      ConnectivityPlatform.instance = platform;
      final manager = await aManager();
      final pushed = <bool>[];
      manager.hasInternetStream.listen(pushed.add);

      platform.changes
        ..add([ConnectivityResult.none])
        ..add([ConnectivityResult.none]);
      await pumpEventQueue();

      expect(pushed, [false]);
      expect(manager.hasConnection, isFalse);

      final back = manager.hasInternetStream.first;
      platform.changes.add([ConnectivityResult.wifi]);
      await back;

      expect(pushed, [false, true]);
      expect(manager.hasConnection, isTrue);
    });
  });

  group("InternetConnectivityManager.disposeLifeCycle", () {
    test("closes the stream the application listens to", () async {
      final config = await FakeInternetConfig.build();
      addTearDown(config.disposeLifeCycle);
      final manager = InternetConnectivityManager(configGetter: () => config);
      await manager.initLifeCycle();
      final done = expectLater(manager.hasInternetStream, emitsDone);

      await manager.disposeLifeCycle();

      await done;
    });

    test("stops listening to the connectivity changes", () async {
      final platform = _FakeConnectivityPlatform();
      addTearDown(platform.changes.close);
      ConnectivityPlatform.instance = platform;
      final manager = await aManager();
      expect(platform.changes.hasListener, isTrue);

      await manager.disposeLifeCycle();

      expect(platform.changes.hasListener, isFalse);
    });
  });
}
