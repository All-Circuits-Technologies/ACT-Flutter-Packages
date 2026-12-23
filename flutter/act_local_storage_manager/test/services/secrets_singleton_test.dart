// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_foundation/act_foundation.dart';
import 'package:act_local_storage_manager/act_local_storage_manager.dart';
import 'package:act_local_storage_manager/src/services/secrets_singleton.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_secure_storage/test/test_flutter_secure_storage_platform.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';

/// The in memory secure storage, which fails on demand, as the keystore of a device does
class _FailingSecureStoragePlatform extends TestFlutterSecureStoragePlatform {
  /// Creates the platform, with no secret
  _FailingSecureStoragePlatform() : super({});

  /// Always fails
  @override
  Future<void> delete({required String key, required Map<String, String> options}) async =>
      throw PlatformException(code: "failure");

  /// Always fails
  @override
  Future<void> deleteAll({required Map<String, String> options}) async =>
      throw PlatformException(code: "failure");

  /// Always fails
  @override
  Future<String?> read({required String key, required Map<String, String> options}) async =>
      throw PlatformException(code: "failure");

  /// Always fails
  @override
  Future<void> write({
    required String key,
    required String value,
    required Map<String, String> options,
  }) async => throw PlatformException(code: "failure");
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

  late SecretsSingleton secrets;
  setUp(() {
    FakeGlobalManager.install();
    FlutterSecureStorage.setMockInitialValues({});
    secrets = SecretsSingleton.createInstance();
  });

  /// Make the keystore fail from now on
  void failTheKeystore() {
    FlutterSecureStoragePlatform.instance = _FailingSecureStoragePlatform();
  }

  group("SecretsSingleton.createInstance", () {
    test("returns the same instance every time", () {
      expect(SecretsSingleton.createInstance(), same(secrets));
    });

    test("is the instance the items reach", () {
      expect(SecretsSingleton.instance, same(secrets));
    });
  });

  group("SecretsSingleton.store", () {
    test("keeps a boolean", () async {
      await secrets.store<bool>(key: "aKey", value: true);

      final loadResult = await secrets.load<bool>(key: "aKey");
      expect(loadResult.value, isTrue);
    });

    test("keeps an integer", () async {
      await secrets.store<int>(key: "aKey", value: 42);

      final loadResult = await secrets.load<int>(key: "aKey");
      expect(loadResult.value, 42);
    });

    test("keeps a double", () async {
      await secrets.store<double>(key: "aKey", value: 4.2);

      final loadResult = await secrets.load<double>(key: "aKey");
      expect(loadResult.value, 4.2);
    });

    test("keeps a string", () async {
      await secrets.store<String>(key: "aKey", value: "a value");

      final loadResult = await secrets.load<String>(key: "aKey");
      expect(loadResult.value, "a value");
    });

    test("returns true once the secret is kept", () async {
      final isStored = await secrets.store<String>(key: "aKey", value: "a value");
      expect(isStored, isTrue);
    });

    test("forgets the secret when it is given none", () async {
      await secrets.store<String>(key: "aKey", value: "a value");

      await secrets.store<String>(key: "aKey", value: null);

      final loadResult = await secrets.load<String>(key: "aKey");
      expect(loadResult.value, isNull);
    });

    test("replaces the secret which was kept under the same key", () async {
      await secrets.store<String>(key: "aKey", value: "a value");

      await secrets.store<String>(key: "aKey", value: "another value");

      final loadResult = await secrets.load<String>(key: "aKey");
      expect(loadResult.value, "another value");
    });

    test("returns false and logs the error when the keystore refuses the write", () async {
      failTheKeystore();

      final (stored, lines) = await _withConsoleLines(
        () => secrets.store<String>(key: "aKey", value: "a value"),
      );

      expect(stored, isFalse);
      expect(lines.single, allOf(contains("[error]"), contains("[secrets]")));
    });

    test("refuses a type it cannot keep", () async {
      expect(
        () => secrets.store<Duration>(key: "aKey", value: const Duration(seconds: 1)),
        throwsA(isA<ActUnsupportedTypeError<Duration>>()),
      );
    });
  });

