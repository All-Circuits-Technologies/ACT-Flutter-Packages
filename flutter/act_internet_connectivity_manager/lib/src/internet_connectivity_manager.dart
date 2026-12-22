// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_dart_timer/act_dart_timer.dart';
import 'package:act_dart_utility/act_dart_utility.dart';
import 'package:act_dart_value_keeper/act_dart_value_keeper.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_internet_connectivity_manager/src/mixins/mixin_internet_test_config.dart';
import 'package:act_internet_connectivity_manager/src/platform_deps/internet_test.dart';
import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

/// Builder to use with derived class in order to create an InternetConnectivityManager with the
/// right type
///
/// This is useful if you want to create another [InternetConnectivityManager] to test the
/// connectivity to a server in addition to test for internet.
///
/// If you don't want to test internet but another server instead, don't use this builder and just
/// use the [MixinInternetTestConfig] mixin for the config manager.
@protected
abstract class AbstractInternetDerivedBuilder<T extends InternetConnectivityManager>
    extends AbsLifeCycleFactory<T> {
  /// Class constructor with the class construction
  const AbstractInternetDerivedBuilder({required ClassFactory<T> factory}) : super(factory);

  /// List of manager dependencies
  @override
  @mustCallSuper
  Iterable<Type> dependsOn() => [LoggerManager];
}

/// Builder for creating the InternetConnectivityManager
class InternetConnectivityBuilder<C extends MixinInternetTestConfig>
    extends AbstractInternetDerivedBuilder<InternetConnectivityManager> {
  /// Class constructor
  InternetConnectivityBuilder()
    : super(factory: () => InternetConnectivityManager(configGetter: globalGetIt().get<C>));

  /// List of manager dependencies
  @override
  @mustCallSuper
  Iterable<Type> dependsOn() => [...super.dependsOn(), C];
}

/// Service to check connection to internet
class InternetConnectivityManager extends AbsWithLifeCycle {
  /// The logger category linked to the manager
  static const _loggerCategory = "internet";

  /// The [LogsHelper] linked to the manager
  ///
  /// It is created in [initLifeCycle].
  late final LogsHelper _logsHelper;

  /// The current connection value, and the stream which allows subscribing to its changes
  final ValueKeeperWithStream<bool> _connectionKeeper;

  /// Lock to wait a check connection result before retrying a new one
  final LockUtility _lockUtility;

  /// This is the uri to test, in order to know we don't have internet for now
  late final Uri _serverTestUri;

  /// This is the restartable timer used to restart the connection test, if the periodic
  /// verification has been enabled
  ProgressingRestartableTimer? _restartableTimer;

  /// flutter_connectivity
  final Connectivity _connectivity;

  /// The subscription to the connectivity changes, cancelled when the manager is disposed
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;

  /// This is the getter of the config manager
  final MixinInternetTestConfig Function() _configGetter;

  /// {@template act_internet_connectivity_manager.InternetConnectivityManager.hasConnection}
  /// Whether the device is connected to the internet
  /// {@endtemplate}
  bool get hasConnection => _connectionKeeper.value;

  /// {@template act_internet_connectivity_manager.InternetConnectivityManager.hasInternetStream}
  /// The stream of the changes of the connection to the internet
  /// {@endtemplate}
  Stream<bool> get hasInternetStream => _connectionKeeper.valueStream;

  /// Class constructor
  InternetConnectivityManager({required this._configGetter})
    : _connectionKeeper = ValueKeeperWithStream(value: true),
      _connectivity = Connectivity(),
      _lockUtility = LockUtility(),
      _restartableTimer = null,
      _connectivitySub = null,
      super();

  /// Init manager
  @override
  Future<void> initLifeCycle() async {
    await super.initLifeCycle();
    _logsHelper = LogsHelper(category: _loggerCategory);

    _serverTestUri = await getTheServerUriToTest();

    _connectivitySub = _connectivity.onConnectivityChanged.listen(
      _onConnectivityChanged,
      onError: _onConnectivityError,
    );

    final isPeriodicVerificationEnabled = await isPeriodicVerificationEnable();
    if (isPeriodicVerificationEnabled) {
      final minDuration = await getPeriodicVerificationMinDuration();
      final maxDuration = await getPeriodicVerificationMaxDuration();
      _restartableTimer = ProgressingRestartableTimer.expFactor(
        minDuration,
        _checkConnection,
        maxDuration: maxDuration,
        waitNextRestartToStart: true,
      );
    }

    await _checkConnection();
  }

  /// {@template act_internet_connectivity_manager.InternetConnectivityManager.getTheServerUriToTest}
  /// Get the server Uri to test and verify if we are connected to internet
  /// {@endtemplate}
  @protected
  Future<Uri> getTheServerUriToTest() async => _configGetter().serverUriToTest.load();

