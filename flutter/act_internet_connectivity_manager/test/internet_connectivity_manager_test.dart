// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeGlobalManager globalManager;
  late FakeLogger logger;

  setUp(() {
    logger = FakeLogger();
    globalManager = FakeGlobalManager.install(logger: logger);
  });

  tearDown(() async {
    FakeAssets.stop();
    await globalManager.reset();
  });

  /// Builds the manager of an application which tests [host], and initializes it.
  Future<InternetConnectivityManager> aManager({String host = reachableHost}) async {
    final config = await FakeInternetConfig.build(host: host);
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

    test("logs the failure of the lookup of the server and says there is no connection", () async {
      final manager = await aManager(host: unreachableHost);

      expect(manager.hasConnection, isFalse);
      expect(
        logger.records.where((record) => "${record.message}".contains("tried to test internet")),
        isNotEmpty,
      );
    });

    test("logs the error of the connectivity stream and goes on", () async {
      final platform = _FakeConnectivityPlatform();
      addTearDown(platform.changes.close);
      ConnectivityPlatform.instance = platform;
      final manager = await aManager();
      final recordsBefore = logger.records.length;

      platform.changes.addError(Exception("the plugin failed"));
      await pumpEventQueue();

      expect(logger.records.length, recordsBefore + 1);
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
  });
}
