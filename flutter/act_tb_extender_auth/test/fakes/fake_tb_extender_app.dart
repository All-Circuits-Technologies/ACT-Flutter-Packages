// SPDX-FileCopyrightText: 2026 Dorian Benech <dorian.benech@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:convert';

import 'package:act_config_manager/act_config_manager.dart';
import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_local_storage_manager/act_local_storage_manager.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_oauth2_core/act_oauth2_core.dart';
import 'package:act_oauth2_keycloak/act_oauth2_keycloak.dart';
import 'package:act_shared_auth/act_shared_auth.dart';
import 'package:act_shared_auth_local_storage/act_shared_auth_local_storage.dart';
import 'package:act_tb_extender_auth/act_tb_extender_auth.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:act_thingsboard_client/act_thingsboard_client.dart';

/// Builds a token carrying [payload], the way Keycloak or ThingsBoard would.
///
/// The signature is not one: the package only ever reads the claims of a token.
String fakeJwt(Map<String, dynamic> payload) {
  String segment(Map<String, dynamic> content) =>
      base64Url.encode(utf8.encode(jsonEncode(content))).replaceAll("=", "");

  return "${segment({"alg": "RS256", "typ": "JWT"})}.${segment(payload)}.signature";
}

/// The folder the configuration of the application under test is read from.
const configPath = "assets/config/";

/// The configuration of an application which signs its users in through Keycloak and exchanges
/// their tokens at the broker.
class FakeTbExtenderConfig extends AbstractConfigManager
    with MixinStoresConf, MixinKeycloakOAuth2Conf, MixinAuthLocalStorageConf, MixinTbExtenderConf {
  /// Class constructor
  FakeTbExtenderConfig() : super(logger: const SilentLogger());

  /// Serves [content] as the configuration file of the application and returns the manager which
  /// reads it.
  ///
  /// The caller has to stop serving the assets and to dispose the manager once the test is over.
  static Future<FakeTbExtenderConfig> withContent(String content) async {
    FakeAssets.serve({"${configPath}default.yaml": content});

    final manager = FakeTbExtenderConfig();
    await manager.initLifeCycle();

    return manager;
  }
}

/// The properties of the application under test.
class FakeTbExtenderProperties extends AbstractPropertiesManager;

/// The secrets of that application, which hold its two sets of tokens.
class FakeTbExtenderSecrets extends AbstractSecretsManager
    with MixinAuthSecrets, MixinKeycloakAuthSecrets {
  /// Class constructor
  FakeTbExtenderSecrets({required super.propertiesGetter, required super.confGetter});
}

/// The tokens kept in memory rather than where the platform keeps its secrets.
class FakeAuthStorage with MixinAuthStorageService {
  /// The tokens the service stored, if it stored any.
  AuthTokens? stored;

  /// Whether the storage fails to clear what it keeps.
  bool isClearFailing;

  /// Class constructor
  FakeAuthStorage() : isClearFailing = false;

  /// {@macro act_shared_auth.MixinAuthStorageService.loadTokens}
  ///
  /// Gives the tokens kept in memory.
  @override
  Future<AuthTokens?> loadTokens() async => stored;

  /// {@macro act_shared_auth.MixinAuthStorageService.storeTokens}
  ///
  /// Keeps the tokens in memory.
  @override
  Future<bool> storeTokens({required AuthTokens tokens}) async {
    stored = tokens;
    return true;
  }

  /// {@macro act_shared_auth.MixinAuthStorageService.clearTokens}
  ///
  /// Forgets the tokens kept in memory, unless the test makes the storage fail.
  @override
  Future<bool> clearTokens() async {
    if (isClearFailing) {
      return false;
    }

    stored = null;

    return true;
  }
}

/// The Keycloak provider of the tests, which answers what a test hands it and records what the
/// service asked of it, rather than opening a browser.
class FakeKeycloakProvider extends AbsOAuth2ProviderService {
  /// The library the service handed the provider at init, if it was initialized.
  FlutterAppAuth? receivedAppAuth;

  /// The storage the service handed the provider, if it handed one.
  MixinAuthStorageService? receivedStorage;

