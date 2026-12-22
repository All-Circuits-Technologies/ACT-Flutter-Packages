// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_consent_manager/act_consent_manager.dart';
import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_dart_utility/act_dart_utility.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../fakes/fake_consent.dart';

/// Runs [body] and returns the lines it wrote to the console.
Future<List<String>> _consoleLines(Future<void> Function() body) async {
  final lines = <String>[];

  await runZoned(
    body,
    zoneSpecification: ZoneSpecification(print: (self, parent, zone, line) => lines.add(line)),
  );

  return lines;
}

/// What the user agreed to, in the version [version].
ConsentDataModel<FakeOptions> _agreed({
  String? version = "v2",
  ConsentStateEnum mandatory = ConsentStateEnum.accepted,
  ConsentStateEnum optional = ConsentStateEnum.accepted,
}) => ConsentDataModel<FakeOptions>(
  version: version,
  options: ConsentOptionsModel<FakeOptions>(
    options: {FakeOptions.mandatory: mandatory, FakeOptions.optional: optional},
  ),
);

/// The options a page hands over when the user agrees.
ConsentOptionsModel<FakeOptions> _options({
  ConsentStateEnum mandatory = ConsentStateEnum.accepted,
  ConsentStateEnum optional = ConsentStateEnum.accepted,
}) => ConsentOptionsModel<FakeOptions>(
  options: {FakeOptions.mandatory: mandatory, FakeOptions.optional: optional},
);

/// An application which shows [text] in [theme], with no bridge for the widgets built on the
/// Material of the SDK.
class _Application extends StatelessWidget {
  /// The text of the consent the application shows.
  final Widget text;

  /// The theme of the application.
  final ThemeData theme;

  /// Class constructor
  const _Application({required this.text, required this.theme});

  /// Build the application which shows the [text] in the [theme].
  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: theme,
    home: Scaffold(body: Center(child: text)),
  );
}

/// The color the text of the consent is shown in.
Color? _shownColor(WidgetTester tester) =>
    tester.widget<EditableText>(find.byType(EditableText)).style.color;

/// Asks for the selection toolbar of the text of the consent, with the gesture of the platform.
Future<void> _askForTheToolbar(WidgetTester tester) async {
  final text = find.byType(EditableText);
  switch (defaultTargetPlatform) {
    case TargetPlatform.android || TargetPlatform.fuchsia || TargetPlatform.iOS:
      await tester.longPress(text);
    case TargetPlatform.linux || TargetPlatform.macOS || TargetPlatform.windows:
      await tester.tap(text, buttons: kSecondaryButton);
  }

  await tester.pumpAndSettle();
}

