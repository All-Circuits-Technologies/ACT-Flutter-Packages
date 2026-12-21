// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:io';

import 'package:act_remote_storage_manager/act_remote_storage_manager.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes/fake_storage.dart';

/// Tests of the logs and of the life cycle of the cache service
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory cacheFolder;
  late FakeExternalLogger logs;

  setUp(() async {
    FakeGlobalManager.install();
    logs = FakeExternalLogger();

    // The cache keeps its database in the folder the platform gives the application: a folder of
    // the test stands in for it.
    cacheFolder = await Directory.systemTemp.createTemp("cache_service_test");
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel("plugins.flutter.io/path_provider"),
      (call) async => cacheFolder.path,
    );
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel("plugins.flutter.io/path_provider"),
      null,
    );
    await cacheFolder.delete(recursive: true);
  });

  /// Waits until the cache manager has created its folder, which it does in the background from its
  /// construction: deleting [cacheFolder] in the meantime would make the creation fail.
  Future<void> waitForCacheFolder() async {
    while (!Directory("${cacheFolder.path}/aCache").existsSync()) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
  }

  /// Builds the cache service of a storage manager which logs with [logs] under "storage".
  CacheService aService() => CacheService(
    cacheConfig: const CacheStorageConfig(
      key: "aCache",
      stalePeriod: Duration(days: 1),
      maxNbOfCachedObjects: 10,
    ),
    storageService: FakeStorageService(),
    parentLogger: logs.buildHelper(category: "storage"),
  );

  group("CacheService logger", () {
    test("logs under a sub category of the logger of the storage manager", () async {
      final service = aService();
      addTearDown(service.disposeLifeCycle);

      await service.initLifeCycle();
      await waitForCacheFolder();

      expect(logs.records.single.categories, ["storage", "cache"]);
    });
  });

  group("CacheService.disposeLifeCycle", () {
    test("waits for the cache to be open before closing it", () async {
      final service = aService();
      await service.initLifeCycle();

      // Closing the cache while it opens makes the opening fail, out of reach of the caller
      await service.disposeLifeCycle();

      await waitForCacheFolder();
    });
  });
}
