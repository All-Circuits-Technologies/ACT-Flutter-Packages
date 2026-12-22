@TestOn('browser')
// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1
library;

import 'dart:async';

import 'package:act_foundation/act_foundation.dart';
import 'package:act_local_storage_manager/act_local_storage_manager.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:act_web_local_storage_manager/src/services/cookie_session_singleton.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web/web.dart';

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
  setUp(FakeGlobalManager.install);

  /// The number of keys the tests have used, which is what keeps them apart.
  var keyCount = 0;

  /// A key no other test of this file writes to.
  ///
  /// The cookies of a page are shared by the whole file, so a test which reads the key of another
  /// one would read what that other one wrote.
  String aKey() => "aKey${keyCount++}";

  group("CookieSessionSingleton.instance", () {
    // The singleton is never released, so only the first test of this file sees it missing
    test("refuses to answer before the application created it", () {
      expect(
        () => CookieSessionSingleton.instance,
        throwsA(isA<ActSingletonNotCreatedError<CookieSessionSingleton>>()),
      );
    });
  });

  group("CookieSessionSingleton.createInstance", () {
    test("gives back the singleton which already exists rather than another one", () {
      final first = CookieSessionSingleton.createInstance();

      expect(CookieSessionSingleton.createInstance(), same(first));
    });
  });

  group("CookieSessionSingleton", () {
    late CookieSessionSingleton cookies;

    setUp(() => cookies = CookieSessionSingleton.createInstance());

    test("reads back the text it wrote", () async {
      final key = aKey();

      await cookies.store<String>(key: key, value: "a value");

      final loadResult = await cookies.load<String>(key: key);
      expect(loadResult.value, "a value");
    });

    test("reads back the number it wrote", () async {
      final key = aKey();

      await cookies.store<int>(key: key, value: 42);

      final loadResult = await cookies.load<int>(key: key);
      expect(loadResult.value, 42);
    });

    test("reads back the boolean it wrote", () async {
      final key = aKey();

      await cookies.store<bool>(key: key, value: true);

      final loadResult = await cookies.load<bool>(key: key);
      expect(loadResult.value, isTrue);
    });

    test("reads nothing under a key nobody wrote to", () async {
      final result = await cookies.load<String>(key: aKey());

      expect(result.isSuccess, isTrue);
      expect(result.value, isNull);
    });

    test("fails to read a value which is not of the type asked for", () async {
      final key = aKey();
      await cookies.store<String>(key: key, value: "a value");

      final result = await cookies.load<int>(key: key);

      expect(result.isError, isTrue);
      expect(result.value, isNull);
    });

    test("tells that the value is deleted", () async {
      final isDeleted = await cookies.delete(key: aKey());
      expect(isDeleted, isTrue);
    });

    test("reads nothing under a key it deleted", () async {
      final key = aKey();
      await cookies.store<String>(key: key, value: "a value");

      await cookies.delete(key: key);

      final loadResult = await cookies.load<String>(key: key);
      expect(loadResult.value, isNull);
    });

    test("deletes the value when the application writes nothing under the key", () async {
      final key = aKey();
      await cookies.store<String>(key: key, value: "a value");

      await cookies.store<String>(key: key, value: null);

      final loadResult = await cookies.load<String>(key: key);
      expect(loadResult.value, isNull);
    });

    test("tells the values of two keys apart", () async {
      final first = aKey();
      final second = aKey();

      await cookies.store<String>(key: first, value: "the first");
      await cookies.store<String>(key: second, value: "the second");

      final firstLoadResult = await cookies.load<String>(key: first);
      expect(firstLoadResult.value, "the first");
      final secondLoadResult = await cookies.load<String>(key: second);
      expect(secondLoadResult.value, "the second");
    });

    test("reads back a value which holds the separator of a cookie", () async {
      final key = aKey();

      await cookies.store<String>(key: key, value: "YWJjZA==");

      final loadResult = await cookies.load<String>(key: key);
      expect(loadResult.value, "YWJjZA==");
    });

    test("refuses a value of a type the cookies cannot hold", () async {
      expect(
        () => cookies.store<Duration>(key: aKey(), value: const Duration(seconds: 1)),
        throwsA(isA<ActUnsupportedTypeError<Duration>>()),
      );
    });
  });

  group("CookieSessionSingleton.deleteAll", () {
    test("keeps the cookies of the page, which are not all its own", () async {
      final cookies = CookieSessionSingleton.createInstance();
      final key = aKey();
      await cookies.store<String>(key: key, value: "a value");

      await cookies.deleteAll();

      final loadResult = await cookies.load<String>(key: key);
      expect(loadResult.value, "a value");
      expect(document.cookie, contains(key));
    });

    test("logs an error for the application which asked for it", () async {
      final cookies = CookieSessionSingleton.createInstance();

      final (_, lines) = await _withConsoleLines(cookies.deleteAll);

      expect(lines.single, allOf(contains("[error]"), contains("[cookieSession]")));
    });

    test("emits nothing, since it clears nothing", () async {
      final cookies = CookieSessionSingleton.createInstance();
      final events = <StorageWriteEvent>[];
      cookies.eventStream.listen(events.add);

      await cookies.deleteAll();
      await pumpEventQueue();

      expect(events, isEmpty);
    });
  });

  group("CookieSessionSingleton.eventStream", () {
    test("emits the value it writes, under its key", () async {
      final cookies = CookieSessionSingleton.createInstance();
      final key = aKey();
      final events = <StorageWriteEvent>[];
      cookies.eventStream.listen(events.add);

      await cookies.store<String>(key: key, value: "a value");
      await pumpEventQueue();

      expect(events, [StorageValueEvent(key: key, value: "a value")]);
    });

    test("emits a null value when the key is deleted", () async {
      final cookies = CookieSessionSingleton.createInstance();
      final key = aKey();
      final events = <StorageWriteEvent>[];
      cookies.eventStream.listen(events.add);

      await cookies.delete(key: key);
      await pumpEventQueue();

      expect(events, [StorageValueEvent(key: key, value: null)]);
    });
  });
}