void main() {
  late FakeExternalLogger logs;

  setUp(() {
    FakeGlobalManager.install();
    logs = FakeExternalLogger();
  });

  /// The service of a consent, which the test drives without a view.
  Future<FakeConsentService> aService({
    ConsentLoadStatus versionStatus = ConsentLoadStatus.success,
    String version = "v2",
    ConsentLoadStatus textStatus = ConsentLoadStatus.success,
    ConsentDataModel<FakeOptions>? userData,
    ConsentLoadStatus userDataStatus = ConsentLoadStatus.success,
    List<StreamObserver> observers = const [],
    bool disposedByTest = false,
    bool withParentLogger = true,
  }) async {
    final service = FakeConsentService(
      parentLogsHelper: withParentLogger ? logs.buildHelper(category: "consent") : null,
      versionStatus: versionStatus,
      version: version,
      textStatus: textStatus,
      userData: userData,
      userDataStatus: userDataStatus,
      observers: observers,
    );
    await service.initLifeCycle();
    if (!disposedByTest) {
      addTearDown(service.disposeLifeCycle);
    }

    return service;
  }

  /// The widget of the text of a consent, built from a service which loaded it.
  Future<Widget> aText() async {
    final service = await aService(userData: _agreed());
    await service.loadAllConsentInfo();

    final widget = await service.getConsentTextWidget();

    return widget!;
  }

  group("AbstractConsentService.loadAllConsentInfo", () {
    test("does not know where the consent stands before it loaded anything", () async {
      final service = await aService();

      expect(service.consentState, ConsentStateEnum.unknown);
    });

    test("says that the consent is accepted when the user agreed to the version", () async {
      final service = await aService(userData: _agreed());

      await service.loadAllConsentInfo();

      expect(service.consentState, ConsentStateEnum.accepted);
    });

    test("says that the consent is not accepted when the user agreed to an older one", () async {
      final service = await aService(userData: _agreed(version: "v1"));

      await service.loadAllConsentInfo();

      expect(service.consentState, ConsentStateEnum.notAccepted);
    });

    test("says that the consent is not accepted when the user refused what he has to", () async {
      final service = await aService(userData: _agreed(mandatory: ConsentStateEnum.notAccepted));

      await service.loadAllConsentInfo();

      expect(service.consentState, ConsentStateEnum.notAccepted);
    });

    test("says that the consent is accepted when the user only refused what is optional", () async {
      final service = await aService(userData: _agreed(optional: ConsentStateEnum.notAccepted));

      await service.loadAllConsentInfo();

      expect(service.consentState, ConsentStateEnum.accepted);
    });

    test("tells the application where the consent stands", () async {
      final service = await aService(userData: _agreed());

      final pushed = expectLater(service.stateStream, emits(ConsentStateEnum.accepted));
      await service.loadAllConsentInfo();

      await pushed;
    });

    test("starts a user who never agreed to anything from what is refused", () async {
      final service = await aService();

      await service.loadAllConsentInfo();

      final options = await service.getConsentOptions();
      expect(options.getOptionState(FakeOptions.mandatory), ConsentStateEnum.notAccepted);
      expect(service.consentState, ConsentStateEnum.notAccepted);
    });

    test("loads the text of a consent the user has not agreed to", () async {
      final service = await aService(userData: _agreed(version: "v1"));

      await service.loadAllConsentInfo();

      expect(service.askedTexts, ["v2"]);
      expect(service.textWidget, isNotNull);
    });

    test("loads nothing of a consent the user has already agreed to", () async {
      final service = await aService(userData: _agreed());

      await service.loadAllConsentInfo();

      expect(service.askedTexts, isEmpty);
      expect(service.textWidget, isNull);
    });

    test("loads nothing more once it knows everything", () async {
      final service = await aService(userData: _agreed());
      await service.loadAllConsentInfo();

      await service.loadAllConsentInfo();

      expect(service.latestVersionCalls, 1);
      expect(service.userDataCalls, 1);
    });

    test("gives up on a version the server will not answer", () async {
      final service = await aService(versionStatus: ConsentLoadStatus.failed);

      await service.loadAllConsentInfo();

      expect(service.consentState, ConsentStateEnum.unknown);
    });

    test("gives up on what the user agreed to when it cannot be read at all", () async {
      final service = await aService(userDataStatus: ConsentLoadStatus.failed);

      await service.loadAllConsentInfo();

      expect(service.consentState, ConsentStateEnum.unknown);
      expect(service.latestVersionCalls, 0);
    });

    test("waits before trying again when the version can be answered later", () async {
      final service = await aService(versionStatus: ConsentLoadStatus.retryLater);

      await service.loadAllConsentInfo();

      expect(service.consentState, ConsentStateEnum.unknown);
      expect(service.userDataCalls, 1);
    });

    testWidgets("tries again after the delay when the version can be answered later", (
      tester,
    ) async {
      final service = await aService(
        userData: _agreed(),
        versionStatus: ConsentLoadStatus.retryLater,
      );
      await service.loadAllConsentInfo();
      service.latestVersionAnswer = const ResultWithRequiredValue(
        status: ConsentLoadStatus.success,
        value: "v2",
      );

      await tester.pump(const Duration(seconds: 31));

      expect(service.latestVersionCalls, 2);
      expect(service.consentState, ConsentStateEnum.accepted);
    });

    testWidgets("waits for a single delay when it loads again before the delay is over", (
      tester,
    ) async {
      final service = await aService(
        userData: _agreed(),
        versionStatus: ConsentLoadStatus.retryLater,
        disposedByTest: true,
      );
      await service.loadAllConsentInfo();
      await service.loadAllConsentInfo();

      await tester.pump(const Duration(seconds: 31));

      expect(service.latestVersionCalls, 3);

      // The new try which failed plans another one
      await service.disposeLifeCycle();
    });

    testWidgets("does not try again once it is disposed", (tester) async {
      final service = await aService(
        userData: _agreed(),
        versionStatus: ConsentLoadStatus.retryLater,
        disposedByTest: true,
      );
      await service.loadAllConsentInfo();

      await service.disposeLifeCycle();
      await tester.pump(const Duration(seconds: 31));

      expect(service.latestVersionCalls, 1);
    });

    testWidgets("does not publish the state of a load which ends after it is disposed", (
      tester,
    ) async {
      final service = await aService(userData: _agreed(), disposedByTest: true);
      service.latestVersionGate = Completer<void>();
      final load = service.loadAllConsentInfo();
      await tester.pump();

      await service.disposeLifeCycle();
      service.latestVersionGate!.complete();
      await load;

      expect(service.consentState, ConsentStateEnum.accepted);
    });

    testWidgets("does not wait to try again when a load which ends after it is disposed asks", (
      tester,
    ) async {
      final service = await aService(
        userData: _agreed(),
        versionStatus: ConsentLoadStatus.retryLater,
        disposedByTest: true,
      );
      service.latestVersionGate = Completer<void>();
      final load = service.loadAllConsentInfo();
      await tester.pump();

      await service.disposeLifeCycle();
      service.latestVersionGate!.complete();
      await load;
      await tester.pump(const Duration(seconds: 31));

      expect(service.latestVersionCalls, 1);
    });

    test("waits for the observers of the application to be ready", () async {
      final controller = StreamController<bool>.broadcast();
      addTearDown(controller.close);
      var isReady = false;
      final observer = FakeObserver(stream: controller.stream, get: () => isReady);
      final service = await aService(userData: _agreed(), observers: [observer]);

      await service.loadAllConsentInfo();

      expect(service.userDataCalls, 0);

      isReady = true;
      controller.add(true);
      await pumpEventQueue();

      expect(service.userDataCalls, 1);
      expect(service.consentState, ConsentStateEnum.accepted);
    });

    test("loads what it needs when the observers are already ready", () async {
      final controller = StreamController<bool>.broadcast();
      addTearDown(controller.close);
      final observer = FakeObserver(stream: controller.stream, get: () => true);
      final service = await aService(userData: _agreed(), observers: [observer]);

      await service.loadAllConsentInfo();

      expect(service.userDataCalls, 1);
    });
  });

  group("AbstractConsentService.getConsentTextWidget", () {
    testWidgets("builds the text of the consent from what the server answered", (tester) async {
      final widget = await aText();

      await tester.pumpWidget(_Application(text: widget, theme: ThemeData.light()));

      expect(find.text("the terms"), findsOneWidget);
    });

    test("builds the text once and gives the same one back", () async {
      final service = await aService(userData: _agreed());
      await service.loadAllConsentInfo();
      final widget = await service.getConsentTextWidget();

      final widgetAgain = await service.getConsentTextWidget();
      expect(widgetAgain, same(widget));
      expect(service.askedTexts, ["v2"]);
    });

    test("builds nothing before the version of the consent is known", () async {
      final service = await aService();

      final widget = await service.getConsentTextWidget();
      expect(widget, isNull);
    });

    test("builds nothing when the text cannot be loaded", () async {
      final service = await aService(userData: _agreed(), textStatus: ConsentLoadStatus.failed);
      await service.loadAllConsentInfo();

      final widget = await service.getConsentTextWidget();
      expect(widget, isNull);
    });
  });

  group("AbstractConsentService.widgetFromConsentText", () {
    testWidgets("shows the text in the color of the theme of the application", (tester) async {
      final theme = ThemeData.dark();

      final text = await aText();
      await tester.pumpWidget(_Application(text: text, theme: theme));

      expect(_shownColor(tester), theme.textTheme.bodyMedium!.color);
    }, variant: TargetPlatformVariant.all());

    testWidgets("follows the theme of the application when it changes", (tester) async {
      final widget = await aText();
      final theme = ThemeData.dark();
      await tester.pumpWidget(_Application(text: widget, theme: ThemeData.light()));

      await tester.pumpWidget(_Application(text: widget, theme: theme));
      await tester.pumpAndSettle();

      expect(_shownColor(tester), theme.textTheme.bodyMedium!.color);
    });

    testWidgets("shows the selection toolbar of the application on the text", (tester) async {
      final text = await aText();
      await tester.pumpWidget(_Application(text: text, theme: ThemeData.dark()));

      await _askForTheToolbar(tester);

      expect(tester.takeException(), isNull);
      expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);
    }, variant: TargetPlatformVariant.all());
  });

  group("AbstractConsentService.consent", () {
    test("keeps what the user agreed to, in the version of the server", () async {
      final service = await aService(userData: _agreed(version: "v1"));
      await service.loadAllConsentInfo();

      final isSuccess = await service.consent(_options());
      expect(isSuccess, isTrue);
      expect(service.saved.single.version, "v2");
      expect(
        service.saved.single.options.getOptionState(FakeOptions.optional),
        ConsentStateEnum.accepted,
      );
      expect(service.consentState, ConsentStateEnum.accepted);
    });

    test("keeps the options the page said nothing about", () async {
      final service = await aService(
        userData: _agreed(version: "v1", optional: ConsentStateEnum.notAccepted),
      );
      await service.loadAllConsentInfo();

      await service.consent(
        const ConsentOptionsModel<FakeOptions>(
          options: {FakeOptions.mandatory: ConsentStateEnum.accepted},
        ),
      );

      expect(
        service.saved.single.options.getOptionState(FakeOptions.optional),
        ConsentStateEnum.notAccepted,
      );
    });

    test("saves nothing when the user agreed to what he had already agreed to", () async {
      final service = await aService(userData: _agreed());
      await service.loadAllConsentInfo();

      final isSuccess = await service.consent(_agreed().options);
      expect(isSuccess, isTrue);
      expect(service.saved, isEmpty);
    });

    test("refuses to keep anything before it knows where the consent stands", () async {
      final service = await aService();

      final isSuccess = await service.consent(_options());
      expect(isSuccess, isFalse);
      expect(service.saved, isEmpty);
    });

    test("says that it failed when what the user agreed to cannot be saved", () async {
      final service = await aService(userData: _agreed(version: "v1"));
      await service.loadAllConsentInfo();
      service.saveAnswer = false;

      final isSuccess = await service.consent(_options());
      expect(isSuccess, isFalse);
      expect(service.consentState, ConsentStateEnum.notAccepted);
    });
  });

  group("AbstractConsentService.resetLocalConsentInfo", () {
    test("reads the version and the text of the consent again", () async {
      final service = await aService(userData: _agreed(version: "v1"));
      await service.loadAllConsentInfo();

      await service.resetLocalConsentInfo();

      expect(service.latestVersionCalls, 2);
      expect(service.askedTexts, ["v2", "v2"]);
    });

    test("reads what the next user agreed to", () async {
      final service = await aService(userData: _agreed());
      await service.loadAllConsentInfo();

      service.userDataAnswer = const ResultWithStatus(status: ConsentLoadStatus.success);
      await service.resetLocalConsentInfo();

      expect(service.userDataCalls, 2);
      expect(service.consentState, ConsentStateEnum.notAccepted);
    });

    test("waits for the next user once the previous one signed out", () async {
      final controller = StreamController<bool>.broadcast();
      addTearDown(controller.close);
      final observer = FakeObserver(stream: controller.stream, get: () => true);
      final service = await aService(userData: _agreed(), observers: [observer]);
      await service.loadAllConsentInfo();

      controller.add(false);
      await pumpEventQueue();
      final pushed = expectLater(service.stateStream, emits(ConsentStateEnum.unknown));
      await service.resetLocalConsentInfo();

      await pushed;
      expect(service.consentState, ConsentStateEnum.unknown);
      expect(service.userDataCalls, 1);

      controller.add(true);
      await pumpEventQueue();

      expect(service.userDataCalls, 2);
      expect(service.consentState, ConsentStateEnum.accepted);
    });
  });

  group("AbstractConsentService.initLifeCycle", () {
    test("logs under a sub category of the logger of its manager", () async {
      final service = await aService(userData: _agreed());

      await service.resetLocalConsentInfo();

      expect(logs.records.map((record) => record.categories).toSet(), {
        ["consent", "service"],
      });
    });

    test("logs under a category of its own when it has no parent logger", () async {
      final service = await aService(
        userData: _agreed(),
        textStatus: ConsentLoadStatus.failed,
        withParentLogger: false,
      );
      await service.loadAllConsentInfo();

      final lines = await _consoleLines(service.getConsentTextWidget);

      expect(lines.single, allOf(contains("[warn]"), contains("[service]")));
      expect(logs.records, isEmpty);
    });
  });
}
