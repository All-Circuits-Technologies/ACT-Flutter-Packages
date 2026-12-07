// SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_life_cycle/act_dart_life_cycle.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_shared_auth/act_shared_auth.dart';

/// This is a simple implementation of [MixinMultiAuthService]
class SimpleMultiAuthService<P extends Enum> extends AbsWithLifeCycle
    with MixinAuthService, MixinMultiAuthService<P> {
  /// This is the default log category for the multi auth service
  static const _loggerCategory = "multiAuth";

  /// {@macro act_shared_auth.MixinMultiAuthService.providers}
  @override
  final Map<P, MixinAuthService> providers;

  /// {@macro act_shared_auth.MixinMultiAuthService.logsHelper}
  ///
  /// It is created in [initLifeCycle].
  @override
  late final LogsHelper logsHelper;

  /// This is the provider key to use as default in the service initialization
  final P? _initProviderKey;

  /// The category of the logger of the service
  final String _logsCategory;

  /// The logger the service creates its own logger from, null when it has no parent
  final LogsHelper? _parentLogsHelper;

  /// Class constructor
  ///
  /// `logsCategory` is the category of the logger of the service.
  ///
  /// `parentLogsHelper` is the logger the service creates its own logger from, usually the one of
  /// the auth manager which owns it. When it's null, the service logs with a logger which hasn't
  /// any parent.
  SimpleMultiAuthService({
    required this.providers,
    P? currentProvider,
    this._logsCategory = _loggerCategory,
    this._parentLogsHelper,
  }) : _initProviderKey = currentProvider;

  /// {@macro act_life_cycle.MixinWithLifeCycle.initLifeCycle}
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    logsHelper =
        _parentLogsHelper?.createSubLogger(subCategory: _logsCategory) ??
        LogsHelper(category: _logsCategory);
    await setCurrentProviderKey(
      _initProviderKey ?? ((providers.length == 1) ? providers.keys.first : null),
    );
  }
}