  /// The parameters the service added to each sign in, in order; null for one which added none.
  final List<Map<String, String>?> signInParameters;

  /// The result the provider answers a sign in with.
  AuthSignInResult redirectResult;

  /// What the sign ins answer, one per call, before [redirectResult] takes over
  final List<AuthSignInResult> redirectResults;

  /// The Keycloak tokens the provider holds, null when its session is gone.
  AuthTokens? tokens;

  /// Whether the service ended the Keycloak session.
  bool signOutCalled;

  /// What the provider answers a sign out with, true when Keycloak ended its session.
  bool signOutAnswer;

  /// The error the provider raises on a sign out, if it raises one.
  Exception? signOutError;

  /// Whether the provider says it handed fresh tokens over when it was asked for some.
  bool refreshAnswer;

  /// The number of refreshes the service asked of the provider.
  int refreshCalls;

  /// Whether the provider fails to answer when it is asked for its tokens.
  bool providerFails;

  /// Class constructor
  FakeKeycloakProvider()
    : signInParameters = [],
      redirectResult = const AuthSignInResult(status: AuthSignInStatus.done),
      redirectResults = [],
      signOutCalled = false,
      signOutAnswer = true,
      refreshAnswer = true,
      refreshCalls = 0,
      providerFails = false,
      super(logsCategory: "fakeKeycloak");

  /// {@macro act_oauth2_google.AbsOAuth2ProviderService.getDefaultOAuth2Conf}
  ///
  /// Gives a configuration with a fixed client, issuer and scope.
  @override
  Future<DefaultOAuth2Conf> getDefaultOAuth2Conf() async => const DefaultOAuth2Conf(
    clientId: "a-client-id",
    issuer: "https://keycloak.example.test/realms/a-realm",
    discoveryUrl: null,
    providerUrlConf: null,
    scopes: ["openid"],
    appAuthRedirectScheme: "com.example.app",
  );

  /// Keeps the app auth it was given.
  @override
  Future<void> initProvider({
    required LogsHelper parentLogsHelper,
    required FlutterAppAuth appAuth,
  }) async => receivedAppAuth = appAuth;

  /// {@macro act_shared_auth.MixinAuthService.setStorageService}
  ///
  /// Keeps the storage service it was given.
  @override
  Future<void> setStorageService(MixinAuthStorageService? storageService) async =>
      receivedStorage = storageService;

  /// {@macro act_shared_auth.MixinAuthService.redirectToExternalUserSignIn}
  ///
  /// Records the additional parameters, then answers the next result the test lined up, or the
  /// default one.
  @override
  Future<AuthSignInResult> redirectToExternalUserSignIn({
    Map<String, String>? additionalParameters,
  }) async {
    signInParameters.add(additionalParameters);
    return redirectResults.isEmpty ? redirectResult : redirectResults.removeAt(0);
  }

  /// {@macro act_shared_auth.MixinAuthService.getTokens}
  ///
  /// Gives the tokens of the test: a forced refresh is counted, and fails when the test says so.
  @override
  Future<ResultWithBoolStatus<AuthTokens>> getTokens({bool forceRefresh = false}) async {
    if (providerFails) {
      return const ResultWithBoolStatus(status: BoolResultStatus.error);
    }

    if (!forceRefresh) {
      return ResultWithBoolStatus(status: BoolResultStatus.success, value: tokens);
    }

    refreshCalls++;
    return refreshAnswer
        ? ResultWithBoolStatus(status: BoolResultStatus.success, value: tokens)
        : const ResultWithBoolStatus(status: BoolResultStatus.error);
  }

  /// {@macro act_shared_auth.MixinAuthService.isUserSigned}
  ///
  /// The user is signed in as long as the provider holds tokens.
  @override
  Future<bool> isUserSigned() async => tokens != null;

  /// {@macro act_shared_auth.MixinAuthService.signOut}
  ///
  /// Forgets the tokens whatever the answer is, and throws the error of the test when it set one.
  @override
  Future<bool> signOut() async {
    signOutCalled = true;
    // Whatever Keycloak answers, the provider forgets its tokens: that is the contract of
    // act_oauth2_core
    tokens = null;

    if (signOutError != null) {
      throw signOutError!;
    }

    return signOutAnswer;
  }
}

