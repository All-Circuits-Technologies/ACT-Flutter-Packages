@TestOn('browser')
// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1
library;

import 'package:act_test_utility/act_test_utility.dart';
import 'package:act_web_local_storage_manager/act_web_local_storage_manager.dart';
import 'package:act_web_local_storage_manager/src/services/cookie_session_singleton.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    FakeGlobalManager.install();
    CookieSessionSingleton.createInstance();
  });

  group("CookieSessionItem", () {
    test("keeps the value of its key for as long as the session lasts", () async {
      const item = CookieSessionItem<String>("aText");

      await item.store("a value");

      final loadResult = await item.load();
      expect(loadResult.value, "a value");
    });

    test("keeps a number as well as a text", () async {
      const item = CookieSessionItem<int>("aNumber");

      await item.store(42);

      final loadResult = await item.load();
      expect(loadResult.value, 42);
    });

    test("reads nothing before anything was written under its key", () async {
      final loadResult = await const CookieSessionItem<String>("nothingHere").load();
      expect(loadResult.value, isNull);
    });

    test("reads nothing once it was deleted", () async {
      const item = CookieSessionItem<String>("aDeletedText");
      await item.store("a value");

      await item.delete();

      final loadResult = await item.load();
      expect(loadResult.value, isNull);
    });

    test("reads what another item of the same key wrote", () async {
      const written = CookieSessionItem<String>("aSharedKey");
      const read = CookieSessionItem<String>("aSharedKey");
      await written.store("a value");

      final loadResult = await read.load();
      expect(loadResult.value, "a value");
    });

    test("pushes the value it writes, with the type of the item", () async {
      const item = CookieSessionItem<String>("aPushedText");
      final pushed = <String?>[];
      item.updateStream.listen(pushed.add);

      await item.store("a value");
      await pumpEventQueue();

      expect(pushed, ["a value"]);
    });

    test("pushes null once it was deleted", () async {
      const item = CookieSessionItem<String>("aPushedDeletedText");
      final pushed = <String?>[];
      item.updateStream.listen(pushed.add);

      await item.delete();
      await pumpEventQueue();

      expect(pushed, [null]);
    });

    test("pushes what another item of the same key wrote", () async {
      const item = CookieSessionItem<String>("aPushedSharedKey");
      final pushed = <String?>[];
      item.updateStream.listen(pushed.add);

      await const CookieSessionItem<String>("aPushedSharedKey").store("a value");
      await pumpEventQueue();

      expect(pushed, ["a value"]);
    });
  });
}
