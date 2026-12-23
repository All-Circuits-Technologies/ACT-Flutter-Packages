// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_config_manager/act_config_manager.dart';
import 'package:act_local_storage_manager/act_local_storage_manager.dart';
import 'package:act_local_storage_manager/src/constants/storage_constants.dart'
    as storage_constants;
import 'package:act_local_storage_manager/src/services/properties_singleton.dart';
import 'package:act_local_storage_manager/src/services/secrets_singleton.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_secure_storage/test/test_flutter_secure_storage_platform.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

/// The folder the configuration of the application is read from.
const _configPath = "assets/config/";

/// The builder of the properties of the application under test.
class _PropertiesBuilder extends AbstractPropertiesBuilder<_PropertiesManager> {
  /// Class constructor
  const _PropertiesBuilder() : super(_PropertiesManager.new);
}

/// The properties of the application under test.
class _PropertiesManager extends AbstractPropertiesManager;

/// The configuration of the application under test.
class _ConfigManager extends AbstractConfigManager with MixinStoresConf {
  /// Class constructor
  _ConfigManager({required super.logger});
}

/// The builder of the secrets of the application under test.
class _SecretsBuilder
    extends AbstractSecretsBuilder<_PropertiesManager, _ConfigManager, _SecretsManager> {
  /// Class constructor
  const _SecretsBuilder(super.factory);
}

/// The secrets of the application under test.
class _SecretsManager extends AbstractSecretsManager {
  /// Class constructor
  const _SecretsManager({required super.propertiesGetter, required super.confGetter});
}

/// The in memory preferences, which refuse to read or to write on demand
///
/// The singleton keeps the platform it found when it was created, so the test cannot replace it:
/// it makes it fail instead.
base class _FailingPrefsPlatform extends InMemorySharedPreferencesAsync {
  /// When true, the booleans cannot be written
  bool isFailing;

  /// When true, the booleans cannot be read
  bool isReadFailing;

  /// Creates the platform, with no preference and which does not fail
  _FailingPrefsPlatform() : isFailing = false, isReadFailing = false, super.empty();

  /// Fails when [isReadFailing] is true, reads the boolean otherwise
  @override
  Future<bool?> getBool(String key, SharedPreferencesOptions options) {
    if (isReadFailing) {
      throw PlatformException(code: "failure");
    }

    return super.getBool(key, options);
  }

  /// Fails when [isFailing] is true, writes the boolean otherwise
  @override
  Future<bool> setBool(String key, bool value, SharedPreferencesOptions options) {
    if (isFailing) {
      throw PlatformException(code: "failure");
    }

    return super.setBool(key, value, options);
  }
}

/// The secure storage of a device where it cannot be reached, as on Linux without a keyring
class _UnreachableSecureStoragePlatform extends TestFlutterSecureStoragePlatform {
  /// The exception every access throws
  final Exception exception;

  /// Creates the platform, which throws [exception] at each access
  _UnreachableSecureStoragePlatform({required this.exception}) : super({});

  /// Always fails
  @override
  Future<void> delete({required String key, required Map<String, String> options}) async =>
      throw exception;

  /// Always fails
  @override
  Future<void> deleteAll({required Map<String, String> options}) async => throw exception;

  /// Always fails
  @override
  Future<String?> read({required String key, required Map<String, String> options}) async =>
      throw exception;

  /// Always fails
  @override
  Future<void> write({
    required String key,
    required String value,
    required Map<String, String> options,
  }) async => throw exception;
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

  late _FailingPrefsPlatform platform;
  setUpAll(() {
    platform = _FailingPrefsPlatform();
    SharedPreferencesAsyncPlatform.instance = platform;
  });

  setUp(() async {
    platform
      ..isFailing = false
      ..isReadFailing = false;
    FakeGlobalManager.install();
    FlutterSecureStorage.setMockInitialValues({});
    await PropertiesSingleton.createInstance().deleteAll();
    SecretsSingleton.createInstance();
  });

  tearDown(FakeAssets.stop);

  /// Builds the configuration of the application, with the value the test decides.
  Future<_ConfigManager> aConfig({required bool cleanWhenReInstall}) async {
    FakeAssets.serve({
      "${_configPath}default.yaml":
          "stores:\n  secrets:\n    cleanWhenReInstall: $cleanWhenReInstall",
    });
    final config = _ConfigManager(logger: const SilentLogger());
    await config.initLifeCycle();
    addTearDown(config.disposeLifeCycle);

    return config;
  }

  group("AbstractPropertiesBuilder", () {
    test("depends on the logger manager", () {
      expect(const _PropertiesBuilder().dependsOn(), [LoggerManager]);
    });
  });