/// The broker of the tests, which answers what a test hands it and records the calls it received.
class FakeBrokerClient extends TbExtenderBrokerClient {
  /// The answer the broker gives a login, the failure of an unknown error when a test gives none.
  ResultWithRequiredValue<BrokerAuthError, BrokerLoginResponse> Function(String idpAccessToken)?
  onLogin;

  /// The number of logins the service asked of the broker.
  int loginCallCount;

  /// The Keycloak token of the last call the broker received.
  String? lastToken;

  /// The status the broker answers a deletion with, a success by default.
  BrokerAuthError deleteStatus;

  /// What the deletions answer, one per call, before [deleteStatus] takes over
  final List<BrokerAuthError> deleteStatuses;

  /// The number of deletions the service asked of the broker.
  int deleteCallCount;

  /// The status the broker answers a terms acceptance with, a success by default.
  BrokerAuthError acceptTermsStatus;

  /// The number of terms acceptances the service asked of the broker.
  int acceptTermsCallCount;

  /// The version of the last terms acceptance the broker received.
  String? lastAcceptedVersion;

  /// The number of times the service disposed of the client.
  int disposeCallCount;

  /// Class constructor
  ///
  /// [baseUrl] is the URL the client reads when it is initialized, null when the application didn't
  /// configure it.
  FakeBrokerClient({String? baseUrl = "https://broker.example.test"})
    : loginCallCount = 0,
      deleteStatus = BrokerAuthError.success,
      deleteStatuses = [],
      deleteCallCount = 0,
      acceptTermsStatus = BrokerAuthError.success,
      acceptTermsCallCount = 0,
      disposeCallCount = 0,
      super(baseUrlGetter: () => baseUrl);

  /// Counts the call and records the token, then answers what the test set, or an unknown error.
  @override
  Future<ResultWithRequiredValue<BrokerAuthError, BrokerLoginResponse>> login(
    String idpAccessToken,
  ) async {
    loginCallCount++;
    lastToken = idpAccessToken;

    return onLogin?.call(idpAccessToken) ??
        const ResultWithRequiredValue(status: BrokerAuthError.unknown);
  }

  /// Counts the call and records the token, then answers the next status the test lined up, or the
  /// default one.
  @override
  Future<BrokerAuthError> deleteAccount(String idpAccessToken) async {
    deleteCallCount++;
    lastToken = idpAccessToken;

    return deleteStatuses.isEmpty ? deleteStatus : deleteStatuses.removeAt(0);
  }

  /// Counts the call and records the token and the version, then answers what the test set.
  @override
  Future<BrokerAuthError> acceptTerms(String idpAccessToken, {required String version}) async {
    acceptTermsCallCount++;
    lastToken = idpAccessToken;
    lastAcceptedVersion = version;

    return acceptTermsStatus;
  }

  /// {@macro act_foundation.MixinWithLifeCycleDispose.disposeLifeCycle}
  ///
  /// Counts the disposals.
  @override
  Future<void> disposeLifeCycle() async {
    disposeCallCount++;

    return super.disposeLifeCycle();
  }
}

/// The refresh of the ThingsBoard tokens, which answers what a test hands it and records its
/// calls.
class RecordingTbRefresher {
  /// The tokens the refresh answers; without them, the refresh fails with [failure].
  AuthTokens? result;

  /// Why the refresh fails when it has no [result]: ThingsBoard refused the refresh token, unless
  /// the test says otherwise.
  RequestStatus failure;

  /// The number of refreshes the service asked.
  int callCount;

  /// The refresh token of the last call.
  String? lastRefreshToken;

  /// Class constructor
  RecordingTbRefresher() : failure = RequestStatus.loginError, callCount = 0;

  /// Refresh the ThingsBoard tokens with the given [tbRefreshToken].
  Future<ResultWithStatus<RequestStatus, AuthTokens>> call(String tbRefreshToken) async {
    callCount++;
    lastRefreshToken = tbRefreshToken;

    return ResultWithStatus(status: (result == null) ? failure : RequestStatus.ok, value: result);
  }
}
