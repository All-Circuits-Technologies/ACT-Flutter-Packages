// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:amplify_auth_cognito/amplify_auth_cognito.dart';
import 'package:amplify_flutter/amplify_flutter.dart';

/// What a session of a test answers instead of the tokens Cognito signs.
const _noTokens = SessionExpiredException("A test has no tokens of its own");

/// The Cognito plugin of a cloud, which answers the session the test gave it.
///
/// `getAwsAuthSession` asks the plugin of Cognito itself, and not the authentication of the cloud,
/// so this is what stands in for it. It never opens a session with a server.
class FakeCognitoPlugin extends AmplifyAuthCognito {
  /// The number of times the session was asked for with its credentials refreshed.
  int refreshCount;

  /// The error the plugin throws instead of answering, when the test gave one.
  Object? error;

  /// Class constructor
  FakeCognitoPlugin() : refreshCount = 0, super();

  /// Counts the refreshes, then answers a session which carries no token, or throws the error the
  /// test gave.
  @override
  Future<CognitoAuthSession> fetchAuthSession({FetchAuthSessionOptions? options}) async {
    if (options?.forceRefresh ?? false) {
      refreshCount++;
    }

    final error = this.error;
    if (error != null) {
      Error.throwWithStackTrace(error, StackTrace.current);
    }

    return const CognitoAuthSession(
      isSignedIn: true,
      userPoolTokensResult: AuthResult.error(_noTokens),
      userSubResult: AuthResult.error(_noTokens),
      credentialsResult: AuthResult.error(_noTokens),
      identityIdResult: AuthResult.error(_noTokens),
    );
  }

  /// Adds the plugin to the authentication of the cloud.
  ///
  /// The categories of Amplify are shared by the whole test file, so the caller has to forget the
  /// plugins of the authentication once the test is over.
  static Future<FakeCognitoPlugin> install() async {
    final plugin = FakeCognitoPlugin();
    await Amplify.Auth.addPlugin(plugin, authProviderRepo: AmplifyAuthProviderRepository());

    return plugin;
  }
}
