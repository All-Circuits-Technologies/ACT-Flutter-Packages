// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_life_cycle/act_dart_life_cycle.dart';
import 'package:act_jwt_utilities/src/handlers/abstract_jwt_handler.dart';
import 'package:act_logger_manager/act_logger_manager.dart';

/// The manager builder linked to the [JwtManager]
class JwtBuilder extends AbsLifeCycleFactory<JwtManager> {
  /// Class constructor
  JwtBuilder() : super(JwtManager.new);

  /// {@macro act_life_cycle.AbsLifeCycleFactory.dependsOn}
  @override
  Iterable<Type> dependsOn() => [LoggerManager];
}

/// This is the JWT manager
///
/// Each "kind" of JWT is managed by a specific handler
class JwtManager extends AbsWithLifeCycle {
  /// The logger category linked to the manager
  static const _loggerCategory = "jwt";

  /// The [LogsHelper] linked to the manager
  late final LogsHelper logsHelper;

  /// The JWT handlers
  final Map<String, AbstractJwtHandler> _jwtHandlers;

  /// Class constructor
  JwtManager() : _jwtHandlers = {};

  /// Init method of the manager
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    logsHelper = LogsHelper(category: _loggerCategory);
  }

  /// Add and init a JWT handler
  Future<bool> addAndInitJwtHandler(AbstractJwtHandler handler) async {
    final isInitialized = await handler.initHandler();
    if (!isInitialized) {
      logsHelper.w(
        "A problem occurred when tried to initialize the JWT handler given: "
        "${handler.name}",
      );
      return false;
    }

    if (handler.canSignAndVerify) {
      final isTestSuccessful = await handler.testSignAndVerify();
      if (!isTestSuccessful) {
        logsHelper.w(
          "A problem occurred when tried to test the JWT handler given: ${handler.name}",
        );
        return false;
      }
    }

    _jwtHandlers[handler.name] = handler;

    return true;
  }
}
