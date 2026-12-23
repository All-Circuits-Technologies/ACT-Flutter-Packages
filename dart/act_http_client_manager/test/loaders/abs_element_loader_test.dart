// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_test_utility/act_dart_test_utility.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_http_client_manager/act_http_client_manager.dart';
import 'package:test/test.dart';

import '../fakes/fake_provider.dart';

/// A loader which reads its elements from the provider of the test.
class _Loader extends AbsElementLoader<int> {
  /// The provider the loader reads its elements from.
  final FakeProvider provider;

  /// Class constructor
  _Loader(this.provider, {super.preventLoadingFewElements, super.parentLogger});

  /// Reads from the provider the elements which are at [offset], [limit] of them at most.
  @override
  Future<List<int>?> loadFromProvider({required int offset, required int limit}) =>
      provider.load(offset: offset, limit: limit);
}

void main() {
  late FakeProvider provider;
  late FakeLogger logger;

  setUp(() {
    FakeGlobalManager.install();
    logger = FakeLogger();
    provider = FakeProvider(List.generate(10, (index) => index));
  });

  group("AbsElementLoader.load", () {
    test("asks the provider for the elements it does not have yet", () async {
      final loader = _Loader(provider);

      final elements = await loader.load(offset: 0, limit: 3);
      expect(elements, [0, 1, 2]);
      expect(provider.calls.single, (offset: 0, limit: 3));
    });

    test("keeps the elements it read, and reads them again from memory", () async {
      final loader = _Loader(provider);
      await loader.load(offset: 0, limit: 3);

      final elements = await loader.load(offset: 0, limit: 3);
      expect(elements, [0, 1, 2]);
      expect(provider.calls.length, 1);
    });

    test("asks the provider from where it stopped", () async {
      final loader = _Loader(provider);
      await loader.load(offset: 0, limit: 3);

      final elements = await loader.load(offset: 3, limit: 3);
      expect(elements, [3, 4, 5]);
      expect(provider.calls.last, (offset: 3, limit: 3));
    });

    test("fills the gap between what it has and what is asked", () async {
      final loader = _Loader(provider, preventLoadingFewElements: false);
      await loader.load(offset: 0, limit: 3);

      final elements = await loader.load(offset: 5, limit: 2);
      expect(elements, [5, 6]);
      expect(provider.calls.last, (offset: 3, limit: 4));
      expect(loader.loadedElements, [0, 1, 2, 3, 4, 5, 6]);
    });

    test("asks the provider for a whole page rather than for the few elements it misses", () async {
      final loader = _Loader(provider);
      await loader.load(offset: 0, limit: 3);

      final elements = await loader.load(offset: 2, limit: 3);
      expect(elements, [2, 3, 4]);
      expect(provider.calls.last, (offset: 3, limit: 3));
    });

    test("asks the provider for the few elements it misses when it is told to", () async {
      final loader = _Loader(provider, preventLoadingFewElements: false);
      await loader.load(offset: 0, limit: 3);

      final elements = await loader.load(offset: 2, limit: 3);
      expect(elements, [2, 3, 4]);
      expect(provider.calls.last, (offset: 3, limit: 2));
    });

    test("gives back what it has when the provider has nothing more", () async {
      final loader = _Loader(provider);

      final elements = await loader.load(offset: 0, limit: 20);
      expect(elements, List.generate(10, (index) => index));
      expect(loader.isAllLoaded, isTrue);
    });

    test("asks the provider nothing more once it has everything", () async {
      final loader = _Loader(provider);
      await loader.load(offset: 0, limit: 20);

      final elements = await loader.load(offset: 10, limit: 5);
      expect(elements, isEmpty);
      expect(provider.calls.length, 1);
    });

    test("gives back nothing when the provider failed", () async {
      final loader = _Loader(provider, parentLogger: logger);
      provider.fails = true;

      final elements = await loader.load(offset: 0, limit: 3);
      expect(elements, isNull);
      expect(loader.loadedElements, isEmpty);
    });

    test("warns with a sub logger of the given logger when the provider failed", () async {
      final loader = _Loader(provider, parentLogger: logger);
      provider.fails = true;

      await loader.load(offset: 0, limit: 3);

      final warning = logger.recordsAtLevel(LogsLevel.warn).single;
      expect(warning.categories, ["elementLoader"]);
    });
  });

  group("AbsElementLoader.clearLoadedElements", () {
    test("forgets what it read, and reads it again from the provider", () async {
      final loader = _Loader(provider);
      await loader.load(offset: 0, limit: 20);

      await loader.clearLoadedElements();

      expect(loader.loadedElements, isEmpty);
      expect(loader.isAllLoaded, isFalse);
      final elements = await loader.load(offset: 0, limit: 3);
      expect(elements, [0, 1, 2]);
    });
  });

  group("AbsElementLoader.updatedElement", () {
    test("replaces the element which is found", () async {
      final loader = _Loader(provider);
      await loader.load(offset: 0, limit: 3);

      loader.updatedElement((item) => item == 1, (current) => current * 10);

      expect(loader.loadedElements, [0, 10, 2]);
    });

    test("changes nothing when no element is found", () async {
      final loader = _Loader(provider);
      await loader.load(offset: 0, limit: 3);

      loader.updatedElement((item) => item == 7, (current) => current * 10);

      expect(loader.loadedElements, [0, 1, 2]);
    });
  });

  group("AbsElementLoader.deletedElement", () {
    test("forgets the element which is found", () async {
      final loader = _Loader(provider);
      await loader.load(offset: 0, limit: 3);

      expect(loader.deletedElement((item) => item == 1), isTrue);
      expect(loader.loadedElements, [0, 2]);
    });

    test("says that it deleted nothing when no element is found", () async {
      final loader = _Loader(provider);
      await loader.load(offset: 0, limit: 3);

      expect(loader.deletedElement((item) => item == 7), isFalse);
      expect(loader.loadedElements, [0, 1, 2]);
    });
  });
}
