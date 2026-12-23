// SPDX-FileCopyrightText: 2026 Dorian Benech <dorian.benech@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_oauth2_core/act_oauth2_core.dart';
import 'package:act_shared_auth/act_shared_auth.dart';
import 'package:act_tb_extender_auth/act_tb_extender_auth.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:act_thingsboard_client/act_thingsboard_client.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes/fake_tb_extender_app.dart';

/// The user the broker names beside the tokens it answers.
const _user = BrokerUser(tbUserId: "user-id", customerId: "customer-id", email: "ada@example.test");

/// A success payload of the broker which names that user.
const _successResponse = BrokerLoginResponse(
  tbToken: "tb-access",
  tbRefreshToken: "tb-refresh",
  expiresIn: 3600,
  user: _user,
);

/// The answer of a broker which accepted the login with [response].
ResultWithRequiredValue<BrokerAuthError, BrokerLoginResponse> _loginSuccess(
  BrokerLoginResponse response,
) => ResultWithRequiredValue(status: BrokerAuthError.success, value: response);

/// The answer of a broker which refused the login with [error].
ResultWithRequiredValue<BrokerAuthError, BrokerLoginResponse> _loginFailure(
  BrokerAuthError error,
) => ResultWithRequiredValue(status: error);

/// A token which never expires.
AuthToken _validToken(String raw) => AuthToken(raw: raw);

/// A token which expired an hour ago.
AuthToken _expiredToken(String raw) =>
    AuthToken(raw: raw, expiration: DateTime.now().toUtc().subtract(const Duration(hours: 1)));

/// The Keycloak configuration of an application whose realm is served over [issuer].
DefaultOAuth2Conf _conf(String? issuer) => DefaultOAuth2Conf(
  clientId: "a-client-id",
  issuer: issuer,
  discoveryUrl: null,
  providerUrlConf: null,
  scopes: const ["openid"],
  appAuthRedirectScheme: "com.example.app",
);