  group("SecretsSingleton.load", () {
    test("succeeds with a null value for a key which was never stored", () async {
      final result = await secrets.load<String>(key: "aKey");

      expect(result.isSuccess, isTrue);
      expect(result.value, isNull);
    });

    test("fails when the secret cannot be read as the type asked for", () async {
      await secrets.store<String>(key: "aKey", value: "a value");

      final result = await secrets.load<int>(key: "aKey");

      expect(result.isError, isTrue);
      expect(result.value, isNull);
    });

    test("does not log the secret which cannot be read as the type asked for", () async {
      await secrets.store<String>(key: "aKey", value: "a value");

      final (_, lines) = await _withConsoleLines(() => secrets.load<int>(key: "aKey"));

      expect(lines.single, allOf(contains("aKey"), isNot(contains("a value"))));
    });

    test("fails and logs the error when the keystore refuses the read", () async {
      failTheKeystore();

      final (result, lines) = await _withConsoleLines(() => secrets.load<String>(key: "aKey"));

      expect(result.isError, isTrue);
      expect(lines.single, contains("[error]"));
    });
  });

  group("SecretsSingleton.delete", () {
    test("forgets the secret of the key given", () async {
      await secrets.store<String>(key: "aKey", value: "a value");

      await secrets.delete(key: "aKey");

      final loadResult = await secrets.load<String>(key: "aKey");
      expect(loadResult.value, isNull);
    });

    test("returns true once the secret is forgotten", () async {
      final isDeleted = await secrets.delete(key: "aKey");
      expect(isDeleted, isTrue);
    });

    test("returns false and logs the error when the keystore refuses the delete", () async {
      failTheKeystore();

      final (deleted, lines) = await _withConsoleLines(() => secrets.delete(key: "aKey"));

      expect(deleted, isFalse);
      expect(lines.single, contains("[error]"));
    });

    test("emits nothing when the secret could not be deleted", () async {
      final events = <StorageWriteEvent>[];
      secrets.eventStream.listen(events.add);
      failTheKeystore();

      await secrets.delete(key: "aKey");
      await pumpEventQueue();

      expect(events, isEmpty);
    });
  });

  group("SecretsSingleton.deleteIOSOptions", () {
    test("name no accessibility, so that the keychain deletes the secrets written with any", () {
      expect(SecretsSingleton.deleteIOSOptions.toMap(), isNot(contains("accessibility")));
    });
  });

  group("SecretsSingleton.deleteAll", () {
    test("logs the error and emits nothing when the keystore refuses to clear", () async {
      final events = <StorageWriteEvent>[];
      secrets.eventStream.listen(events.add);
      failTheKeystore();

      final (isDeleted, lines) = await _withConsoleLines(() async {
        final isDeleted = await secrets.deleteAll();
        await pumpEventQueue();

        return isDeleted;
      });

      expect(isDeleted, isFalse);
      expect(events, isEmpty);
      expect(lines.single, contains("[error]"));
    });

    test("forgets every secret which was kept", () async {
      await secrets.store<String>(key: "aKey", value: "a value");
      await secrets.store<int>(key: "anotherKey", value: 42);

      final isDeleted = await secrets.deleteAll();

      expect(isDeleted, isTrue);

      final stringLoadResult = await secrets.load<String>(key: "aKey");
      expect(stringLoadResult.value, isNull);
      final intLoadResult = await secrets.load<int>(key: "anotherKey");
      expect(intLoadResult.value, isNull);
    });
  });

  group("SecretsSingleton.eventStream", () {
    /// Collects the events the singleton emits from now on.
    List<StorageWriteEvent> listen() {
      final events = <StorageWriteEvent>[];
      secrets.eventStream.listen(events.add);
      return events;
    }

    test("emits the secret it stores, under its key, as it was given", () async {
      final events = listen();

      await secrets.store<bool>(key: "aKey", value: true, extra: true);
      await pumpEventQueue();

      expect(events, [const StorageValueEvent(key: "aKey", value: true)]);
    });

    test("emits a null value when the secret is deleted", () async {
      final events = listen();

      await secrets.delete(key: "aKey");
      await pumpEventQueue();

      expect(events, [const StorageValueEvent(key: "aKey", value: null)]);
    });

    test("emits that the storage is cleared", () async {
      final events = listen();

      await secrets.deleteAll();
      await pumpEventQueue();

      expect(events, [const StorageClearedEvent()]);
    });
  });
}
