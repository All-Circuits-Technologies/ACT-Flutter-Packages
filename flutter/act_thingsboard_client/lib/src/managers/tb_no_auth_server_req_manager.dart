// SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_dart_utility/act_dart_utility.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_http_client_manager/act_http_client_manager.dart';
import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_shared_auth/act_shared_auth.dart';
import 'package:act_thingsboard_client/src/act_tb_storage.dart';
import 'package:act_thingsboard_client/src/constants/tb_constants.dart' as tb_constants;
import 'package:act_thingsboard_client/src/mixins/mixin_thingsboard_conf.dart';
import 'package:thingsboard_client/thingsboard_client.dart';

/// The base of the builders of the [TbNoAuthServerReqManager] class
///
/// It builds the manager with the `storageServiceGetter` its subclass gives.
abstract class _AbsTbNoAuthServerReqBuilder<C extends MixinThingsboardConf>
    extends AbsLifeCycleFactory<TbNoAuthServerReqManager> {
  /// Class constructor
  ///
  /// [storageServiceGetter] is where the created ThingsboardClient keeps its tokens; when it's
  /// null, the client keeps them in memory only.
  _AbsTbNoAuthServerReqBuilder({required MixinAuthStorageService? Function()? storageServiceGetter})
    : super(
        () => TbNoAuthServerReqManager(
          storageServiceGetter: storageServiceGetter,
          confGetter: globalGetIt().get<C>,
        ),
      );

  /// {@macro act_life_cycle.AbsLifeCycleFactory.dependsOn}
  @override
  Iterable<Type> dependsOn() => [C, LoggerManager];
}

/// This is the builder of the [TbNoAuthServerReqManager] class
///
/// The [TbNoAuthServerReqManager] doesn't depend on [AbsAuthManager], it only passes the
/// `storageService` to the created ThingsboardClient.
///
/// The client writes its tokens in that storage, and forgets them there each time a refresh fails,
/// even when the network is only down: when the auth service of [A] keeps the ThingsBoard tokens
/// in its storage itself, use [TbNoAuthServerReqInMemoryBuilder] instead.
class TbNoAuthServerReqBuilder<C extends MixinThingsboardConf, A extends AbsAuthManager>
    extends _AbsTbNoAuthServerReqBuilder<C> {
  /// Class constructor
  TbNoAuthServerReqBuilder()
    : super(storageServiceGetter: () => globalGetIt().get<A>().storageService);
}

/// This is the builder of a [TbNoAuthServerReqManager] whose ThingsboardClient keeps its tokens in
/// memory only
///
/// Use it when the auth service keeps the ThingsBoard tokens in its storage itself: a failed
/// refresh of the client then leaves them alone.
class TbNoAuthServerReqInMemoryBuilder<C extends MixinThingsboardConf>
    extends _AbsTbNoAuthServerReqBuilder<C> {
  /// Class constructor
  TbNoAuthServerReqInMemoryBuilder() : super(storageServiceGetter: null);
}

/// This manager is helpful to requests the Thingsboard server without authentication.
///
/// The manager creates the [ThingsboardClient] to use.
///
/// It's helpful to call Thingsboard requests which doesn't depend on authentication.
class TbNoAuthServerReqManager extends AbsWithLifeCycle {
  /// This is the log category used with the manager, a sub category of the Thingsboard one
  static const _loggerCategory = "noAuth";

  /// The [ThingsboardClient] used to request Thingsboard
  late final ThingsboardClient _tbClient;

  /// The logs helper linked to the manager
  late final LogsHelper _logsHelper;

  /// This is the thingsboard storage used with [_tbClient]
  final ActTbStorage _tbStorage;

  /// The method is used to get the wanted Thingsboard conf
  final MixinThingsboardConf Function() _confGetter;

  /// Getter to get the linked [ThingsboardClient]
  ThingsboardClient get tbClient => _tbClient;

  /// Class constructor
  TbNoAuthServerReqManager({
    required MixinAuthStorageService? Function()? storageServiceGetter,
    required this._confGetter,
  }) : _tbStorage = ActTbStorage(storageServiceGetter: storageServiceGetter);

