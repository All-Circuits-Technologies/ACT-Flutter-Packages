// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_test_utility/act_dart_test_utility.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_http_client_manager/act_http_client_manager.dart';
import 'package:test/test.dart';

import '../fakes/fake_provider.dart';

void main() {
  late FakeProvider provider;
  late FakeLogger logger;

  setUp(() {
    FakeGlobalManager.install();
    logger = FakeLogger();
    provider = FakeProvider(List.generate(10, (index) => index));
  });

  group("ElementLoader.loadFromProvider", () {
    test("asks the callback it was built with for the elements", () async {
      final loader = ElementLoader<int>(callback: provider.load);

      final elements = await loader.load(offset: 0, limit: 3);
      expect(elements, [0, 1, 2]);
      expect(provider.calls.single, (offset: 0, limit: 3));
    });
  });

  group("ElementLoader.new", () {
    test("warns with a sub logger of the given logger when the callback failed", () async {
      final loader = ElementLoader<int>(callback: provider.load, parentLogger: logger);
      provider.fails = true;

      await loader.load(offset: 0, limit: 3);

      expect(logger.recordsAtLevel(LogsLevel.warn).single.categories, ["elementLoader"]);
    });
  });

  group("ElementLoader.clearLoadedElements", () {
    test("forgets how many of its elements were used", () async {
      final loader = ElementLoader<int>(callback: provider.load);
      await loader.load(offset: 0, limit: 3);
      loader.elementsSizeReallyUsed = 3;

      await loader.clearLoadedElements();

      expect(loader.elementsSizeReallyUsed, 0);
      expect(loader.loadedElements, isEmpty);
    });
  });
}
