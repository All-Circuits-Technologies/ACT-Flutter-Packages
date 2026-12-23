// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../fakes/fake_themes_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() => SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty());

  late FakeThemesProperties properties;

  setUp(() async {
    FakeGlobalManager.install();
    properties = FakeThemesProperties();
    await properties.initLifeCycle();
    await properties.deleteAll();
    addTearDown(properties.disposeLifeCycle);
  });

  group("MixinThemesProperties", () {
    test("keeps the theme the user chose between two runs", () async {
      await properties.currentTheme.store("blue");

      final loadResult = await properties.currentTheme.load();
      expect(loadResult.value, "blue");
    });

    test("keeps the brightness the user chose between two runs", () async {
      await properties.currentThemeLightMode.store(false);

      final loadResult = await properties.currentThemeLightMode.load();
      expect(loadResult.value, isFalse);
    });

    test("remembers nothing for a user who chose nothing", () async {
      final themeResult = await properties.currentTheme.load();
      expect(themeResult.value, isNull);
      final lightModeResult = await properties.currentThemeLightMode.load();
      expect(lightModeResult.value, isNull);
    });
  });
}
