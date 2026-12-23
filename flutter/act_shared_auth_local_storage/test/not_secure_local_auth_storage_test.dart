// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_shared_auth/act_shared_auth.dart';
import 'package:act_shared_auth_local_storage/act_shared_auth_local_storage.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'fakes/fake_auth_storage_app.dart';

/// The tokens of a user who is signed in.
final _tokens = AuthTokens(
  accessToken: AuthToken(raw: "a token", expiration: DateTime.utc(2026, 8, 3)),
  refreshToken: const AuthToken(raw: "a refresh token"),
  idToken: "an id token",
);

/// The in memory preferences, whose writes fail on demand
///
/// The properties keep the platform they found when they were first created, so a test cannot
/// replace it: it makes it fail instead.
base class _FailingPrefsPlatform extends InMemorySharedPreferencesAsync {
  /// When true, the writes of a string fail
  bool isFailing;

  /// Creates the platform, with no preference and which does not fail
  _FailingPrefsPlatform() : isFailing = false, super.empty();

  /// Fails when [isFailing] is true, writes the string otherwise
  @override
  Future<bool> setString(String key, String value, SharedPreferencesOptions options) {
    if (isFailing) {
      throw PlatformException(code: "failure");
    }

    return super.setString(key, value, options);
  }

  /// Fails when [isFailing] is true, clears the preferences otherwise
  @override
  Future<bool> clear(ClearPreferencesParameters parameters, SharedPreferencesOptions options) {
    if (isFailing) {
      throw PlatformException(code: "failure");
    }

    return super.clear(parameters, options);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final prefs = _FailingPrefsPlatform();

  setUpAll(() => SharedPreferencesAsyncPlatform.instance = prefs);

  late FakeGlobalManager globalManager;
  late FakeAuthProperties properties;

  setUp(() => globalManager = FakeGlobalManager.install());

  tearDown(() async {
    prefs.isFailing = false;
    await globalManager.reset();
  });

  /// The storage of the tokens of an application which keeps them in clear text.
  Future<NotSecureLocalAuthStorage<FakeAuthProperties>> aStorage() async {
    properties = FakeAuthProperties();
    await properties.initLifeCycle();
    await properties.deleteAll();

    globalManager.managers.registerSingleton<FakeAuthProperties>(properties);

    return NotSecureLocalAuthStorage<FakeAuthProperties>();
  }

  group("NotSecureLocalAuthStorage", () {
    test("keeps no credentials, whatever the application asks for", () async {
      final storage = await aStorage();

      final isSupported = await storage.isUserIdsStorageSupported();
      expect(isSupported, isFalse);
    });
  });

  group("NotSecureLocalAuthStorage.storeTokens", () {
    test("keeps the tokens of the user between two runs", () async {
      final storage = await aStorage();

      final isStored = await storage.storeTokens(tokens: _tokens);
      expect(isStored, isTrue);
      final loadedTokens = await storage.loadTokens();
      expect(loadedTokens, _tokens);
    });

    test("keeps the tokens among the properties of the application", () async {
      final storage = await aStorage();

      await storage.storeTokens(tokens: _tokens);

      final storedTokens = await properties.authTokens.load();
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

    test("fails when the preferences can't keep the tokens", () async {
      final storage = await aStorage();
      prefs.isFailing = true;

      final isStored = await storage.storeTokens(tokens: _tokens);
      expect(isStored, isFalse);
    });
  });

  group("NotSecureLocalAuthStorage.loadTokens", () {
    test("reads nothing for a user who was never signed in", () async {
      final storage = await aStorage();

      final loadedTokens = await storage.loadTokens();
      expect(loadedTokens, isNull);
    });
  });

  group("NotSecureLocalAuthStorage.clearTokens", () {
    test("forgets the tokens of the user", () async {
      final storage = await aStorage();
      await storage.storeTokens(tokens: _tokens);

      final areCleared = await storage.clearTokens();
      expect(areCleared, isTrue);
      final loadedTokens = await storage.loadTokens();
      expect(loadedTokens, isNull);
    });

    test("fails when the preferences can't forget the tokens", () async {
      final storage = await aStorage();
      prefs.isFailing = true;

      final areCleared = await storage.clearTokens();
      expect(areCleared, isFalse);
    });
  });
}
