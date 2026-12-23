// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_foundation/act_foundation.dart';
import 'package:act_local_storage_manager/act_local_storage_manager.dart';
import 'package:act_local_storage_manager/src/services/properties_singleton.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

/// The in memory preferences, which fail on demand
///
/// The singleton keeps the platform it found when it was created, so the test cannot replace it:
/// it makes it fail instead.
base class _FailingPrefsPlatform extends InMemorySharedPreferencesAsync {
  /// When true, the writes (remove, clear) and the reads fail
  bool isFailing;

  /// Creates the platform, with no preference and which does not fail
  _FailingPrefsPlatform() : isFailing = false, super.empty();

  /// Fails when [isFailing] is true, clears the preferences otherwise
  @override
  Future<bool> clear(ClearPreferencesParameters parameters, SharedPreferencesOptions options) {
    if (isFailing) {
      throw PlatformException(code: "failure");
    }

    return super.clear(parameters, options);
  }

  /// Fails when [isFailing] is true, reads the integer otherwise
  @override
  Future<int?> getInt(String key, SharedPreferencesOptions options) {
    if (isFailing) {
      throw PlatformException(code: "failure");
    }

    return super.getInt(key, options);
  }

  /// Fails when [isFailing] is true, writes the string otherwise
  @override
  Future<bool> setString(String key, String value, SharedPreferencesOptions options) {
    if (isFailing) {
      throw PlatformException(code: "failure");
    }

    return super.setString(key, value, options);
  }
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

  late PropertiesSingleton properties;
  late _FailingPrefsPlatform platform;
  setUpAll(() {
    platform = _FailingPrefsPlatform();
    SharedPreferencesAsyncPlatform.instance = platform;
  });

  setUp(() async {
    platform.isFailing = false;
    FakeGlobalManager.install();
    properties = PropertiesSingleton.createInstance();
    await properties.deleteAll();
  });

  group("PropertiesSingleton.createInstance", () {
    test("returns the same instance every time", () {
      expect(PropertiesSingleton.createInstance(), same(properties));
    });

    test("is the instance the items reach", () {
      expect(PropertiesSingleton.instance, same(properties));
    });
  });

  group("PropertiesSingleton.store", () {
    test("logs the type of the error, not the value, when the write fails", () async {
      platform.isFailing = true;

      final (isStored, lines) = await _withConsoleLines(
        () => properties.store<String>(key: "aKey", value: "a value"),
      );

      expect(isStored, isFalse);
      expect(
        lines.single,
        allOf(contains("aKey"), contains("PlatformException"), isNot(contains("a value"))),
      );
    });

    test("keeps a boolean", () async {
      await properties.store<bool>(key: "aKey", value: true);

      final loadResult = await properties.load<bool>(key: "aKey");
      expect(loadResult.value, isTrue);
    });

    test("keeps an integer", () async {
      await properties.store<int>(key: "aKey", value: 42);

      final loadResult = await properties.load<int>(key: "aKey");
      expect(loadResult.value, 42);
    });

    test("keeps a double", () async {
      await properties.store<double>(key: "aKey", value: 4.2);

      final loadResult = await properties.load<double>(key: "aKey");
      expect(loadResult.value, 4.2);
    });

    test("keeps a string", () async {
      await properties.store<String>(key: "aKey", value: "a value");

      final loadResult = await properties.load<String>(key: "aKey");
      expect(loadResult.value, "a value");
    });

    test("keeps a list of strings", () async {
      await properties.store<List<String>>(key: "aKey", value: ["a", "b"]);

      final loadResult = await properties.load<List<String>>(key: "aKey");
      expect(loadResult.value, ["a", "b"]);
    });

    test("returns true once the value is kept", () async {
      final isStored = await properties.store<int>(key: "aKey", value: 42);
      expect(isStored, isTrue);
    });

    test("forgets the value when it is given none", () async {
      await properties.store<int>(key: "aKey", value: 42);

      await properties.store<int>(key: "aKey", value: null);

      final loadResult = await properties.load<int>(key: "aKey");
      expect(loadResult.value, isNull);
    });

    test("replaces the value which was kept under the same key", () async {
      await properties.store<int>(key: "aKey", value: 42);

      await properties.store<int>(key: "aKey", value: 43);

      final loadResult = await properties.load<int>(key: "aKey");
      expect(loadResult.value, 43);
    });

    test("refuses a type it cannot keep", () async {
      expect(
        () => properties.store<Duration>(key: "aKey", value: const Duration(seconds: 1)),
        throwsA(isA<ActUnsupportedTypeError<Duration>>()),
      );
    });
  });

  group("PropertiesSingleton.load", () {
    test("succeeds with a null value for a key which was never stored", () async {
      final result = await properties.load<int>(key: "aKey");

      expect(result.isSuccess, isTrue);
      expect(result.value, isNull);
    });

    test("succeeds with the value stored", () async {
      await properties.store<int>(key: "aKey", value: 42);

      final result = await properties.load<int>(key: "aKey");

      expect(result.isSuccess, isTrue);
      expect(result.value, 42);
    });

    test("fails when the value stored has another type than the one asked for", () async {
      await properties.store<String>(key: "aKey", value: "a value");

      final (result, lines) = await _withConsoleLines(() => properties.load<int>(key: "aKey"));

      expect(result.isError, isTrue);
      expect(result.value, isNull);
      expect(lines.single, contains("[error]"));
    });

    test("fails and logs the error when the read throws", () async {
      platform.isFailing = true;

      final (result, lines) = await _withConsoleLines(() => properties.load<int>(key: "aKey"));

      expect(result.isError, isTrue);
      expect(lines.single, allOf(contains("[error]"), contains("[properties]")));
    });

    test("refuses a type it cannot read", () async {
      expect(
        () => properties.load<Duration>(key: "aKey"),
        throwsA(isA<ActUnsupportedTypeError<Duration>>()),
      );
    });
  });

  group("PropertiesSingleton.delete", () {
    test("forgets the value of the key given", () async {
      await properties.store<int>(key: "aKey", value: 42);

      await properties.delete(key: "aKey");

      final loadResult = await properties.load<int>(key: "aKey");
      expect(loadResult.value, isNull);
    });

    test("accepts to forget a key which was never stored", () async {
      final isDeleted = await properties.delete(key: "aKey");
      expect(isDeleted, isTrue);
    });

    test(
      "returns false and logs the error when the preferences refuse to remove the key",
      () async {
        platform.isFailing = true;

        final (deleted, lines) = await _withConsoleLines(() => properties.delete(key: "aKey"));

        expect(deleted, isFalse);
        expect(lines.single, contains("[error]"));
      },
    );

    test("emits nothing when the key could not be removed", () async {
      final events = <StorageWriteEvent>[];
      properties.eventStream.listen(events.add);
      platform.isFailing = true;

      await properties.delete(key: "aKey");
      await pumpEventQueue();

      expect(events, isEmpty);
    });
  });

  group("PropertiesSingleton.deleteAll", () {
    test("logs the error and emits nothing when the preferences refuse to clear", () async {
      final events = <StorageWriteEvent>[];
      properties.eventStream.listen(events.add);
      platform.isFailing = true;

      final (_, lines) = await _withConsoleLines(() async {
        await properties.deleteAll();
        await pumpEventQueue();
      });

      expect(events, isEmpty);
      expect(lines.single, contains("[error]"));
    });

    test("forgets every value which was kept", () async {
      await properties.store<int>(key: "aKey", value: 42);
      await properties.store<String>(key: "anotherKey", value: "a value");

      await properties.deleteAll();

      final intLoadResult = await properties.load<int>(key: "aKey");
      expect(intLoadResult.value, isNull);
      final stringLoadResult = await properties.load<String>(key: "anotherKey");
      expect(stringLoadResult.value, isNull);
    });
  });

  group("PropertiesSingleton.eventStream", () {
    /// Collects the events the singleton emits from now on.
    List<StorageWriteEvent> listen() {
      final events = <StorageWriteEvent>[];
      properties.eventStream.listen(events.add);
      return events;
    }

    test("emits the value it stores, under its key", () async {
      final events = listen();

      await properties.store<int>(key: "aKey", value: 42);
      await pumpEventQueue();

      expect(events, [const StorageValueEvent(key: "aKey", value: 42)]);
    });

    test("emits the value again when the same value is stored again", () async {
      final events = listen();

      await properties.store<int>(key: "aKey", value: 42);
      await properties.store<int>(key: "aKey", value: 42);
      await pumpEventQueue();

      expect(events, [
        const StorageValueEvent(key: "aKey", value: 42),
        const StorageValueEvent(key: "aKey", value: 42),
      ]);
    });

    test("emits a null value when the key is deleted", () async {
      final events = listen();

      await properties.delete(key: "aKey");
      await pumpEventQueue();

      expect(events, [const StorageValueEvent(key: "aKey", value: null)]);
    });

    test("emits a single null value when it is given none", () async {
      final events = listen();

      await properties.store<int>(key: "aKey", value: null);
      await pumpEventQueue();

      expect(events, [const StorageValueEvent(key: "aKey", value: null)]);
    });

    test("emits nothing when it refuses the type of the value", () async {
      final events = listen();

      await expectLater(
        () => properties.store<Duration>(key: "aKey", value: Duration.zero),
        throwsA(isA<ActUnsupportedTypeError<Duration>>()),
      );
      await pumpEventQueue();

      expect(events, isEmpty);
    });

    test("emits that the storage is cleared", () async {
      final events = listen();

      await properties.deleteAll();
      await pumpEventQueue();

      expect(events, [const StorageClearedEvent()]);
    });
  });
}