  group("AbstractPropertiesManager", () {
    test("says the application is starting for the first time", () async {
      final manager = _PropertiesManager();

      await manager.initLifeCycle();

      expect(manager.isFirstStart, isTrue);
    });

    test("says the application has already been started the next time", () async {
      await _PropertiesManager().initLifeCycle();

      final manager = _PropertiesManager();
      await manager.initLifeCycle();

      expect(manager.isFirstStart, isFalse);
    });

    test("says it is the first start again once the properties are gone", () async {
      final manager = _PropertiesManager();
      await manager.initLifeCycle();

      final isDeleted = await manager.deleteAll();
      final reinstalled = _PropertiesManager();
      await reinstalled.initLifeCycle();

      expect(isDeleted, isTrue);
      expect(reinstalled.isFirstStart, isTrue);
    });

    test("does not say it is the first start when it cannot be read", () async {
      platform.isReadFailing = true;

      final manager = _PropertiesManager();
      await manager.initLifeCycle();

      expect(manager.isFirstStart, isFalse);
    });

    test("says it is the first start once it can be read again", () async {
      platform.isReadFailing = true;
      await _PropertiesManager().initLifeCycle();
      platform.isReadFailing = false;

      final manager = _PropertiesManager();
      await manager.initLifeCycle();

      expect(manager.isFirstStart, isTrue);
    });

    test("warns when the first start cannot be stored", () async {
      platform.isFailing = true;

      final manager = _PropertiesManager();
      final (_, lines) = await _withConsoleLines(manager.initLifeCycle);

      expect(manager.isFirstStart, isTrue);
      final warnings = lines.where((line) => line.contains("[warn]"));
      expect(warnings, hasLength(1));
      expect(warnings.single, contains("[propertiesManager]"));
    });

    test("does not warn when the first start is stored", () async {
      final (_, lines) = await _withConsoleLines(_PropertiesManager().initLifeCycle);

      expect(lines.where((line) => line.contains("[warn]")), isEmpty);
    });

    test("makes the properties reachable by the items", () async {
      await _PropertiesManager().initLifeCycle();

      expect(PropertiesSingleton.instance, isNotNull);
    });
  });

  group("AbstractSecretsBuilder", () {
    test("depends on the logger, on the properties and on the configuration", () {
      expect(const _SecretsBuilder(_secretsFactory).dependsOn(), [
        LoggerManager,
        _PropertiesManager,
        _ConfigManager,
      ]);
    });
  });

  group("AbstractSecretsManager", () {
    test("forgets the secrets of a previous install on the first start", () async {
      final properties = _PropertiesManager();
      await properties.initLifeCycle();
      final config = await aConfig(cleanWhenReInstall: true);
      await const SecretItem<String>("aKey").store("a value");

      await _SecretsManager(
        propertiesGetter: () => properties,
        confGetter: () => config,
      ).initLifeCycle();

      final loadResult = await const SecretItem<String>("aKey").load();
      expect(loadResult.value, isNull);
    });

    test("keeps the secrets when the application has already been started", () async {
      await _PropertiesManager().initLifeCycle();
      final properties = _PropertiesManager();
      await properties.initLifeCycle();
      final config = await aConfig(cleanWhenReInstall: true);
      await const SecretItem<String>("aKey").store("a value");

      await _SecretsManager(
        propertiesGetter: () => properties,
        confGetter: () => config,
      ).initLifeCycle();

      final loadResult = await const SecretItem<String>("aKey").load();
      expect(loadResult.value, "a value");
    });

    test("keeps the secrets when the first start cannot be read", () async {
      platform.isReadFailing = true;
      final properties = _PropertiesManager();
      await properties.initLifeCycle();
      final config = await aConfig(cleanWhenReInstall: true);
      await const SecretItem<String>("aKey").store("a value");

      await _SecretsManager(
        propertiesGetter: () => properties,
        confGetter: () => config,
      ).initLifeCycle();

      final loadResult = await const SecretItem<String>("aKey").load();
      expect(loadResult.value, "a value");
    });

    test("keeps the secrets when the configuration asks it to", () async {
      final properties = _PropertiesManager();
      await properties.initLifeCycle();
      final config = await aConfig(cleanWhenReInstall: false);
      await const SecretItem<String>("aKey").store("a value");

      await _SecretsManager(
        propertiesGetter: () => properties,
        confGetter: () => config,
      ).initLifeCycle();

      final loadResult = await const SecretItem<String>("aKey").load();
      expect(loadResult.value, "a value");
    });

    test("forgets every secret when it is asked to", () async {
      final properties = _PropertiesManager();
      await properties.initLifeCycle();
      final config = await aConfig(cleanWhenReInstall: false);
      final manager = _SecretsManager(propertiesGetter: () => properties, confGetter: () => config);
      await manager.initLifeCycle();
      await const SecretItem<String>("aKey").store("a value");

      final isDeleted = await manager.deleteAll();

      expect(isDeleted, isTrue);
      final loadResult = await const SecretItem<String>("aKey").load();
      expect(loadResult.value, isNull);
    });
  });

