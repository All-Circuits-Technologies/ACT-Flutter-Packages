// SPDX-FileCopyrightText: 2020 - 2023 Sami Kouatli <sami.kouatli@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_dart_utility/act_dart_utility.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:flutter/widgets.dart';

/// Builder for creating the AppLifeCycleManager
class AppLifeCycleBuilder extends AbsLifeCycleFactory<AppLifeCycleManager> {
  /// Class constructor with the class construction
  AppLifeCycleBuilder() : super(AppLifeCycleManager.new);

  /// List of manager dependence
  @override
  Iterable<Type> dependsOn() => [LoggerManager];
}

/// Useful manager to know the current application life cycle state
class AppLifeCycleManager extends AbsWithLifeCycle {
  /// The category of the logs of the manager
  static const _loggerCategory = "appLifeCycle";

  /// The logger of the manager, which reports the errors of the life cycle stream.
  ///
  /// It is created by [initLifeCycle].
  late final LogsHelper _logsHelper;

  /// The observer which gets the life cycle states from the Flutter binding.
  ///
  /// It is created by [initLifeCycle].
  late final _WidgetsObserver _widgetsObserver;

  /// Get current life cycle state
  AppLifecycleState? get lifeCycleState => _widgetsObserver.lifeCycleState;

  /// {@template act_app_life_cycle_manager.AppLifeCycleManager.lifeCycleStream}
  /// Get life cycle stream
  /// {@endtemplate}
  Stream<AppLifecycleState?> get lifeCycleStream => _widgetsObserver.lifeCycleStream;

  /// Init manager
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    _logsHelper = LogsHelper(category: _loggerCategory);
    _widgetsObserver = _WidgetsObserver();

    WidgetsBinding.instance.addObserver(_widgetsObserver);
  }

  /// {@template act_app_life_cycle_manager.AppLifeCycleManager.waitForegroundApp}
  /// This method waits the returns of the app to the resumed step, that means if the app goes never
  /// to background this will never return
  ///
  /// Most of the time, we wait for the app to return to foreground after having open a system page,
  /// use [leaveTheApp] to give the method which makes the app leaves foreground state.
  /// In this way, we detect the app leave and then the app return.
  ///
  /// If [leaveTheApp] returns true, it means that a problem occurred and we don't need to wait
  /// forever.
  /// {@endtemplate}
  Future<void> waitForegroundApp({required Future<bool> Function() leaveTheApp}) async {
    // First we wait the app leaving detection
    await WaitUtility.waitForStatus(
      isExpectedStatus: (status) => (status == AppLifecycleState.paused),
      valueGetter: () => _widgetsObserver._lifeCycleState,
      statusEmitter: lifeCycleStream,
      doAction: leaveTheApp,
      logger: _logsHelper,
    );

    // Second we wait the return to the app
    await WaitUtility.waitForStatus(
      isExpectedStatus: (status) => (status == AppLifecycleState.resumed),
      valueGetter: () => _widgetsObserver._lifeCycleState,
      statusEmitter: lifeCycleStream,
      logger: _logsHelper,
    );
  }

  /// {@macro act_foundation.MixinWithLifeCycleDispose.disposeLifeCycle}
  @override
  Future<void> disposeLifeCycle() async {
    // The observer is removed before its stream is closed, so that no event reaches a closed
    // stream
    WidgetsBinding.instance.removeObserver(_widgetsObserver);

    await _widgetsObserver.disposeLifeCycle();

    await super.disposeLifeCycle();
  }
}

/// Useful class to observe the application life cycle
class _WidgetsObserver extends WidgetsBindingObserver with MixinWithLifeCycleDispose {
  /// The last life cycle state the application went into, null until the first change.
  AppLifecycleState? _lifeCycleState;

  /// The controller which emits each new life cycle state.
  final StreamController<AppLifecycleState?> _lifeCycleStreamCtrl;

  /// Application life cycle state
  AppLifecycleState? get lifeCycleState => _lifeCycleState;

  /// Application life cycle stream
  Stream<AppLifecycleState?> get lifeCycleStream => _lifeCycleStreamCtrl.stream;

  /// Class constructor
  _WidgetsObserver() : _lifeCycleStreamCtrl = StreamController<AppLifecycleState>.broadcast();

  /// Keep the new life cycle [state] of the application and emit it, when it has changed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != _lifeCycleState) {
      _lifeCycleState = state;
      if (!_lifeCycleStreamCtrl.isClosed) {
        _lifeCycleStreamCtrl.add(state);
      }
    }
  }

  /// Close the stream of the life cycle states.
  @override
  Future<void> disposeLifeCycle() async {
    await _lifeCycleStreamCtrl.close();

    await super.disposeLifeCycle();
  }
}
