// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_foundation/act_foundation.dart';
import 'package:act_shared_auth/act_shared_auth.dart';
import 'package:act_shared_auth_local_storage/act_shared_auth_local_storage.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_secure_storage/test/test_flutter_secure_storage_platform.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'fakes/fake_auth_storage_app.dart';

/// The tokens of a user who is signed in.
final _tokens = AuthTokens(
  accessToken: AuthToken(raw: "a token", expiration: DateTime.utc(2026, 8, 3)),
  refreshToken: const AuthToken(raw: "a refresh token"),
  idToken: "an id token",
);

/// The tokens the same user holds on the second identity provider of the application.
const _idpTokens = AuthTokens(accessToken: AuthToken(raw: "an idp token"));

/// The in memory secure storage, whose writes fail, as the keystore of a device can.
class _FailingWriteSecureStoragePlatform extends TestFlutterSecureStoragePlatform {
  /// Creates the platform, with no secret
  _FailingWriteSecureStoragePlatform() : super({});

  /// Always fails
  @override
  Future<void> write({
    required String key,
    required String value,
    required Map<String, String> options,
  }) async => throw PlatformException(code: "failure");
}

/// The in memory secure storage, whose deletions fail, as the keystore of a device can.
class _FailingDeleteSecureStoragePlatform extends TestFlutterSecureStoragePlatform {
  /// Creates the platform, with no secret
  _FailingDeleteSecureStoragePlatform() : super({});