  group("AbstractSecretsManager without a reachable secure storage", () {
    // On Linux, the plugin may give an error message which is not valid UTF-8: decoding it throws a
    // FormatException instead of the PlatformException
    final exceptions = <Exception>[
      PlatformException(code: "failure"),
      const FormatException("Unexpected extension byte"),
    ];

    for (final exception in exceptions) {
      /// Initializes the secrets manager on a first start, with a storage throwing [exception].
      Future<void> initOnFirstStart() async {
        final properties = _PropertiesManager();
        await properties.initLifeCycle();
        final config = await aConfig(cleanWhenReInstall: true);
        FlutterSecureStoragePlatform.instance = _UnreachableSecureStoragePlatform(
          exception: exception,
        );

        await _SecretsManager(
          propertiesGetter: () => properties,
          confGetter: () => config,
        ).initLifeCycle();
      }

      test("starts and logs the error of a ${exception.runtimeType}", () async {
        final (_, lines) = await _withConsoleLines(initOnFirstStart);

        final errors = lines.where((line) => line.contains("[error]"));
        expect(errors, hasLength(1));
        expect(errors.single, contains("[secrets]"));
      });

      test("tells that the accesses fail with a ${exception.runtimeType}", () async {
        await initOnFirstStart();
        const item = SecretItem<String>("aKey");

        final loadResult = await item.load();
        final isStored = await item.store("a value");
        final isDeleted = await item.delete();

        expect(loadResult.isError, isTrue);
        expect(isStored, isFalse);
        expect(isDeleted, isFalse);
      });
    }
  });

  group("AbstractSecretsManager cleanup of a previous install", () {
    const item = SecretItem<String>("aKey");

    /// Starts the application, with a secure storage which answers or not.
    Future<void> start(_ConfigManager config, {required bool isReachable}) async {
      final properties = _PropertiesManager();
      await properties.initLifeCycle();
      final reachablePlatform = FlutterSecureStoragePlatform.instance;
      if (!isReachable) {
        FlutterSecureStoragePlatform.instance = _UnreachableSecureStoragePlatform(
          exception: PlatformException(code: "failure"),
        );
      }

      await _SecretsManager(
        propertiesGetter: () => properties,
        confGetter: () => config,
      ).initLifeCycle();

      FlutterSecureStoragePlatform.instance = reachablePlatform;
    }

    test("is tried again at the next start when it failed", () async {
      final config = await aConfig(cleanWhenReInstall: true);
      await item.store("a value");
      await start(config, isReachable: false);

      await start(config, isReachable: true);

      final loadResult = await item.load();
      expect(loadResult.value, isNull);
    });

    test("is tried again until it succeeds", () async {
      final config = await aConfig(cleanWhenReInstall: true);
      await item.store("a value");
      await start(config, isReachable: false);
      await start(config, isReachable: false);

      await start(config, isReachable: true);

      final loadResult = await item.load();
      expect(loadResult.value, isNull);
    });

    test("is not tried again once it has succeeded", () async {
      final config = await aConfig(cleanWhenReInstall: true);
      await start(config, isReachable: false);
      await start(config, isReachable: true);
      await item.store("a value");

      await start(config, isReachable: true);

      final loadResult = await item.load();
      expect(loadResult.value, "a value");
    });

    test("is not tried again when what is pending cannot be read", () async {
      final config = await aConfig(cleanWhenReInstall: true);
      await start(config, isReachable: false);
      await item.store("a value");
      platform.isReadFailing = true;

      await start(config, isReachable: true);

      final loadResult = await item.load();
      expect(loadResult.value, "a value");
    });

    test("is not tried again when the configuration asks to keep the secrets", () async {
      final config = await aConfig(cleanWhenReInstall: false);
      await const SharedPreferencesItem<bool>("secretsCleanupPending").store(true);
      await item.store("a value");

      await start(config, isReachable: true);

      final loadResult = await item.load();
      expect(loadResult.value, "a value");
    });
  });

  group("MixinStoresConf", () {
    test("reads whether the secrets are cleaned from the configuration", () async {
      final config = await aConfig(cleanWhenReInstall: false);

      expect(config.cleanSecretStorageWhenReinstall.load(), isFalse);
    });

    test("cleans the secrets when the configuration says nothing", () async {
      FakeAssets.serve({"${_configPath}default.yaml": "logs:\n  level: warning"});
      final config = _ConfigManager(logger: const SilentLogger());
      await config.initLifeCycle();
      addTearDown(config.disposeLifeCycle);

      expect(
        config.cleanSecretStorageWhenReinstall.load(),
        storage_constants.defaultCleanSecretStorageWhenReinstallValue,
      );
    });
  });
}

/// Builds the secrets of the application, for the test which only reads the dependencies.
_SecretsManager _secretsFactory() => _SecretsManager(
  propertiesGetter: _PropertiesManager.new,
  confGetter: () => _ConfigManager(logger: const SilentLogger()),
);
