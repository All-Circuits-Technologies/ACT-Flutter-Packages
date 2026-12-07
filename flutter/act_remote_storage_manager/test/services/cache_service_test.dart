// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:io';

import 'package:act_remote_storage_manager/act_remote_storage_manager.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes/fake_storage.dart';

/// Tests of the logs of the cache service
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

      expect(logs.records.single.categories, ["storage", "cache"]);
    });
  });
}
