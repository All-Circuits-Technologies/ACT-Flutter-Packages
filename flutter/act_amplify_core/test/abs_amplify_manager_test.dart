// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_amplify_core/act_amplify_core.dart';
import 'package:act_config_manager/act_config_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:amplify_flutter/amplify_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_amplify_service.dart';

/// A configuration of the cloud which can be read.
const _validConfig = '{"UserAgent": "aws-amplify-cli/2.0", "Version": "1.0"}';

/// Expects the initialization of [manager] to fail with an [ActAmplifyInitException].
Future<void> _expectInitFails(FakeAmplifyManager manager) =>
    expectLater(manager.initLifeCycle(), throwsA(isA<ActAmplifyInitException>()));

/// The Amplify of a test, which records the configurations it is given and answers them with
/// [configureError] when there is one
class _FakeAmplify extends AmplifyClass {
  /// The error the configuration answers, or null when the configuration succeeds
  final Exception? configureError;

  /// The configurations Amplify was given
  final List<String> configurations;

  /// Class constructor
  _FakeAmplify({this.configureError}) : configurations = [], super.protected();

  /// Accepts every plugin
  @override
  Future<void> addPluginPlatform(AmplifyPluginInterface plugin) async {}

  /// Records the [configuration], then answers [configureError] when there is one
  @override
  Future<void> configure(String configuration) async {
    configurations.add(configuration);
    if (configureError != null) {
      throw configureError!;
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AmplifyClass? previousAmplify;

  setUp(() {
    FakeGlobalManager.install();
    // Amplify is a singleton, which would keep its configuration from one test to the next
    previousAmplify = AmplifyClass.instance;
    Amplify = _FakeAmplify();
  });

  tearDown(() => AmplifyClass.instance = previousAmplify);

  group("AbsAmplifyBuilder", () {
    test("depends on the logger manager and on the configuration", () {
      final builder = FakeAmplifyBuilder(
        () => FakeAmplifyManager(
          const AmplifyManagerConfig(loggerEnabled: false, amplifyConfig: _validConfig),
        ),
      );

      expect(builder.dependsOn(), [LoggerManager, AbstractConfigManager]);
    });
  });

  group("AbsAmplifyManager.initLifeCycle", () {
    test("asks every service to complete the configuration of the cloud", () async {
      final first = FakeAmplifyService();
      final second = FakeAmplifyService();
      final manager = FakeAmplifyManager(
        AmplifyManagerConfig(
          loggerEnabled: false,
          amplifyConfig: _validConfig,
          amplifyServices: [first, second],
        ),
      );

      await manager.initLifeCycle();

      expect(first.updatedConfigs.length, 1);
      expect(second.updatedConfigs.length, 1);
    });

    test("hands each service the configuration the previous one completed", () async {
      final first = FakeAmplifyService();
      final second = FakeAmplifyService();
      final manager = FakeAmplifyManager(
        AmplifyManagerConfig(
          loggerEnabled: false,
          amplifyConfig: _validConfig,
          amplifyServices: [first, second],
        ),
      );

      await manager.initLifeCycle();

      expect(second.updatedConfigs.single, same(first.updatedConfigs.single));
    });

    test("throws when the configuration of the cloud cannot be read", () async {
      final service = FakeAmplifyService();
      final manager = FakeAmplifyManager(
        AmplifyManagerConfig(
          loggerEnabled: false,
          amplifyConfig: "not a configuration",
          amplifyServices: [service],
        ),
      );

      await _expectInitFails(manager);

      expect(service.updatedConfigs, isEmpty);
      expect(service.initCount, 0);
    });

    test("throws when a service refuses to complete the configuration", () async {
      final service = FakeAmplifyService(refusesTheConfig: true);
      final manager = FakeAmplifyManager(
        AmplifyManagerConfig(
          loggerEnabled: false,
          amplifyConfig: _validConfig,
          amplifyServices: [service],
        ),
      );

      await _expectInitFails(manager);

      expect(service.initCount, 0);
    });

    test("gives the configuration as it is when the application has no service", () async {
      final amplify = _FakeAmplify();
      Amplify = amplify;
      final manager = FakeAmplifyManager(
        const AmplifyManagerConfig(loggerEnabled: false, amplifyConfig: "not a configuration"),
      );

      // The configuration is only read to be completed, which nothing asks for here
      await manager.initLifeCycle();

      expect(amplify.configurations, ["not a configuration"]);
    });

    test("throws and initializes no service when Amplify refuses the configuration", () async {
      Amplify = _FakeAmplify(configureError: Exception("the configuration is refused"));
      final service = FakeAmplifyService();
      final manager = FakeAmplifyManager(
        AmplifyManagerConfig(
          loggerEnabled: false,
          amplifyConfig: _validConfig,
          amplifyServices: [service],
        ),
      );

      await _expectInitFails(manager);

      expect(service.initCount, 0);
    });

    test("initializes the services when Amplify is already configured", () async {
      Amplify = _FakeAmplify(
        configureError: const AmplifyAlreadyConfiguredException("already configured"),
      );
      final service = FakeAmplifyService();
      final manager = FakeAmplifyManager(
        AmplifyManagerConfig(
          loggerEnabled: false,
          amplifyConfig: _validConfig,
          amplifyServices: [service],
        ),
      );

      await manager.initLifeCycle();

      expect(service.initCount, 1);
    });
  });

  group("AbsAmplifyManager.disposeLifeCycle", () {
    test("disposes every service of the application", () async {
      final first = FakeAmplifyService();
      final second = FakeAmplifyService();
      final manager = FakeAmplifyManager(
        AmplifyManagerConfig(
          loggerEnabled: false,
          amplifyConfig: _validConfig,
          amplifyServices: [first, second],
        ),
      );
      await manager.initLifeCycle();

      await manager.disposeLifeCycle();

      expect(first.disposeCount, 1);
      expect(second.disposeCount, 1);
    });
  });
}
