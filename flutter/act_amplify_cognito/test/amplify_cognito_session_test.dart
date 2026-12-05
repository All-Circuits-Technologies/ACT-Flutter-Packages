// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_amplify_cognito/act_amplify_cognito.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:amplify_flutter/amplify_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_cognito.dart';
import 'fakes/fake_cognito_plugin.dart';

/// Tests of the session of the user the Cognito service hands out.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeExternalLogger logs;

  setUp(() {
    FakeGlobalManager.install();
    logs = FakeExternalLogger();
  });

  tearDown(() async {
    await Amplify.reset();
  });

  /// The Cognito service of an application, initialized with the log helper of the test.
  Future<AmplifyCognitoService> aService() async {
    final service = AmplifyCognitoService();
    await service.initLifeCycle(parentLogsHelper: logs.buildHelper(category: "amplify"));
    addTearDown(service.disposeLifeCycle);

    return service;
  }

  group("AmplifyCognitoService.getAwsAuthSession", () {
    test("answers the session of the user with its credentials refreshed", () async {
      final plugin = await FakeCognitoPlugin.install();
      final service = await aService();

      final result = await service.getAwsAuthSession();

      expect(result.isSuccess, isTrue);
      expect(result.value?.isSignedIn, isTrue);
      expect(plugin.refreshCount, 1);
    });

    test("answers an error when the session could not be fetched", () async {
      final plugin = await FakeCognitoPlugin.install();
      final service = await aService();
      plugin.error = const SignedOutException("signed out");

      final result = await service.getAwsAuthSession();

      expect(result.isError, isTrue);
      expect(result.value, isNull);
    });

    test("answers an error when the failure is an error and not an exception", () async {
      final plugin = await FakeCognitoPlugin.install();
      final service = await aService();
      plugin.error = StateError("a bug");

      final result = await service.getAwsAuthSession();

      expect(result.isError, isTrue);
    });

    test("logs the failure with its error", () async {
      final plugin = await FakeCognitoPlugin.install();
      final service = await aService();
      plugin.error = const SignedOutException("signed out");

      await service.getAwsAuthSession();

      final record = logs.recordsAtLevel(LogsLevel.error).single;
      expect(record.message.toString(), contains("signed out"));
    });

    test("answers an error when the application has no Cognito plugin", () async {
      await FakeAuthPlugin.install();
      final service = await aService();

      final result = await service.getAwsAuthSession();

      expect(result.isError, isTrue);
    });
  });
}
