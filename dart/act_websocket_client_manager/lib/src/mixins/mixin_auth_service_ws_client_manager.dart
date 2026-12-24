// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_shared_auth/act_shared_auth.dart';
import 'package:act_websocket_client_manager/src/mixins/mixin_token_ws_client_manager.dart';
import 'package:meta/meta.dart';

/// This mixin can be used to authenticate the connection with the access token of the user
///
/// It has to be added after [MixinTokenWsClientManager], and the builder of the manager has to
/// depend on the authentication manager.
mixin MixinAuthServiceWsClientManager on MixinTokenWsClientManager {
  /// {@template act_websocket_client_manager.MixinAuthServiceWsClientManager.authGetter}
  /// This is the getter of the authentication manager
  /// {@endtemplate}
  @protected
  AbsAuthManager Function() get authGetter;

  /// {@macro act_websocket_client_manager.MixinTokenWsClientManager.getToken}
  ///
  /// The token is the access token of the user. It's an error when no user is signed in, or when
  /// the token has expired.
  @override
  Future<ResultWithRequiredValue<MixinResultStatus, String>> getToken() async {
    final tokensResult = await authGetter().authService.getTokens();
    if (tokensResult.isError) {
      return ResultWithRequiredValue(
        status: tokensResult.status,
        extraInfo: tokensResult.extraInfo,
      );
    }

    final accessToken = tokensResult.value?.accessToken;
    if (accessToken == null || !accessToken.isValid()) {
      return const BoolResultWithRequiredValue.error(
        extraInfo: "The user has no valid access token to authenticate the WebSocket with",
      );
    }

    return BoolResultWithRequiredValue.fromValue(value: accessToken.raw);
  }
}