  /// Init the service
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    _logsHelper = LogsHelper(category: tb_constants.getTbLogCategory(subCategory: _loggerCategory));

    final confManager = _confGetter();
    final hostname = confManager.tbHostname.load();
    final port = confManager.tbPort.load();
    final enableTls = confManager.tbEnableTls.load();

    if (hostname == null) {
      const configName = "Thingsboard hostname";
      _logsHelper.e("The configuration value: $configName, is missing or hasn't been given");
      throw ActMissingConfigException(configName);
    }

    final scheme = enableTls ? UriUtility.httpsScheme : UriUtility.httpScheme;
    final uri = Uri(port: port, host: hostname, scheme: scheme);

    _tbClient = ThingsboardClient(uri.toString(), storage: _tbStorage);

    _logsHelper.i("Initialize connection to thingsboard service at url: $uri");
  }

  /// The method allows to call Thingsboard request and catches the error throwing from it for
  /// returning [RequestStatus] information
  ///
  /// The method doesn't manage the reconnection and/or getting of user tokens
  Future<ResultWithStatus<RequestStatus, T>> request<T>(
    tb_constants.TbRequestToCall<T> requestToCall,
  ) async {
    var status = RequestStatus.ok;
    T? result;

    try {
      result = await requestToCall(_tbClient);
    } on ThingsboardError catch (error) {
      status = RequestStatus.globalError;

      if (error.errorCode == ThingsBoardErrorCode.jwtTokenExpired ||
          error.errorCode == ThingsBoardErrorCode.authentication) {
        status = RequestStatus.loginError;
      } else if (error.errorCode == ThingsBoardErrorCode.permissionDenied) {
        status = RequestStatus.forbiddenError;
      }

      final message =
          "Thingsboard answered an error (code: ${error.errorCode}, status: $status) when tried "
          "to request it: $error";
      if (status == RequestStatus.loginError) {
        // The tokens are expired or refused: the callers log in again
        _logsHelper.w(message);
      } else {
        _logsHelper.e(message);
      }
      if (error.errorCode == ThingsBoardErrorCode.general) {
        _logsHelper.w("Source of the error: ${error.error}");
      }
    } catch (error) {
      status = RequestStatus.globalError;
      _logsHelper.e("An unexpected error occurred when requesting Thingsboard: $error");
    }

    return ResultWithStatus<RequestStatus, T>(status: status, value: result);
  }

  /// Refresh the tokens of the user with [refreshToken], against Thingsboard.
  ///
  /// The client is what keeps the tokens the refresh minted; therefore, they are read back from it
  /// rather than from the answer.
  ///
  /// Answer the status of the request: [RequestStatus.loginError] when Thingsboard refused the
  /// refresh token, another error when it couldn't be reached or when what it minted can't be
  /// read. The tokens are only given with [RequestStatus.ok].
  Future<ResultWithStatus<RequestStatus, AuthTokens>> refreshTokens(String refreshToken) async {
    final response = await request<void>(
      (tbClient) async => tbClient.refreshJwtToken(refreshToken: refreshToken),
    );

    if (response.isError) {
      return ResultWithStatus(status: response.status);
    }

    final tokens = readTokensFromClient();
    if (tokens == null) {
      return const ResultWithStatus(status: RequestStatus.globalError);
    }

    return ResultWithStatus(status: RequestStatus.ok, value: tokens);
  }

  /// Read the tokens the client holds.
  ///
  /// Return null when there is no access token to read, or when one of the two isn't a JWT.
  AuthTokens? readTokensFromClient() {
    final accessStrToken = tbClient.getJwtToken();
    final refreshStrToken = tbClient.getRefreshToken();
    if (accessStrToken == null) {
      return null;
    }

    final accessToken = AuthToken.fromJwtToken(accessStrToken);
    if (accessToken == null) {
      return null;
    }

    AuthToken? refreshToken;
    if (refreshStrToken != null) {
      refreshToken = AuthToken.fromJwtToken(refreshStrToken);
      if (refreshToken == null) {
        return null;
      }
    }

    return AuthTokens(accessToken: accessToken, refreshToken: refreshToken);
  }
}