void main() {
  late FakeGlobalManager globalManager;
  late FakeKeycloakProvider provider;
  late FakeBrokerClient broker;
  late FakeAuthStorage storage;
  late FakeAuthStorage keycloakStorage;
  late RecordingTbRefresher refresher;

  setUp(() {
    globalManager = FakeGlobalManager.install();
    provider = FakeKeycloakProvider();
    broker = FakeBrokerClient();
    storage = FakeAuthStorage();
    keycloakStorage = FakeAuthStorage();
    refresher = RecordingTbRefresher();
  });

  tearDown(() => globalManager.reset());

  /// The service of an application whose Keycloak realm is served over [issuer], and which is told
  /// a session ended through [onSignOut].
  KeycloakTbAuthService aService({
    String? issuer = "https://keycloak.example.test/realms/a-realm",
    OnSignOut? onSignOut,
    FlutterAppAuth? appAuth,
    LogsHelper? parentLogsHelper,
  }) => KeycloakTbAuthService(
    keycloakProvider: provider,
    brokerClient: broker,
    keycloakStorageService: keycloakStorage,
    tbTokenRefresher: refresher.call,
    keycloakConfLoader: () => (issuer == null) ? null : _conf(issuer),
    appAuth: appAuth,
    onSignOut: onSignOut,
    parentLogsHelper: parentLogsHelper,
  );

  /// The same service, holding the ThingsBoard tokens of a previous run.
  Future<KeycloakTbAuthService> aSignedInService({AuthTokens? tokens, OnSignOut? onSignOut}) async {
    storage.stored = tokens;

    final service = aService(onSignOut: onSignOut);
    await service.setStorageService(storage);

    return service;
  }

  group("KeycloakTbAuthService.initLifeCycle", () {
    test("hands the provider the storage the Keycloak tokens are kept in", () async {
      final service = aService();

      await service.initLifeCycle();

      expect(provider.receivedStorage, same(keycloakStorage));
    });

    test("allows the insecure connections for a realm served over plain http", () async {
      const baseAppAuth = FlutterAppAuth();
      final service = aService(issuer: "http://10.0.0.1:8081/realms/a-realm", appAuth: baseAppAuth);

      await service.initLifeCycle();

      expect(provider.receivedAppAuth, isA<InsecureDevAppAuth>());
    });

    test("hands the library untouched for a realm served over https", () async {
      const baseAppAuth = FlutterAppAuth();
      final service = aService(appAuth: baseAppAuth);

      await service.initLifeCycle();

      expect(provider.receivedAppAuth, same(baseAppAuth));
    });

    test("hands the library untouched when no Keycloak configuration can be read", () async {
      const baseAppAuth = FlutterAppAuth();
      final service = aService(issuer: null, appAuth: baseAppAuth);

      await service.initLifeCycle();

      expect(provider.receivedAppAuth, same(baseAppAuth));
    });

    test("fails when the URL of the broker isn't configured", () async {
      broker = FakeBrokerClient(baseUrl: null);
      final service = aService();

      await expectLater(service.initLifeCycle(), throwsA(isA<ActMissingConfigException>()));
    });
  });

  group("KeycloakTbAuthService.disposeLifeCycle", () {
    test("disposes of the broker client", () async {
      final service = aService();
      await service.initLifeCycle();

      await service.disposeLifeCycle();

      expect(broker.disposeCallCount, 1);
    });

    test("leaves alone the broker client which failed to start", () async {
      broker = FakeBrokerClient(baseUrl: null);
      final service = aService();
      await expectLater(service.initLifeCycle(), throwsA(isA<ActMissingConfigException>()));

      await service.disposeLifeCycle();

      expect(broker.disposeCallCount, 0);
    });
  });

  group("KeycloakTbAuthService.authStatusStream", () {
    test("tells each status once, and the getter follows", () async {
      final service = aService();
      final pushed = <AuthStatus>[];
      service.authStatusStream.listen(pushed.add);
      storage.stored = AuthTokens(accessToken: _validToken("cached-access"));

      await service.setStorageService(storage);
      await service.setStorageService(storage);
      await service.signOut();
      await pumpEventQueue();

      expect(pushed, [AuthStatus.signedIn, AuthStatus.signedOut]);
      expect(service.authStatus, AuthStatus.signedOut);
    });

    test("ends once the service is disposed", () async {
      final service = aService();
      await service.initLifeCycle();
      final isDone = expectLater(service.authStatusStream, emitsDone);

      await service.disposeLifeCycle();

      await isDone;
    });
  });

  group("KeycloakTbAuthService.setStorageService", () {
    test("names the user of the tokens a previous run kept", () async {
      final kept = fakeJwt({
        "sub": "kept@example.test",
        "userId": "kept-user",
        "customerId": "kept-customer",
      });

      final service = await aSignedInService(tokens: AuthTokens(accessToken: _validToken(kept)));

      final userIdResult = await service.getCurrentUserId();
      expect(userIdResult.value, "kept-user");
      final emailAddress = await service.getEmailAddress();
      expect(emailAddress, "kept@example.test");
    });
  });

  group("KeycloakTbAuthService.signInUser", () {
    test("answers that it isn't supported rather than crashing", () async {
      final result = await aService().signInUser(username: "u", password: "p");

      expect(result.status, AuthSignInStatus.notSupportedYet);
    });
  });

  group("KeycloakTbAuthService.redirectToExternalUserSignIn", () {
    test("runs the Keycloak flow, exchanges at the broker and signs the user in", () async {
      provider.tokens = AuthTokens(accessToken: _validToken("kc-access"));
      broker.onLogin = (_) => _loginSuccess(_successResponse);
      final service = await aSignedInService();

      final result = await service.redirectToExternalUserSignIn();

      expect(result.status, AuthSignInStatus.done);
      expect(result.extra, _user);
      expect(service.authStatus, AuthStatus.signedIn);
      expect(broker.lastToken, "kc-access");
      expect(storage.stored?.accessToken?.raw, "tb-access");
      expect(storage.stored?.refreshToken?.raw, "tb-refresh");
      final userIdResult = await service.getCurrentUserId();
      expect(userIdResult.value, "user-id");
      final emailAddress = await service.getEmailAddress();
      expect(emailAddress, "ada@example.test");
    });

    test("hands the provider the parameters the application adds to the sign in", () async {
      provider.tokens = AuthTokens(accessToken: _validToken("kc-access"));
      broker.onLogin = (_) => _loginSuccess(_successResponse);
      final service = await aSignedInService();

      await service.redirectToExternalUserSignIn(additionalParameters: {"max_age": "300"});

      expect(provider.signInParameters, [
        {"max_age": "300"},
      ]);
    });

    test("answers a cancellation of the provider without calling the broker", () async {
      provider.redirectResult = const AuthSignInResult(status: AuthSignInStatus.sessionExpired);

      final result = await aService().redirectToExternalUserSignIn();

      expect(result.status, AuthSignInStatus.sessionExpired);
      expect(broker.loginCallCount, 0);
    });

    test("reads a broker which couldn't be reached as a network error", () async {
      provider.tokens = AuthTokens(accessToken: _validToken("kc-access"));
      broker.onLogin = (_) => _loginFailure(BrokerAuthError.network);
      final service = aService();

      final result = await service.redirectToExternalUserSignIn();

      expect(result.status, AuthSignInStatus.networkError);
      expect(service.authStatus, AuthStatus.signedOut);
      expect(provider.signOutCalled, isTrue);
    });

    test("reads a broker which refused the account as a generic error carrying it", () async {
      provider.tokens = AuthTokens(accessToken: _validToken("kc-access"));
      broker.onLogin = (_) => _loginFailure(BrokerAuthError.emailNotVerified);

      final result = await aService().redirectToExternalUserSignIn();

      expect(result.status, AuthSignInStatus.genericError);
      expect(
        result.extra,
        isA<ResultWithRequiredValue<BrokerAuthError, BrokerLoginResponse>>().having(
          (loginResult) => loginResult.status,
          "status",
          BrokerAuthError.emailNotVerified,
        ),
      );
      expect(provider.signOutCalled, isTrue, reason: "the next attempt must ask the credentials");
    });

    test("gives the tokens which aren't JWTs the lifetime the broker answered", () async {
      provider.tokens = AuthTokens(accessToken: _validToken("kc-access"));
      broker.onLogin = (_) => _loginSuccess(_successResponse);
      final service = await aSignedInService();

      await service.redirectToExternalUserSignIn();

      final expiration = storage.stored?.refreshToken?.expiration;
      expect(expiration, isNotNull);
      expect(expiration!.isBefore(DateTime.now().toUtc().add(const Duration(hours: 2))), isTrue);
    });

    test("answers the refusal of the broker even when Keycloak fails to end its session", () async {
      provider.tokens = AuthTokens(accessToken: _validToken("kc-access"));
      provider.signOutError = Exception("the page of the browser was closed");
      broker.onLogin = (_) => _loginFailure(BrokerAuthError.emailNotVerified);
      final service = aService();

      final result = await service.redirectToExternalUserSignIn();

      expect(result.status, AuthSignInStatus.genericError);
      expect(service.authStatus, AuthStatus.signedOut);
      final idpAccessToken = await service.getIdpAccessToken();
      expect(idpAccessToken, isNull);
    });
  });

  group("KeycloakTbAuthService.getTokens", () {
    test("answers the cached ThingsBoard token without refreshing anything", () async {
      final service = await aSignedInService(
        tokens: AuthTokens(
          accessToken: _validToken("cached-access"),
          refreshToken: _validToken("cached-refresh"),
        ),
      );

      final result = await service.getTokens();

      expect(result.value?.accessToken?.raw, "cached-access");
      expect(refresher.callCount, 0);
      expect(broker.loginCallCount, 0);
    });

    test("refreshes against ThingsBoard when the access token expired", () async {
      refresher.result = AuthTokens(
        accessToken: _validToken("fresh-access"),
        refreshToken: _validToken("fresh-refresh"),
      );
      final service = await aSignedInService(
        tokens: AuthTokens(
          accessToken: _expiredToken("old-access"),
          refreshToken: _validToken("tb-refresh"),
        ),
      );

      final result = await service.getTokens();

      expect(result.value?.accessToken?.raw, "fresh-access");
      expect(refresher.lastRefreshToken, "tb-refresh");
      expect(broker.loginCallCount, 0);
      expect(service.authStatus, AuthStatus.signedIn);
      expect(storage.stored?.accessToken?.raw, "fresh-access");
    });

    test("falls back to the Keycloak refresh and a new broker login", () async {
      refresher.result = null;
      provider.tokens = AuthTokens(accessToken: _validToken("kc-fresh"));
      broker.onLogin = (_) => _loginSuccess(_successResponse);
      final service = await aSignedInService(
        tokens: AuthTokens(
          accessToken: _expiredToken("old-access"),
          refreshToken: _validToken("tb-refresh"),
        ),
      );

      final result = await service.getTokens();

      expect(result.value?.accessToken?.raw, "tb-access");
      expect(refresher.callCount, 1);
      expect(broker.lastToken, "kc-fresh");
      expect(service.authStatus, AuthStatus.signedIn);
    });

    test("keeps the user signed in when ThingsBoard can't be reached", () async {
      // The network is down: neither ThingsBoard nor Keycloak answers
      refresher.failure = RequestStatus.globalError;
      provider.tokens = null;
      final service = await aSignedInService(
        tokens: AuthTokens(
          accessToken: _expiredToken("old-access"),
          refreshToken: _validToken("tb-refresh"),
        ),
      );

      final result = await service.getTokens();

      expect(result.isError, isTrue);
      expect(result.value, isNull);
      expect(service.authStatus, AuthStatus.signedIn);
      expect(broker.loginCallCount, 0);
      expect(storage.stored?.refreshToken?.raw, "tb-refresh");
    });

    test("reports an expired session when the Keycloak refresh is dead too", () async {
      refresher.result = null;
      provider.tokens = null;
      final service = await aSignedInService(
        tokens: AuthTokens(
          accessToken: _expiredToken("old-access"),
          refreshToken: _validToken("tb-refresh"),
        ),
      );

      final result = await service.getTokens();

      expect(result.isSuccess, isTrue);
      expect(result.value, isNull);
      expect(service.authStatus, AuthStatus.sessionExpired);
    });

    test("reports an expired session when the broker refuses the new login", () async {
      refresher.result = null;
      provider.tokens = AuthTokens(accessToken: _validToken("kc-fresh"));
      broker.onLogin = (_) => _loginFailure(BrokerAuthError.invalidToken);
      final service = await aSignedInService(
        tokens: AuthTokens(
          accessToken: _expiredToken("old-access"),
          refreshToken: _validToken("tb-refresh"),
        ),
      );

      final result = await service.getTokens();

      expect(result.isSuccess, isTrue);
      expect(result.value, isNull);
      expect(service.authStatus, AuthStatus.sessionExpired);
    });

    test("answers an error when the broker fails for a reason which may not last", () async {
      refresher.result = null;
      provider.tokens = AuthTokens(accessToken: _validToken("kc-fresh"));
      broker.onLogin = (_) => _loginFailure(BrokerAuthError.thingsboardUnavailable);
      final service = await aSignedInService(
        tokens: AuthTokens(
          accessToken: _expiredToken("old-access"),
          refreshToken: _validToken("tb-refresh"),
        ),
      );

      final result = await service.getTokens();

      expect(result.isError, isTrue);
      expect(result.value, isNull);
    });

    test("answers an error when the Keycloak provider fails to answer its tokens", () async {
      refresher.result = null;
      provider.providerFails = true;
      final service = await aSignedInService(
        tokens: AuthTokens(
          accessToken: _expiredToken("old-access"),
          refreshToken: _validToken("tb-refresh"),
        ),
      );

      final result = await service.getTokens();

      expect(result.isError, isTrue);
      expect(result.value, isNull);
      expect(broker.loginCallCount, 0);
    });

    test("answers a success without tokens when nobody signed in", () async {
      final service = await aSignedInService();
      final result = await service.getTokens();

      expect(result.isSuccess, isTrue);
      expect(result.value, isNull);
    });
  });

  group("KeycloakTbAuthService.getBrokerUser", () {
    test("answers the user the broker named at the login, names included", () async {
      const named = BrokerUser(
        tbUserId: "user-id",
        customerId: "customer-id",
        email: "ada@example.test",
        firstName: "Ada",
        lastName: "Lovelace",
      );
      provider.tokens = AuthTokens(accessToken: _validToken("kc-access"));
      broker.onLogin = (_) => _loginSuccess(
        const BrokerLoginResponse(
          tbToken: "tb-access",
          tbRefreshToken: "tb-refresh",
          expiresIn: 3600,
          user: named,
        ),
      );
      final service = await aSignedInService();

      await service.redirectToExternalUserSignIn();

      final brokerUser = await service.getBrokerUser();
      expect(brokerUser, named);
    });

    test("answers nothing while nobody signed in", () async {
      final service = await aSignedInService();
      final brokerUser = await service.getBrokerUser();
      expect(brokerUser, isNull);
    });
  });

  group("KeycloakTbAuthService.getIdpAccessToken", () {
    test("answers the raw Keycloak token of a signed in user", () async {
      provider.tokens = AuthTokens(accessToken: _validToken("kc-access"));

      final idpAccessToken = await aService().getIdpAccessToken();
      expect(idpAccessToken, "kc-access");
    });

    test("answers nothing when the user is signed out", () async {
      provider.tokens = null;

      final idpAccessToken = await aService().getIdpAccessToken();
      expect(idpAccessToken, isNull);
    });

    test("answers nothing when the Keycloak token expired", () async {
      provider.tokens = AuthTokens(accessToken: _expiredToken("kc-access"));

      final idpAccessToken = await aService().getIdpAccessToken();
      expect(idpAccessToken, isNull);
    });
  });

  group("KeycloakTbAuthService.signOut", () {
    test("asks nothing of the broker again when Keycloak didn't end its session", () async {
      provider.tokens = AuthTokens(accessToken: _validToken("kc-access"));
      provider.signOutAnswer = false;
      broker.onLogin = (_) => _loginSuccess(_successResponse);
      final service = await aSignedInService(
        tokens: AuthTokens(accessToken: _expiredToken("old-access")),
      );

      final isSignedOut = await service.signOut();
      expect(isSignedOut, isTrue);
      expect(service.authStatus, AuthStatus.signedOut);

      final tokensResult = await service.getTokens();
      expect(tokensResult.value, isNull);
      expect(broker.loginCallCount, 0);
    });

    test("signs the user out when ending the Keycloak session throws", () async {
      provider.signOutError = Exception("the page of the browser was closed");
      final service = await aSignedInService(
        tokens: AuthTokens(accessToken: _validToken("cached-access")),
      );

      final isSignedOut = await service.signOut();
      expect(isSignedOut, isTrue);
      expect(service.authStatus, AuthStatus.signedOut);
      expect(storage.stored, isNull);
    });

    test(
      "ends the Keycloak session, drops the ThingsBoard tokens and signs the user out",
      () async {
        final service = await aSignedInService(
          tokens: AuthTokens(
            accessToken: _validToken("cached-access"),
            refreshToken: _validToken("cached-refresh"),
          ),
        );
        final isSignedBeforeSignOut = await service.isUserSigned();
        expect(isSignedBeforeSignOut, isTrue);

        final result = await service.signOut();

        expect(result, isTrue);
        expect(provider.signOutCalled, isTrue);
        expect(storage.stored, isNull);
        expect(service.authStatus, AuthStatus.signedOut);
        final isSignedAfterSignOut = await service.isUserSigned();
        expect(isSignedAfterSignOut, isFalse);
      },
    );

    test(
      "says that the ThingsBoard tokens may still be stored when they couldn't be cleared",
      () async {
        var told = 0;
        final service = await aSignedInService(
          tokens: AuthTokens(accessToken: _validToken("cached-access")),
          onSignOut: () async => told++,
        );
        storage.isClearFailing = true;

        final isSignedOut = await service.signOut();
        expect(isSignedOut, isFalse);
        expect(service.authStatus, AuthStatus.signedOut);
        expect(told, 1);
      },
    );

    test(
      "says that the Keycloak tokens may still be stored when they couldn't be cleared",
      () async {
        final service = await aSignedInService(
          tokens: AuthTokens(accessToken: _validToken("cached-access")),
        );
        keycloakStorage.isClearFailing = true;

        final isSignedOut = await service.signOut();
        expect(isSignedOut, isFalse);
        expect(service.authStatus, AuthStatus.signedOut);
        expect(storage.stored, isNull);
      },
    );

    test("forgets the stored Keycloak tokens when ending the Keycloak session throws", () async {
      provider.signOutError = Exception("the page of the browser was closed");
      keycloakStorage.stored = AuthTokens(accessToken: _validToken("kc-access"));
      final service = await aSignedInService();

      await service.signOut();

      expect(keycloakStorage.stored, isNull);
    });

    test("tells the application that the session of its user ended", () async {
      var told = 0;
      final service = await aSignedInService(onSignOut: () async => told++);

      await service.signOut();

      expect(told, 1);
    });

    test("signs the user out all the same when the application asked to be told nothing", () async {
      final service = await aSignedInService();

      final isSignedOut = await service.signOut();
      expect(isSignedOut, isTrue);
      expect(service.authStatus, AuthStatus.signedOut);
    });
  });

  group("KeycloakTbAuthService.deleteAccount", () {
    // The sign out takes the same mutex as the deletion; therefore, this test hangs rather
    // than fails should the service ever call it from inside the protected section.
    test("erases the account, then signs the user out outside of the mutex", () async {
      provider.tokens = AuthTokens(accessToken: _validToken("kc-access"));
      var told = 0;
      final service = await aSignedInService(
        tokens: AuthTokens(
          accessToken: _validToken("cached-access"),
          refreshToken: _validToken("cached-refresh"),
        ),
        onSignOut: () async => told++,
      );

      final result = await service.deleteAccount();

      expect(result.status, AuthDeleteStatus.done);
      expect(broker.deleteCallCount, 1);
      expect(broker.lastToken, "kc-access");
      expect(provider.signOutCalled, isTrue);
      expect(storage.stored, isNull);
      expect(told, 1);
    });

    test("keeps the session when the broker refused the deletion", () async {
      provider.tokens = AuthTokens(accessToken: _validToken("kc-access"));
      broker.deleteStatus = BrokerAuthError.thingsboardUnavailable;
      final service = await aSignedInService();

      final result = await service.deleteAccount();

      expect(result.status, AuthDeleteStatus.genericError);
      expect(result.extra, BrokerAuthError.thingsboardUnavailable);
      expect(provider.signOutCalled, isFalse);
    });

    test("reads a broker which couldn't be reached as a network error", () async {
      provider.tokens = AuthTokens(accessToken: _validToken("kc-access"));
      broker.deleteStatus = BrokerAuthError.network;
      final service = await aSignedInService();

      final deleteResult = await service.deleteAccount();
      expect(deleteResult.status, AuthDeleteStatus.networkError);
    });

    test("doesn't call the broker without a Keycloak session in hand", () async {
      provider.tokens = null;
      final service = await aSignedInService();

      final result = await service.deleteAccount();

      expect(result.status, AuthDeleteStatus.genericError);
      expect(broker.deleteCallCount, 0);
      expect(provider.signOutCalled, isFalse);
    });
  });

  group("KeycloakTbAuthService.acceptTerms", () {
    test("hands the version to the broker and refreshes the Keycloak tokens", () async {
      provider.tokens = AuthTokens(accessToken: _validToken("kc-access"));
      final service = await aSignedInService();

      final isAccepted = await service.acceptTerms(version: "2026-09-16");
      expect(isAccepted, isTrue);
      expect(broker.lastToken, "kc-access");
      expect(broker.lastAcceptedVersion, "2026-09-16");
      expect(provider.refreshCalls, 1);
    });

    test("answers false and refreshes nothing when the broker refused", () async {
      provider.tokens = AuthTokens(accessToken: _validToken("kc-access"));
      broker.acceptTermsStatus = BrokerAuthError.keycloakUnavailable;
      final service = await aSignedInService();

      final isAccepted = await service.acceptTerms(version: "2026-09-16");
      expect(isAccepted, isFalse);
      expect(provider.refreshCalls, 0);
    });

    test("doesn't call the broker without a Keycloak session in hand", () async {
      provider.tokens = null;
      final service = await aSignedInService();

      final isAccepted = await service.acceptTerms(version: "2026-09-16");
      expect(isAccepted, isFalse);
      expect(broker.acceptTermsCallCount, 0);
      expect(provider.refreshCalls, 0);
    });

    test("answers true when the account is right and the refresh didn't follow", () async {
      provider.tokens = AuthTokens(accessToken: _validToken("kc-access"));
      provider.refreshAnswer = false;
      final service = await aSignedInService();

      final isAccepted = await service.acceptTerms(version: "2026-09-16");
      expect(isAccepted, isTrue);
      expect(provider.refreshCalls, 1);
    });
  });

  group("KeycloakTbAuthService logger", () {
    test("logs under a sub category of the logger of its parent", () async {
      final logs = FakeExternalLogger();
      final service = aService(parentLogsHelper: logs.buildHelper(category: "parent"));

      // The service logs before it is initialized
      await service.redirectToExternalUserSignIn();

      expect(logs.records, isNotEmpty);
      expect(logs.records.every((r) => r.categories.join() == "parentkeycloakTbAuth"), isTrue);
    });
  });

  group("KeycloakTbAuthService.redirectToExternalUserSignIn level (RFL27)", () {
    test("logs at error level a sign in which answered no valid access token", () async {
      final logs = FakeExternalLogger();
      final service = aService(parentLogsHelper: logs.buildHelper(category: "parent"));

      await service.redirectToExternalUserSignIn();

      expect(logs.recordsAtLevel(LogsLevel.error), hasLength(1));
    });
  });
}
