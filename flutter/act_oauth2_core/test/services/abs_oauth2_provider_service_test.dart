// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_oauth2_core/act_oauth2_core.dart';
import 'package:act_shared_auth/act_shared_auth.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:flutter_appauth/flutter_appauth.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes/fake_oauth2.dart';

/// The configuration of the provider the tests sign their users in with.
const _conf = DefaultOAuth2Conf(
  clientId: "aClient",
  issuer: "https://a.provider",
  discoveryUrl: null,
  providerUrlConf: null,
  scopes: ["openid"],
  appAuthRedirectScheme: "com.example.app",
);

/// The configuration of [_conf], for an application which wants the single sign on of the browser
const _sharedSessionConf = DefaultOAuth2Conf(
  clientId: "aClient",
  issuer: "https://a.provider",
  discoveryUrl: null,
  providerUrlConf: null,
  scopes: ["openid"],
  appAuthRedirectScheme: "com.example.app",
  ephemeralSession: false,
);

/// A token which is still valid.
final _validToken = AuthToken(raw: "a token", expiration: DateTime.now().toUtc().add(_anHour));

/// A token which has expired.
final _expiredToken = AuthToken(
  raw: "an old token",
  expiration: DateTime.now().toUtc().subtract(_anHour),
);

/// The time a token of the tests is valid for.
const _anHour = Duration(hours: 1);

/// The answer of a provider which signed the user in.
AuthorizationTokenResponse _authorized({
  String? accessToken = "a token",
  String? refreshToken = "a refresh token",
  String? idToken = "an id token",
}) => AuthorizationTokenResponse(
  accessToken,
  refreshToken,
  DateTime.now().toUtc().add(_anHour),
  idToken,
  "Bearer",
  const ["openid"],
  const {},
  const {},
);

/// The answer of a provider which handed a token over.
TokenResponse _tokens({String? accessToken = "another token", String? refreshToken}) =>
    TokenResponse(
      accessToken,
      refreshToken,
      DateTime.now().toUtc().add(_anHour),
      "an id token",
      "Bearer",
      const ["openid"],
      const {},
    );

/// Expects [result] to say that no user is signed in: a success which holds no tokens.
void expectSignedOut(ResultWithBoolStatus<AuthTokens> result) {
  expect(result.isSuccess, isTrue);
  expect(result.value, isNull);
}