  /// Always fails
  @override
  Future<void> delete({required String key, required Map<String, String> options}) async =>
      throw PlatformException(code: "failure");
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() => SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty());

  late FakeGlobalManager globalManager;
  late FakeAuthSecrets secrets;

  setUp(() async {
    globalManager = FakeGlobalManager.install();
    FlutterSecureStorage.setMockInitialValues({});
  });

  tearDown(() async {
    FakeAssets.stop();
    await globalManager.reset();
  });

  /// The storage of the tokens of an application which keeps them where the platform keeps its
  /// secrets.
  ///
  /// The user ids are only kept when [saveUserIds] says so, which is what the configuration of an
  /// application decides.
  Future<SecureLocalAuthStorage<FakeAuthConfig, FakeAuthSecrets>> aStorage({
    bool saveUserIds = true,
    MixinActLogger? parentLogger,
  }) async {
    FakeAssets.serve({
      "${configPath}default.yaml":
          "auth:\n  secrets:\n    localStorage:\n      saveUserIds: $saveUserIds",
    });

    final config = FakeAuthConfig();
    await config.initLifeCycle();
    addTearDown(config.disposeLifeCycle);

    final properties = FakeAuthProperties();
    await properties.initLifeCycle();

    secrets = FakeAuthSecrets(propertiesGetter: () => properties, confGetter: () => config);
    await secrets.initLifeCycle();

    globalManager.managers
      ..registerSingleton<FakeAuthConfig>(config)
      ..registerSingleton<FakeAuthSecrets>(secrets);

    return SecureLocalAuthStorage<FakeAuthConfig, FakeAuthSecrets>(parentLogger: parentLogger);
  }

  group("SecureLocalAuthStorage.storeTokens", () {
    test("keeps the tokens of the user between two runs", () async {
      final storage = await aStorage();

      final isStored = await storage.storeTokens(tokens: _tokens);
      expect(isStored, isTrue);
      final loadedTokens = await storage.loadTokens();
      expect(loadedTokens, _tokens);
    });

    test("keeps the tokens where the secrets of the application are kept", () async {
      final storage = await aStorage();

      await storage.storeTokens(tokens: _tokens);

      final storedTokens = await secrets.authTokens.load();
      expect(storedTokens.value, _tokens);
    });

    test("replaces the tokens which were kept", () async {
      final storage = await aStorage();
      await storage.storeTokens(tokens: _tokens);

      const newTokens = AuthTokens(accessToken: AuthToken(raw: "another token"));
      await storage.storeTokens(tokens: newTokens);

      final loadedTokens = await storage.loadTokens();
      expect(loadedTokens, newTokens);
    });

    test("fails when the keystore can't keep the tokens", () async {
      final storage = await aStorage();
      FlutterSecureStoragePlatform.instance = _FailingWriteSecureStoragePlatform();

      final isStored = await storage.storeTokens(tokens: _tokens);
      expect(isStored, isFalse);
    });
  });

  group("SecureLocalAuthStorage.loadTokens", () {
    test("reads nothing for a user who was never signed in", () async {
      final storage = await aStorage();

      final loadedTokens = await storage.loadTokens();
      expect(loadedTokens, isNull);
    });
  });

  group("SecureLocalAuthStorage.clearTokens", () {
    test("forgets the tokens of the user", () async {
      final storage = await aStorage();
      await storage.storeTokens(tokens: _tokens);

      final areCleared = await storage.clearTokens();
      expect(areCleared, isTrue);
      final loadedTokens = await storage.loadTokens();
      expect(loadedTokens, isNull);
    });

    test("fails when the keystore can't forget the tokens", () async {
      final storage = await aStorage();
      FlutterSecureStoragePlatform.instance = _FailingDeleteSecureStoragePlatform();

      final areCleared = await storage.clearTokens();
      expect(areCleared, isFalse);
    });
  });

  group("SecureLocalAuthStorage.tokensItem", () {
    test("keeps the tokens of two storages apart when each one has its own item", () async {
      final storage = await aStorage();
      final idpStorage = SecureLocalAuthStorage<FakeAuthConfig, FakeAuthSecrets>(
        tokensItem: secrets.idpTokens,
      );

      await storage.storeTokens(tokens: _tokens);
      await idpStorage.storeTokens(tokens: _idpTokens);

      final loadedTokens = await storage.loadTokens();
      expect(loadedTokens, _tokens);
      final loadedIdpTokens = await idpStorage.loadTokens();
      expect(loadedIdpTokens, _idpTokens);
    });

    test("forgets the tokens of the storage which is cleared and no other", () async {
      final storage = await aStorage();
      final idpStorage = SecureLocalAuthStorage<FakeAuthConfig, FakeAuthSecrets>(
        tokensItem: secrets.idpTokens,
      );
      await storage.storeTokens(tokens: _tokens);
      await idpStorage.storeTokens(tokens: _idpTokens);

      await storage.clearTokens();

      final loadedTokens = await storage.loadTokens();
      expect(loadedTokens, isNull);
      final loadedIdpTokens = await idpStorage.loadTokens();
      expect(loadedIdpTokens, _idpTokens);
    });
  });

  group("SecureLocalAuthStorage.isUserIdsStorageSupported", () {
    test("keeps the credentials of the user when the application allows it", () async {
      final storage = await aStorage();

      final isSupported = await storage.isUserIdsStorageSupported();
      expect(isSupported, isTrue);
    });

    test("keeps no credentials when the application does not allow it", () async {
      final storage = await aStorage(saveUserIds: false);

      final isSupported = await storage.isUserIdsStorageSupported();
      expect(isSupported, isFalse);
    });
  });

  group("SecureLocalAuthStorage.storeUserIds", () {
    test("keeps the credentials of the user between two runs", () async {
      final storage = await aStorage();

      final isStored = await storage.storeUserIds(username: "a user", password: "a password");
      expect(isStored, isTrue);
      final loadedUserIds = await storage.loadUserIds();
      expect(loadedUserIds, (username: "a user", password: "a password"));
    });

    test("refuses to keep the credentials the application does not allow it to", () async {
      final storage = await aStorage(saveUserIds: false);

      final isStored = await storage.storeUserIds(username: "a user", password: "a password");
      expect(isStored, isFalse);
      final storedUserIds = await secrets.authIds.load();
      expect(storedUserIds.value, isNull);
    });

    test("fails when the keystore can't keep the credentials", () async {
      final storage = await aStorage();
      FlutterSecureStoragePlatform.instance = _FailingWriteSecureStoragePlatform();

      final isStored = await storage.storeUserIds(username: "a user", password: "a password");
      expect(isStored, isFalse);
    });

    test("logs the refusal with a sub logger of the logger it is given", () async {
      final logger = FakeLogger(category: "auth");
      final storage = await aStorage(saveUserIds: false, parentLogger: logger);

      await storage.storeUserIds(username: "a user", password: "a password");

      expect(logger.records.single.categories, ["auth", "secureAuthStorage"]);
    });

    test("logs an error when the application does not allow keeping credentials", () async {
      final logger = FakeLogger();
      final storage = await aStorage(saveUserIds: false, parentLogger: logger);

      await storage.storeUserIds(username: "a user", password: "a password");

      expect(logger.recordsAtLevel(LogsLevel.error), hasLength(1));
    });
  });

  group("SecureLocalAuthStorage.loadUserIds", () {
    test("reads nothing for a user whose credentials were never kept", () async {
      final storage = await aStorage();

      final loadedUserIds = await storage.loadUserIds();
      expect(loadedUserIds, isNull);
    });

    test("reads nothing when the application does not allow keeping credentials", () async {
      final storage = await aStorage(saveUserIds: false);
      await secrets.authIds.store(const AuthUserIds(username: "a user", password: "a password"));

      final loadedUserIds = await storage.loadUserIds();
      expect(loadedUserIds, isNull);
    });

    test("logs the refusal with a sub logger of the logger it is given", () async {
      final logger = FakeLogger(category: "auth");
      final storage = await aStorage(saveUserIds: false, parentLogger: logger);

      await storage.loadUserIds();

      expect(logger.records.single.categories, ["auth", "secureAuthStorage"]);
    });

    test("logs an error when the application does not allow keeping credentials", () async {
      final logger = FakeLogger();
      final storage = await aStorage(saveUserIds: false, parentLogger: logger);

      await storage.loadUserIds();

      expect(logger.recordsAtLevel(LogsLevel.error), hasLength(1));
    });
  });

  group("SecureLocalAuthStorage.clearUserIds", () {
    test("forgets the credentials of the user", () async {
      final storage = await aStorage();
      await storage.storeUserIds(username: "a user", password: "a password");

      final areCleared = await storage.clearUserIds();
      expect(areCleared, isTrue);
      final loadedUserIds = await storage.loadUserIds();
      expect(loadedUserIds, isNull);
    });

    test("fails when the keystore can't forget the credentials", () async {
      final storage = await aStorage();
      FlutterSecureStoragePlatform.instance = _FailingDeleteSecureStoragePlatform();

      final areCleared = await storage.clearUserIds();
      expect(areCleared, isFalse);
    });

    test("leaves the credentials alone when the application does not allow keeping them", () async {
      final storage = await aStorage(saveUserIds: false);
      await secrets.authIds.store(const AuthUserIds(username: "a user", password: "a password"));

      final areCleared = await storage.clearUserIds();
      expect(areCleared, isFalse);
      final storedUserIds = await secrets.authIds.load();
      expect(storedUserIds.value, isNotNull);
    });

    test("logs the refusal with a sub logger of the logger it is given", () async {
      final logger = FakeLogger(category: "auth");
      final storage = await aStorage(saveUserIds: false, parentLogger: logger);

      await storage.clearUserIds();

      expect(logger.records.single.categories, ["auth", "secureAuthStorage"]);
    });

    test("logs an error when the application does not allow keeping credentials", () async {
      final logger = FakeLogger();
      final storage = await aStorage(saveUserIds: false, parentLogger: logger);

      await storage.clearUserIds();

      expect(logger.recordsAtLevel(LogsLevel.error), hasLength(1));
    });
  });
}