  /// {@template act_internet_connectivity_manager.InternetConnectivityManager.getRequestTimeout}
  /// Get the time to wait for the answer of the server, before considering that the internet is
  /// lost
  /// {@endtemplate}
  @protected
  Future<Duration> getRequestTimeout() async => _configGetter().requestTimeout.load();

  /// {@template act_internet_connectivity_manager.InternetConnectivityManager.getTestPeriod}
  /// Get the period for retesting internet connection and verify if the internet connection
  /// is constant
  /// {@endtemplate}
  @protected
  Future<Duration> getTestPeriod() async => _configGetter().testPeriod.load();

  /// {@template act_internet_connectivity_manager.InternetConnectivityManager.getConstantValueNb}
  /// Get the number of time we want to have a stable internet connection "status" when testing the
  /// connection with a period
  /// {@endtemplate}
  @protected
  Future<int> getConstantValueNb() async => _configGetter().constantValueNb.load();

  /// {@template act_internet_connectivity_manager.InternetConnectivityManager.isPeriodicVerificationEnable}
  /// Returns true if the periodic verification is enabled
  /// {@endtemplate}
  @protected
  Future<bool> isPeriodicVerificationEnable() async =>
      _configGetter().periodicVerificationEnable.load();

  /// {@template act_internet_connectivity_manager.InternetConnectivityManager.getPeriodicVerificationMaxDuration}
  /// Returns the max duration of the periodic verification
  /// {@endtemplate}
  @protected
  Future<Duration> getPeriodicVerificationMaxDuration() async =>
      _configGetter().periodicVerificationMaxDuration.load();

  /// {@template act_internet_connectivity_manager.InternetConnectivityManager.getPeriodicVerificationMinDuration}
  /// Returns the min duration of the periodic verification
  /// {@endtemplate}
  @protected
  Future<Duration> getPeriodicVerificationMinDuration() async =>
      _configGetter().periodicVerificationMinDuration.load();

  /// Called when the connectivity status has changed
  Future<void> _onConnectivityChanged(List<ConnectivityResult> result) async {
    await _checkConnection(result);
  }

  /// Called when the connectivity stream reports an error, the error is logged
  void _onConnectivityError(Object error, StackTrace stackTrace) =>
      _logsHelper.e("An error occurred in the connectivity stream: $error");

  /// Check the current connection to internet
  Future<bool> _checkConnection([List<ConnectivityResult>? result]) async {
    if (_lockUtility.isLocked) {
      // In that case, there is already someone which is testing internet, no need to test ourself,
      // we just wait for the result
      await _lockUtility.wait();
      return hasConnection;
    }

    final entity = await _lockUtility.waitAndLock();

    var connection = false;

    if (result == null || !result.contains(ConnectivityResult.none)) {
      // If the result is none, we know that we loose internet, no need to test if it's true
      connection = await _testInternet();
    }

    if (hasConnection != connection) {
      _logsHelper.d("Internet connection is : ${connection ? "up" : "down"}");
      _connectionKeeper.value = connection;
    }

    entity.freeLock();
    _restartableTimer?.restart();
    return connection;
  }

  /// This method tests if the app is connected to internet, but test it several time to be sure
  ///
  /// We need to do that, because [_onConnectivityChanged] listener is called as soon as the network
  /// has changed, but the apply to the phone can take more time (for instance: we are informed that
  /// there is no connection but we still have internet for some milliseconds).
  ///
  /// To limit this problem we test internet in a period of a time and wait for a constant result
  Future<bool> _testInternet() async {
    // When an update is detected, it may takes time to detect the network update, that's why we
    // wait for a constant value in order to validate the current state

    final constantValueNb = await getConstantValueNb();
    final testPeriod = await getTestPeriod();
    final requestTimeout = await getRequestTimeout();

    final resultValues = <bool>[];
    var constantValue = false;

    while (!constantValue) {
      final connection = await InternetTest.requestUriAndTestIfConnectionOk(
        uri: _serverTestUri,
        timeout: requestTimeout,
        logger: _logsHelper,
      );

      resultValues.add(connection);

      if (resultValues.length > constantValueNb) {
        resultValues.removeAt(0);

        constantValue = true;
        for (final value in resultValues) {
          if (value != connection) {
            constantValue = false;
          }
        }
      }

      if (!constantValue) {
        await Future.delayed(testPeriod);
      }
    }

    return resultValues.first;
  }

  /// {@macro act_foundation.MixinWithLifeCycleDispose.disposeLifeCycle}
  @override
  Future<void> disposeLifeCycle() async {
    await _connectivitySub?.cancel();
    _connectivitySub = null;
    await _connectionKeeper.disposeLifeCycle();
    _restartableTimer?.cancel();
    _restartableTimer = null;
    await super.disposeLifeCycle();
  }
}
