// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_router_manager/act_router_manager.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../fakes/fake_routes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<List<String>> askedOrientations;
  late bool platformFails;

  setUp(() {
    FakeGlobalManager.install();
    askedOrientations = [];
    platformFails = false;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == "SystemChrome.setPreferredOrientations") {
          askedOrientations.add((call.arguments as List<Object?>).cast<String>());

          if (platformFails) {
            throw PlatformException(code: "failed");
          }
        }

        return null;
      },
    );
  });

  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null),
  );

  /// Builds the manager of an application and displays its first page.
  ///
  /// When it is given, [helper] is the routes helper of the application.
  Future<FakeRouterManager> pumpManager(WidgetTester tester, {FakeRoutesHelper? helper}) async {
    final manager = FakeRouterManager(givenHelper: helper);
    await manager.initLifeCycle();
    await manager.initAfterManagersAndBeforeViews();
    addTearDown(manager.router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: manager.router));
    await tester.pumpAndSettle();

    return manager;
  }

  group("OrientationObserver", () {
    testWidgets("asks for the orientation of the page which is pushed", (tester) async {
      final manager = await pumpManager(tester);
      askedOrientations.clear();

      unawaited(manager.push(FakeRoute.scanner));
      await tester.pumpAndSettle();

      expect(askedOrientations.last, ScreenOrientationOption.landscapeOnly.orientations.names);
    });

    testWidgets("asks for the default orientation of a page which asks for none", (tester) async {
      final manager = await pumpManager(tester);
      askedOrientations.clear();

      unawaited(manager.push(FakeRoute.settings));
      await tester.pumpAndSettle();

      expect(askedOrientations.last, ScreenOrientationOption.mayRotate.orientations.names);
    });

    testWidgets("asks for the orientation of the page it goes back to", (tester) async {
      final manager = await pumpManager(tester);
      unawaited(manager.push(FakeRoute.scanner));
      await tester.pumpAndSettle();
      askedOrientations.clear();

      manager.pop();
      await tester.pumpAndSettle();

      expect(askedOrientations.last, ScreenOrientationOption.mayRotate.orientations.names);
    });

    testWidgets("asks for the orientation of the page which replaces another one", (tester) async {
      final manager = await pumpManager(tester);
      askedOrientations.clear();

      unawaited(manager.replace(FakeRoute.scanner));
      await tester.pumpAndSettle();

      expect(askedOrientations.last, ScreenOrientationOption.landscapeOnly.orientations.names);
    });

    testWidgets("asks for the orientation the error route declares", (tester) async {
      final manager = await pumpManager(tester, helper: FakeRoutesHelper.withErrorRoute());
      askedOrientations.clear();

      manager.router.go("/unknown");
      await tester.pumpAndSettle();

      expect(askedOrientations.last, ScreenOrientationOption.portrayOnly.orientations.names);
    });

    testWidgets("asks for the orientation the callback of the error page returns", (tester) async {
      final manager = await pumpManager(
        tester,
        helper: FakeRoutesHelper.withErrorRoute(
          errorDetails: const RoutePageDetails(
            widget: SizedBox(),
            screenOrientation: ScreenOrientationOption.landscapeOnly,
          ),
        ),
      );
      askedOrientations.clear();

      manager.router.go("/unknown");
      await tester.pumpAndSettle();

      expect(askedOrientations.last, ScreenOrientationOption.landscapeOnly.orientations.names);
    });

    testWidgets("logs the error and goes on when the platform refuses the orientation", (
      tester,
    ) async {
      final manager = await pumpManager(tester);
      askedOrientations.clear();
      platformFails = true;

      unawaited(manager.push(FakeRoute.scanner));
      await tester.pumpAndSettle();

      expect(askedOrientations, isNotEmpty);
      expect(tester.takeException(), isNull);
    });
  });
}

/// The names the platform channel carries the orientations under.
extension on List<DeviceOrientation> {
  /// The names of the orientations.
  List<String> get names => map((orientation) => orientation.toString()).toList();
}
