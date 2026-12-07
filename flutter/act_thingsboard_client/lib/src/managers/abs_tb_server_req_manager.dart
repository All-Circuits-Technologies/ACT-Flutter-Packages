// SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_result/act_dart_result.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_thingsboard_client/act_thingsboard_client.dart';
import 'package:act_thingsboard_client/src/constants/tb_constants.dart' as tb_constants;
import 'package:flutter/foundation.dart';
import 'package:thingsboard_client/thingsboard_client.dart';

/// This is the manager builder for the derived [AbsTbServerReqManager] manager
abstract class AbsTbServerReqBuilder<Tb extends AbsTbServerReqManager>
    extends AbsLifeCycleFactory<Tb> {
  /// Class constructor
  AbsTbServerReqBuilder(super.factory);

  /// {@macro act_life_cycle.AbsLifeCycleFactory.dependsOn}
  @override
  Iterable<Type> dependsOn() => [LoggerManager, TbNoAuthServerReqManager];
}

/// This is the abstract manager to extend in order to manage the request to Thingsboard.
///
/// {@template act_thingsboard_client.AbsTbServerReqManager.details}
/// All the requests done through this manager are authenticated and a token is set in the request
/// header.
///
/// To send no authenticated requests better to use: [TbNoAuthServerReqManager]
/// {@endtemplate}
abstract class AbsTbServerReqManager extends AbsWithLifeCycle {
  /// The devices service linked to the manager
  late final TbDevicesService devicesService;

  /// This is the log category of the manager
  final String _logCategory;

  /// The logs helper linked to the manager
  late final LogsHelper _logsHelper;

  /// This is the manager to request the server without authentication
  late final TbNoAuthServerReqManager _noAuthManager;

  /// This is the created thingsboard client
  ThingsboardClient get tbClient => _noAuthManager.tbClient;

  /// The logs helper linked to the manager, for the classes which extend it
  @protected
  LogsHelper get logsHelper => _logsHelper;

  /// This allows to access the no auth request manager
  @protected
  TbNoAuthServerReqManager get noAuthManager => _noAuthManager;

  /// Class constructor
  AbsTbServerReqManager({required this._logCategory});

  /// Init the service
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    _logsHelper = LogsHelper(category: tb_constants.getTbLogCategory(subCategory: _logCategory));

    _noAuthManager = globalGetIt().get<TbNoAuthServerReqManager>();
    devicesService = TbDevicesService(requestManager: this, parentLogsHelper: _logsHelper);

    await devicesService.initLifeCycle();
  }

  /// {@template act_thingsboard_client.AbsTbServerReqManager.request}
  /// Encapsulate the request to the server.
  ///
  /// The method must manage the adding of tokens info in the given ThingsboardClient
  ///
  /// The result is a success with the value returned by [requestToCall] (which may be null) if the
  /// request went through, or an error with its [RequestStatus] otherwise, in that case the value
  /// is null.
  /// {@endtemplate}
  Future<ResultWithStatus<RequestStatus, T>> request<T>(
    tb_constants.TbRequestToCall<T> requestToCall,
  );

  /// Manager dispose method
  @override
  Future<void> disposeLifeCycle() async {
    await devicesService.disposeLifeCycle();

    await super.disposeLifeCycle();
  }
}
