// SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_dart_life_cycle/act_dart_life_cycle.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_http_logging_manager/src/models/http_log.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:meta/meta.dart';

/// Builder of the derived [HttpLoggingManager]
abstract class AbsHttpLoggingBuilder<M extends HttpLoggingManager> extends AbsLifeCycleFactory<M> {
  /// Class constructor
  const AbsHttpLoggingBuilder(super.factory);

  /// {@macro act_life_cycle.AbsLifeCycleFactory.dependsOn}
  @override
  Iterable<Type> dependsOn() => [LoggerManager];
}

/// Builder of the [HttpLoggingManager]
class HttpLoggingBuilder extends AbsHttpLoggingBuilder<HttpLoggingManager> {
  /// Class constructor
  const HttpLoggingBuilder() : super(HttpLoggingManager.new);
}

/// This class is used to manage the logging of http requests
class HttpLoggingManager extends AbsWithLifeCycle {
  /// The logger category linked to the manager
  static const _loggerCategory = "httpLogging";

  /// Optional source information to add to each log
  late final String? sourceInfo;

  /// The logger which relays the http logs, at their level
  ///
  /// It is created in [initLifeCycle].
  late final MixinActLogger _logger;

  /// The logger the manager creates its own logger from, null when it has no parent
  final MixinActLogger? _parentLogger;

  /// Stream controller for the http logs
  final StreamController<HttpLog> _logStreamController;

  /// Stream getter for the http logs
  Stream<HttpLog> get logStream => _logStreamController.stream;

  /// Default constructor
  ///
  /// `parentLogger` is the logger the manager creates its own logger from; when it's null, the
  /// manager logs with a logger which hasn't any parent.
  HttpLoggingManager({this._parentLogger})
    : _logStreamController = StreamController<HttpLog>.broadcast();

  /// {@macro act_life_cycle.MixinWithLifeCycle.initLifeCycle}
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    _logger =
        _parentLogger?.createAbsSubLogger(subCategory: _loggerCategory) ??
        LogsHelper(category: _loggerCategory);

    sourceInfo = await getSourceInfo();
  }

  /// {@template act_http_logging_manager.HttpLoggingManager.addLog}
  /// Add a new log to the stream
  /// {@endtemplate}
  @mustCallSuper
  void addLog(HttpLog log) {
    HttpLog tmpLog;
    if (sourceInfo != null) {
      tmpLog = log.copyWith(sourceInfo: sourceInfo);
    } else {
      tmpLog = log;
    }

    _logger.log(tmpLog.formattedLogMsg, level: tmpLog.logLevel);
    _logStreamController.add(tmpLog);
  }

  /// {@template act_http_logging_manager.HttpLoggingManager.getSourceInfo}
  /// Get the source information to add to each log
  /// {@endtemplate}
  @protected
  Future<String?> getSourceInfo() async => null;

  /// {@macro act_foundation.MixinWithLifeCycleDispose.disposeLifeCycle}
  @override
  Future<void> disposeLifeCycle() async {
    await _logStreamController.close();
    return super.disposeLifeCycle();
  }
}