void main() {
  late FakeGlobalManager globalManager;
  late FakeExternalLogger logs;
  late FakeAppAuth appAuth;

  setUp(() {
    globalManager = FakeGlobalManager.install();
    logs = FakeExternalLogger();
    appAuth = FakeAppAuth();
  });

  tearDown(() => globalManager.reset());

  /// The service of an application which signs its users in through a provider.
  Future<FakeOAuth2Service> aService({
    FakeTokensStorage? storage,
    DefaultOAuth2Conf conf = _conf,
  }) async {
    final service = FakeOAuth2Service(conf: conf);
    await service.initProvider(
      parentLogsHelper: logs.buildHelper(category: "auth"),
      appAuth: appAuth,
    );
    addTearDown(service.disposeLifeCycle);

    if (storage != null) {
      await service.setStorageService(storage);
    }

    return service;
  }

  group("AbsOAuth2ProviderService.initProvider", () {
    test("logs under the category of the provider", () async {
      final service = await aService();

      expect(service.logCategories, ["auth", "aProvider"]);
    });

    test("starts with a user who is signed out", () async {
      final service = await aService();

      expect(service.authStatus, AuthStatus.signedOut);
      final isSigned = await service.isUserSigned();
      expect(isSigned, isFalse);
    });
  });

  group("AbsOAuth2ProviderService.setStorageService", () {
    test("takes the tokens which were kept for the user", () async {
      final storage = FakeTokensStorage(tokens: AuthTokens(accessToken: _validToken));

      final service = await aService(storage: storage);

      final isSigned = await service.isUserSigned();
      expect(isSigned, isTrue);
      final tokensResult = await service.getTokens();
      expect(tokensResult.value?.accessToken, _validToken);
    });

    test("keeps the tokens of the run over the ones which were kept", () async {
      final service = await aService();
      appAuth.authorizationAnswer = _authorized();
      await service.redirectToExternalUserSignIn();
      final storage = FakeTokensStorage(tokens: AuthTokens(accessToken: _expiredToken));

      await service.setStorageService(storage);

      expect(storage.tokens?.accessToken?.raw, "a token");
    });

    test("reads nothing from a storage which kept no token", () async {
      final service = await aService(storage: FakeTokensStorage());

      final tokensResult = await service.getTokens();
      expectSignedOut(tokensResult);
    });

    test("forgets the storage of the tokens when it is given none", () async {
      final storage = FakeTokensStorage(tokens: AuthTokens(accessToken: _validToken));
      final service = await aService(storage: storage);

      await service.setStorageService(null);

      expect(service.storageService, isNull);
    });
  });

  group("AbsOAuth2ProviderService, the redirect URLs the application names", () {
    /// The service of an application which names the URLs its provider sends the user back to.
    Future<FakeOAuth2Service> aNamingService({
      required String redirectUrl,
      String? postLogoutRedirectUrl,
    }) async {
      final service = FakeOAuth2Service(
        conf: _conf,
        redirectUrl: redirectUrl,
        postLogoutRedirectUrl: postLogoutRedirectUrl,
      );
      await service.initProvider(
        parentLogsHelper: logs.buildHelper(category: "auth"),
        appAuth: appAuth,
      );
      addTearDown(service.disposeLifeCycle);

      return service;
    }

    test("sends the user back to the URL the application named, sign out included", () async {
      final service = await aNamingService(redirectUrl: "com.example.app://oauth2redirect");
      appAuth.authorizationAnswer = _authorized();

      await service.redirectToExternalUserSignIn();
      await service.signOut();

      expect(appAuth.authorizations.single.redirectUrl, "com.example.app://oauth2redirect");
      expect(appAuth.endSessions.single.postLogoutRedirectUrl, "com.example.app://oauth2redirect");
    });

    test("sends the user back to the sign out URL the application named for it", () async {
      final service = await aNamingService(
        redirectUrl: "com.example.app://oauth2redirect",
        postLogoutRedirectUrl: "com.example.app://signedout",
      );
      appAuth.authorizationAnswer = _authorized();
      await service.redirectToExternalUserSignIn();

      await service.signOut();

      expect(appAuth.endSessions.single.postLogoutRedirectUrl, "com.example.app://signedout");
    });
  });

  group("AbsOAuth2ProviderService.redirectToExternalUserSignIn", () {
    test("signs the user in through the provider", () async {
      final service = await aService();
      appAuth.authorizationAnswer = _authorized();

      final result = await service.redirectToExternalUserSignIn();

      expect(result.status, AuthSignInStatus.done);
      expect(service.authStatus, AuthStatus.signedIn);
    });

    test("asks the provider for the client and the scopes of the application", () async {
      final service = await aService();
      appAuth.authorizationAnswer = _authorized();

      await service.redirectToExternalUserSignIn();

      final request = appAuth.authorizations.single;
      expect(request.clientId, "aClient");
      expect(request.issuer, "https://a.provider");
      expect(request.scopes, ["openid"]);
      expect(request.redirectUrl, "com.example.app:/oauthredirect");
    });

    test("hands the provider the parameters the application adds to the sign in", () async {
      final service = await aService();
      appAuth.authorizationAnswer = _authorized();

      await service.redirectToExternalUserSignIn(additionalParameters: {"max_age": "300"});

      expect(appAuth.authorizations.single.additionalParameters, {"max_age": "300"});
    });

    test("opens the provider in an ephemeral session by default", () async {
      final service = await aService();
      appAuth.authorizationAnswer = _authorized();

      await service.redirectToExternalUserSignIn();

      expect(
        appAuth.authorizations.single.externalUserAgent,
        ExternalUserAgent.ephemeralAsWebAuthenticationSession,
      );
    });

    test("opens the provider in the session of the browser when the conf asks for it", () async {
      final service = await aService(conf: _sharedSessionConf);
      appAuth.authorizationAnswer = _authorized();

      await service.redirectToExternalUserSignIn();

      expect(
        appAuth.authorizations.single.externalUserAgent,
        ExternalUserAgent.asWebAuthenticationSession,
      );
    });

    test("keeps the tokens the provider handed over", () async {
      final storage = FakeTokensStorage();
      final service = await aService(storage: storage);
      appAuth.authorizationAnswer = _authorized();

      final result = await service.redirectToExternalUserSignIn();

      expect((result.extra! as AuthTokens).accessToken?.raw, "a token");
      expect(storage.tokens?.refreshToken?.raw, "a refresh token");
    });

    test("tells the application that the user is signed in", () async {
      final service = await aService();
      appAuth.authorizationAnswer = _authorized();

      final pushed = expectLater(service.authStatusStream, emits(AuthStatus.signedIn));
      await service.redirectToExternalUserSignIn();

      await pushed;
    });

    test("tells each status once, and the getter follows", () async {
      final service = await aService();
      appAuth.authorizationAnswer = _authorized();
      final pushed = <AuthStatus>[];
      service.authStatusStream.listen(pushed.add);

      await service.redirectToExternalUserSignIn();
      await service.redirectToExternalUserSignIn();
      await service.signOut();
      await pumpEventQueue();

      expect(pushed, [AuthStatus.signedIn, AuthStatus.signedOut]);
      expect(service.authStatus, AuthStatus.signedOut);
    });

    test("ends once the provider is disposed", () async {
      final service = await aService();
      final isDone = expectLater(service.authStatusStream, emitsDone);

      await service.disposeLifeCycle();

      await isDone;
    });

    test("asks for a token when the provider only handed a refresh one over", () async {
      final service = await aService();
      appAuth.authorizationAnswer = _authorized(accessToken: null);
      appAuth.tokenAnswer = _tokens();

      final result = await service.redirectToExternalUserSignIn();

      expect(result.status, AuthSignInStatus.done);
      expect(appAuth.tokenRequests.single.refreshToken, "a refresh token");
      final tokensResult = await service.getTokens();
      expect(tokensResult.value?.accessToken?.raw, "another token");
    });

    test("gives up when the provider hands no token over at all", () async {
      final service = await aService();
      appAuth.authorizationAnswer = _authorized(accessToken: null, refreshToken: null);

      final result = await service.redirectToExternalUserSignIn();

      expect(result.status, AuthSignInStatus.genericError);
      expect(service.authStatus, AuthStatus.signedOut);
    });

    test("ends the session of a user who gave the sign in up", () async {
      final service = await aService();
      appAuth.authorizationError = FlutterAppAuthUserCancelledException(
        code: "authorize",
        message: "the user cancelled",
        platformErrorDetails: FlutterAppAuthPlatformErrorDetails(),
      );

      final result = await service.redirectToExternalUserSignIn();

      expect(result.status, AuthSignInStatus.sessionExpired);
    });

    test("gives up when the provider refused to sign the user in", () async {
      final service = await aService();
      appAuth.authorizationError = Exception("the provider is not there");

      final result = await service.redirectToExternalUserSignIn();

      expect(result.status, AuthSignInStatus.genericError);
    });
  });

  group("AbsOAuth2ProviderService.signOut", () {
    test("ends the session of the user at the provider", () async {
      final storage = FakeTokensStorage();
      final service = await aService(storage: storage);
      appAuth.authorizationAnswer = _authorized();
      await service.redirectToExternalUserSignIn();

      final isSignedOut = await service.signOut();
      expect(isSignedOut, isTrue);
      expect(appAuth.endSessions.single.idTokenHint, "an id token");
      expect(appAuth.endSessions.single.postLogoutRedirectUrl, "com.example.app:/");
    });

    test("ends the session in the browser the user signed in with", () async {
      for (final (conf, agent) in [
        (_conf, ExternalUserAgent.ephemeralAsWebAuthenticationSession),
        (_sharedSessionConf, ExternalUserAgent.asWebAuthenticationSession),
      ]) {
        appAuth = FakeAppAuth();
        final service = await aService(storage: FakeTokensStorage(), conf: conf);
        appAuth.authorizationAnswer = _authorized();
        await service.redirectToExternalUserSignIn();

        await service.signOut();

        expect(appAuth.endSessions.single.externalUserAgent, agent);
      }
    });

    test("forgets the tokens of the user", () async {
      final storage = FakeTokensStorage();
      final service = await aService(storage: storage);
      appAuth.authorizationAnswer = _authorized();
      await service.redirectToExternalUserSignIn();

      await service.signOut();

      final tokensResult = await service.getTokens();
      expectSignedOut(tokensResult);
      expect(storage.tokens, isNull);
      expect(storage.clearCount, 1);
      expect(service.authStatus, AuthStatus.signedOut);
    });

    test("says that the tokens may still be stored when the storage couldn't clear them", () async {
      final storage = FakeTokensStorage();
      final service = await aService(storage: storage);
      appAuth.authorizationAnswer = _authorized();
      await service.redirectToExternalUserSignIn();
      storage.isClearFailing = true;

      final isSignedOut = await service.signOut();
      expect(isSignedOut, isFalse);

      expect(service.authStatus, AuthStatus.signedOut);
      final tokensResult = await service.getTokens();
      expectSignedOut(tokensResult);
    });

    test("forgets the tokens and signs the user out when the provider refused to end the "
        "session", () async {
      final storage = FakeTokensStorage();
      final service = await aService(storage: storage);
      appAuth.authorizationAnswer = _authorized();
      await service.redirectToExternalUserSignIn();
      appAuth.endSessionError = Exception("the browser page was closed");

      final isSignedOut = await service.signOut();
      expect(isSignedOut, isFalse);

      expect(service.authStatus, AuthStatus.signedOut);
      expect(storage.tokens, isNull);
      final tokensResult = await service.getTokens();
      expectSignedOut(tokensResult);
      final isSigned = await service.isUserSigned();
      expect(isSigned, isFalse);
      expect(appAuth.tokenRequests, isEmpty, reason: "nothing may sign the user in silently");
    });
  });

  group("AbsOAuth2ProviderService.isUserSigned", () {
    test("says that a user whose token is still valid is signed in", () async {
      final service = await aService(
        storage: FakeTokensStorage(tokens: AuthTokens(accessToken: _validToken)),
      );

      final isSigned = await service.isUserSigned();
      expect(isSigned, isTrue);
    });

    test("says that a user whose refresh token is still valid is signed in", () async {
      final service = await aService(
        storage: FakeTokensStorage(
          tokens: AuthTokens(accessToken: _expiredToken, refreshToken: _validToken),
        ),
      );

      final isSigned = await service.isUserSigned();
      expect(isSigned, isTrue);
    });

    test("signs out a user whose tokens have all expired", () async {
      final service = await aService(
        storage: FakeTokensStorage(
          tokens: AuthTokens(accessToken: _expiredToken, refreshToken: _expiredToken),
        ),
      );

      final isSigned = await service.isUserSigned();
      expect(isSigned, isFalse);
      expect(service.authStatus, AuthStatus.signedOut);
    });
  });

  group("AbsOAuth2ProviderService.getTokens", () {
    test("gives back the tokens of a user whose token is still valid", () async {
      final service = await aService(
        storage: FakeTokensStorage(tokens: AuthTokens(accessToken: _validToken)),
      );

      final tokensResult = await service.getTokens();
      expect(tokensResult.value?.accessToken, _validToken);
      expect(appAuth.tokenRequests, isEmpty);
    });

    test("asks the provider for a token with the refresh token of the user", () async {
      final storage = FakeTokensStorage(
        tokens: AuthTokens(accessToken: _expiredToken, refreshToken: _validToken),
      );
      final service = await aService(storage: storage);
      appAuth.tokenAnswer = _tokens();

      final result = await service.getTokens();

      expect(result.isSuccess, isTrue);
      expect(result.value?.accessToken?.raw, "another token");
      expect(appAuth.tokenRequests.single.refreshToken, "a token");
      expect(storage.tokens?.accessToken?.raw, "another token");
    });

    test("gives back a success without tokens when the refresh token has expired too", () async {
      final service = await aService(
        storage: FakeTokensStorage(
          tokens: AuthTokens(accessToken: _expiredToken, refreshToken: _expiredToken),
        ),
      );

      final tokensResult = await service.getTokens();
      expectSignedOut(tokensResult);
      expect(appAuth.tokenRequests, isEmpty);
    });

    test("gives back an error when the provider refused to hand a token over", () async {
      final service = await aService(
        storage: FakeTokensStorage(
          tokens: AuthTokens(accessToken: _expiredToken, refreshToken: _validToken),
        ),
      );
      appAuth.tokenError = Exception("the provider is not there");

      final result = await service.getTokens();

      expect(result.isError, isTrue);
      expect(result.value, isNull);
    });
  });

  group("AbsOAuth2ProviderService.getTokens with forceRefresh", () {
    test("refreshes the tokens on demand while the access token is still valid", () async {
      final service = await aService();
      appAuth.authorizationAnswer = _authorized();
      await service.redirectToExternalUserSignIn();
      appAuth.tokenAnswer = _tokens(refreshToken: "a newer refresh token");

      final tokensResult = await service.getTokens(forceRefresh: true);
      final tokens = tokensResult.value;

      expect(tokens?.accessToken?.raw, "another token");
      expect(appAuth.tokenRequests.single.refreshToken, "a refresh token");
    });

    test(
      "answers a success without tokens and asks nothing without a valid refresh token",
      () async {
        final service = await aService();

        final tokensResult = await service.getTokens(forceRefresh: true);
        expectSignedOut(tokensResult);
        expect(appAuth.tokenRequests, isEmpty);
      },
    );
  });

  group("AbsOAuth2ProviderService token response logger", () {
    test("logs the token response it cannot read under the category of the provider", () async {
      final service = await aService();
      appAuth.authorizationAnswer = _authorized(accessToken: null, refreshToken: null);

      await service.redirectToExternalUserSignIn();

      expect(logs.records.map((record) => record.categories.join("/")), contains("auth/aProvider"));
    });

    test("logs the refresh it starts under the category of the provider", () async {
      final service = await aService();
      appAuth.authorizationAnswer = _authorized(accessToken: null);
      appAuth.tokenAnswer = _tokens();

      await service.redirectToExternalUserSignIn();

      expect(logs.records.map((record) => record.categories.join("/")), contains("auth/aProvider"));
    });
  });

  group("AbsOAuth2ProviderService token response level (RFL27)", () {
    test("logs at error level that the provider answered without access token", () async {
      final service = await aService();
      appAuth.authorizationAnswer = _authorized(accessToken: null, refreshToken: null);

      await service.redirectToExternalUserSignIn();

      expect(logs.recordsAtLevel(LogsLevel.error), hasLength(1));
    });
  });

  group("AbsOAuth2ProviderService.signInUser", () {
    test("refuses to sign a user in with a password, which a provider owns", () async {
      final service = await aService();

      expect(
        () => service.signInUser(username: "a user", password: "a password"),
        throwsA(isA<Error>()),
      );
    });
  });
}
