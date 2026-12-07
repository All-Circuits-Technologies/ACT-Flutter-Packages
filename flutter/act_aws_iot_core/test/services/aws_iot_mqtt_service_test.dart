// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_internet_connectivity_manager/act_internet_connectivity_manager.dart';
import 'package:act_shared_auth/act_shared_auth.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes/fake_aws_iot.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeGlobalManager globalManager;
  late FakeInternetManager internet;
  late FakeAuthManager auth;
  late FakeAwsIotConfigManager config;
  late FakeCognitoService cognito;
  late FakeMqttService mqtt;

  setUp(() async {
    globalManager = FakeGlobalManager.install();
    internet = FakeInternetManager(connected: true);
    auth = FakeAuthManager();
    await auth.initLifeCycle();
    await auth.service.tellStatus(AuthStatus.signedIn);

    config = await FakeAwsIotConfigManager.withContent(anAwsIotConf);
    globalGetIt()
      ..registerSingleton<InternetConnectivityManager>(internet)
      ..registerSingleton<FakeAuthManager>(auth)
      ..registerSingleton<FakeAwsIotConfigManager>(config);

    cognito = FakeCognitoService();
    mqtt = FakeMqttService(
      iotManagerLogsHelper: aLogsHelper(),
      config: aMqttConfig(cognitoService: cognito),
    );
  });

  tearDown(() async {
    await mqtt.disposeLifeCycle();
    FakeAssets.stop();
    await config.disposeLifeCycle();
    await auth.disposeLifeCycle();
    await internet.close();
    await globalManager.reset();
  });

  group("AwsIotMqttService.initLifeCycle", () {
    test("tries again later when the session of the user can't be fetched", () async {
      await mqtt.initLifeCycle();

      // The service waits a second before its first new try
      final hasTriedAgain = await Future.any([
        Future.doWhile(() async {
          await Future<void>.delayed(const Duration(milliseconds: 50));

          return cognito.sessionRequests < 2;
        }).then((_) => true),
        Future<bool>.delayed(const Duration(seconds: 5), () => false),
      ]);

      expect(hasTriedAgain, isTrue);
    });
  });

  group("AwsIotMqttService.disposeLifeCycle", () {
    test("stops observing the internet connection", () async {
      await mqtt.initLifeCycle();
      expect(internet.hasListener, isTrue);

      await mqtt.disposeLifeCycle();

      expect(internet.hasListener, isFalse);
    });
  });
}
