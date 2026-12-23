// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_foundation/act_foundation.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_shared_auth/act_shared_auth.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:act_thingsboard_client/act_thingsboard_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:thingsboard_client/thingsboard_client.dart';

import '../fakes/fake_thingsboard.dart';

/// Runs [body] and returns the lines it wrote to the console.
Future<List<String>> _consoleLinesOf(Future<void> Function() body) async {
  final lines = <String>[];
  await runZoned(
    body,
    zoneSpecification: ZoneSpecification(print: (self, parent, zone, line) => lines.add(line)),
  );
  return lines;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeGlobalManager globalManager;
  late FakeTbAuthStorageService storage;
  FakeTbConfigManager? config;

  setUp(() {
    globalManager = FakeGlobalManager.install();
    storage = FakeTbAuthStorageService();
  });

  tearDown(() async {
    FakeAssets.stop();
    await config?.disposeLifeCycle();
    config = null;
    await globalManager.reset();
  });

  /// Builds the manager which reaches the server named by [conf], and initializes it.
  ///
  /// The manager keeps the tokens of the user in the storage of the tests, unless
  /// [withoutStorage] says that the application keeps none.
  Future<TbNoAuthServerReqManager> aManager({
    String conf = aServerConf,
    bool withoutStorage = false,
  }) async {
    config = await FakeTbConfigManager.withContent(conf);

    final manager = TbNoAuthServerReqManager(
      storageServiceGetter: withoutStorage ? null : () => storage,
      confGetter: () => config!,
    );
    await manager.initLifeCycle();

    return manager;
  }

  group("TbNoAuthServerReqBuilder", () {
    test("depends on the configuration of the application and on the logger", () {
      final builder = TbNoAuthServerReqBuilder<FakeTbConfigManager, AbsAuthManager>();

      expect(builder.dependsOn(), [FakeTbConfigManager, LoggerManager]);
    });
  });

  group("TbNoAuthServerReqInMemoryBuilder", () {
    test("depends on the configuration of the application and on the logger", () {
      final builder = TbNoAuthServerReqInMemoryBuilder<FakeTbConfigManager>();

      expect(builder.dependsOn(), [FakeTbConfigManager, LoggerManager]);
    });

    test("leaves the tokens of the application alone when it keeps them itself", () async {
      config = await FakeTbConfigManager.withContent(aServerConf);
      globalGetIt().registerSingleton<FakeTbConfigManager>(config!);
      final tokens = AuthTokens(
        accessToken: AuthToken(raw: aJwtToken()),
        refreshToken: AuthToken(raw: aJwtToken(validFor: const Duration(days: 7))),
      );
      storage.storedTokens = tokens;

      final manager = await TbNoAuthServerReqInMemoryBuilder<FakeTbConfigManager>().asyncFactory();
      // The server can't be reached in the tests: the client forgets the user, as it does when the
      // network is down
      final refresh = await manager.refreshTokens(tokens.refreshToken!.raw);

      expect(refresh.isSuccess, isFalse);
      expect(storage.storedTokens, tokens);
      expect(storage.calls, isEmpty);
    });
  });

  group("TbNoAuthServerReqManager.initLifeCycle", () {
    test("gives up when the configuration names no server", () async {
      config = await FakeTbConfigManager.withContent("thingsboard:\n  port: 8080");

      final manager = TbNoAuthServerReqManager(
        storageServiceGetter: () => storage,
        confGetter: () => config!,
      );

      expect(manager.initLifeCycle, throwsA(isA<ActMissingConfigException>()));
    });

    test("reaches a server which is named without a port", () async {
      final manager = await aManager(conf: "thingsboard:\n  host: a.server");

      expect(manager.tbClient, isNotNull);
    });

    test("reaches a server which is named without TLS", () async {
      final manager = await aManager(conf: "thingsboard:\n  host: a.server\n  enableTls: false");

      expect(manager.tbClient, isNotNull);
    });

    test("hands the client the tokens the application keeps", () async {
      final manager = await aManager();

      await manager.tbClient.setUserFromJwtToken(aJwtToken(), aJwtToken(), null);

      expect(storage.storedTokens?.accessToken?.raw, manager.tbClient.getJwtToken());
      expect(storage.storedTokens?.refreshToken?.raw, manager.tbClient.getRefreshToken());
    });

    test("has the application forget its tokens when the client forgets the user", () async {
      storage.storedTokens = AuthTokens(
        accessToken: AuthToken(raw: aJwtToken()),
        refreshToken: AuthToken(raw: aJwtToken()),
      );
      final manager = await aManager();

      await manager.tbClient.setUserFromJwtToken(null, null, null);

      expect(storage.storedTokens?.accessToken, isNull);
      expect(storage.storedTokens?.refreshToken, isNull);
    });

    test("keeps no token when the application keeps none", () async {
      final manager = await aManager(withoutStorage: true);

      await manager.tbClient.setUserFromJwtToken(aJwtToken(), null, null);

      expect(storage.calls, isEmpty);
    });
  });

  group("TbNoAuthServerReqManager.request", () {
    test("answers what the server answered", () async {
      final manager = await aManager();

      final response = await manager.request((tbClient) async => "an answer");

      expect(response.status, RequestStatus.ok);
      expect(response.value, "an answer");
    });

    test("hands the client of the manager over to the request", () async {
      final manager = await aManager();

      final response = await manager.request((tbClient) async => tbClient);

      expect(response.value, same(manager.tbClient));
    });

    test("answers a login error when the token of the user expired", () async {
      final manager = await aManager();

      final response = await manager.request<String>(
        (tbClient) async => throw ThingsboardError(errorCode: ThingsBoardErrorCode.jwtTokenExpired),
      );

      expect(response.status, RequestStatus.loginError);
    });

    test("answers a login error when the server refuses to authenticate the user", () async {
      final manager = await aManager();

      final response = await manager.request<String>(
        (tbClient) async => throw ThingsboardError(errorCode: ThingsBoardErrorCode.authentication),
      );

      expect(response.status, RequestStatus.loginError);
    });

    test("answers a forbidden error when the server refuses the action to the user", () async {
      final manager = await aManager();

      final response = await manager.request<String>(
        (tbClient) async =>
            throw ThingsboardError(errorCode: ThingsBoardErrorCode.permissionDenied),
      );

      expect(response.status, RequestStatus.forbiddenError);
    });

    test("answers a global error when the server raises a generic error", () async {
      final manager = await aManager();

      final response = await manager.request<String>(
        (tbClient) async =>
            throw ThingsboardError(errorCode: ThingsBoardErrorCode.general, message: "an error"),
      );

      expect(response.status, RequestStatus.globalError);
    });

    test("answers a global error when the server can't be reached", () async {
      final manager = await aManager();

      // This is what the client throws when the socket fails
      final response = await manager.request<String>(
        (tbClient) async => throw ThingsboardError(
          errorCode: ThingsBoardErrorCode.general,
          message: "Unable to connect",
        ),
      );

      expect(response.status, RequestStatus.globalError);
    });

    test("answers a global error when the server refuses the request", () async {
      final manager = await aManager();

      final response = await manager.request<String>(
        (tbClient) async => throw ThingsboardError(errorCode: ThingsBoardErrorCode.itemNotFound),
      );

      expect(response.status, RequestStatus.globalError);
    });

    test("answers a global error when the request raises anything else", () async {
      final manager = await aManager();

      final response = await manager.request<String>(
        (tbClient) async => throw const FormatException("not an answer of the server"),
      );

      expect(response.status, RequestStatus.globalError);
      expect(response.value, isNull);
    });
  });

  group("TbNoAuthServerReqManager.refreshTokens", () {
    test("answers the tokens the client holds once the server refreshed them", () async {
      final manager = FakeNoAuthReqManager();
      final token = aJwtToken();
      final refreshToken = aJwtToken(validFor: const Duration(days: 7));
      when(() => manager.client.refreshJwtToken(refreshToken: "a refresh token"))
          .thenAnswer((_) async {
            when(manager.client.getJwtToken).thenReturn(token);
            when(manager.client.getRefreshToken).thenReturn(refreshToken);
          });

      final response = await manager.refreshTokens("a refresh token");

      expect(response.status, RequestStatus.ok);
      expect(response.value?.accessToken?.raw, token);
      expect(response.value?.refreshToken?.raw, refreshToken);
    });

    test("answers a login error when the server refused the refresh token", () async {
      final manager = FakeNoAuthReqManager()..answers.add(RequestStatus.loginError);

      final response = await manager.refreshTokens("a refresh token");

      expect(response.status, RequestStatus.loginError);
      expect(response.value, isNull);
    });

    test("tells a server it couldn't reach apart from a refusal of the refresh token", () async {
      // A network error reaches the manager as a global error, a refused token as a login error
      final unreachable = FakeNoAuthReqManager()..answers.add(RequestStatus.globalError);
      final refusing = FakeNoAuthReqManager()..answers.add(RequestStatus.loginError);

      final unreachableTokens = await unreachable.refreshTokens("a refresh token");
      final refusedTokens = await refusing.refreshTokens("a refresh token");
      expect(unreachableTokens, isNot(refusedTokens));
    });

    test("answers a global error when the client holds a token which isn't a JWT", () async {
      final manager = FakeNoAuthReqManager();
      when(() => manager.client.refreshJwtToken(refreshToken: any(named: "refreshToken")))
          .thenAnswer((_) async {});
      when(manager.client.getJwtToken).thenReturn("not a jwt");
      when(manager.client.getRefreshToken).thenReturn(null);

      final response = await manager.refreshTokens("a refresh token");

      expect(response.status, RequestStatus.globalError);
      expect(response.value, isNull);
    });
  });

  group("TbNoAuthServerReqManager.request level (RFL27)", () {
    test("logs at error level an error the server answers", () async {
      final manager = await aManager();

      final lines = await _consoleLinesOf(
        () => manager.request<String>(
          (tbClient) async => throw ThingsboardError(errorCode: ThingsBoardErrorCode.itemNotFound),
        ),
      );

      expect(lines.where((line) => line.contains("[error]")), hasLength(1));
    });

    test("logs at warning level the tokens the server refuses", () async {
      final manager = await aManager();

      final lines = await _consoleLinesOf(
        () => manager.request<String>(
          (tbClient) async =>
              throw ThingsboardError(errorCode: ThingsBoardErrorCode.authentication),
        ),
      );

      expect(lines.where((line) => line.contains("[warn]")), hasLength(1));
      expect(lines.where((line) => line.contains("[error]")), isEmpty);
    });
  });
}
