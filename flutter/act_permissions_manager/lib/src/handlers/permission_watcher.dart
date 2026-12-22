// SPDX-FileCopyrightText: 2020 - 2023 Sami Kouatli <sami.kouatli@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';
import 'dart:ui';

import 'package:act_app_life_cycle_manager/act_app_life_cycle_manager.dart';
import 'package:act_dart_utility/act_dart_utility.dart';
import 'package:act_dart_value_keeper/act_dart_value_keeper.dart';
import 'package:act_global_manager/act_global_manager.dart';
import 'package:act_permissions_manager/src/element/permission_element.dart';
import 'package:act_permissions_manager/src/handlers/permission_handler.dart';
import 'package:act_permissions_manager/src/permissions_manager.dart';
import 'package:mutex/mutex.dart';
import 'package:permission_handler/permission_handler.dart' as permission_handler;

/// This class allows to watch the modifications done on a specific permission
///
/// Each time the application life cycle changes, this test the permission
/// linked
///
/// The watcher doesn't observe the permission modification if no one uses the
/// watcher.
class PermissionWatcher extends SharedWatcher<PermissionHandler> {
  /// This is the [PermissionElement] watched by the class
  final PermissionElement element;

  /// This is the current permission status, null until it is known, and the stream of its changes
  final ValueKeeperWithStreamAndNullInit<permission_handler.PermissionStatus> _currentStatusKeeper;

  /// This is the permission manager
  final PermissionsManager _permissionsManager;

  /// This is the permission mutex
  final ReadWriteMutex _permissionMutex;

  /// True if we are currently inside the application, and the stream of its changes
  final ValueKeeperWithStream<bool> _isInsideAppKeeper;

  /// This is the stream subscription of the life cycle
  StreamSubscription<AppLifecycleState?>? _lifeCycleSub;

  /// This is the stream linked to the [isInsideApp] property
  Stream<bool> get isInsideAppStream => _isInsideAppKeeper.valueStream;

  /// Returns true if we are currently inside the app
  bool get isInsideApp => _isInsideAppKeeper.value;

  /// This is the stream which emits the current [permission_handler.PermissionStatus] when it
  /// changes
  Stream<permission_handler.PermissionStatus> get currentStatusStream =>
      _currentStatusKeeper.valueStream;

  /// Get the current [permission_handler.PermissionStatus]
  Future<permission_handler.PermissionStatus> get status => _permissionMutex.protectRead(() async {
    if (_currentStatusKeeper.value == null) {
      await _checkPermissionAndSetStatus();
    }

    // Check permission set the current status to a value (it can't be null);
    // therefore at this step the current status can't be null
    return _currentStatusKeeper.value!;
  });

  /// Class constructor
  PermissionWatcher(PermissionsManager permissionsManager, this.element)
    : _currentStatusKeeper = ValueKeeperWithStreamAndNullInit<permission_handler.PermissionStatus>(
        value: null,
      ),
      _permissionsManager = permissionsManager,
      _permissionMutex = ReadWriteMutex(),
      _isInsideAppKeeper = ValueKeeperWithStream(value: true),
      super();

  /// Set the current known status
  /// If the value has changed, this will emit the new status via
  /// [currentStatusStream]
  // Public method of the watcher, kept as a method
  // ignore: use_setters_to_change_properties
  void setCurrentStatus(permission_handler.PermissionStatus tmpStatus) =>
      _currentStatusKeeper.value = tmpStatus;

  /// Generate a handler to manage the permission watching
  @override
  PermissionHandler generateHandler() => PermissionHandler(this);

  /// Called when there is no handler and one is created
  @override
  Future<void> atFirstHandler() async {
    _lifeCycleSub = globalGetIt().get<AppLifeCycleManager>().lifeCycleStream.listen(
      _onLifeCycleStateUpdate,
    );

    return _checkPermissionAndSetStatus();
  }

  /// Called when the last handler is closed
  @override
  Future<void> whenNoMoreHandler() async {
    if (_lifeCycleSub != null) {
      await _lifeCycleSub!.cancel();
      _lifeCycleSub = null;
    }
  }

  /// Check if user has already denied request or not
  Future<bool> shouldShowRationale() => _permissionMutex.protectWrite(
    () async =>
        // The set to current status is already done in the request permission
        // method
        _permissionsManager.shouldShowRationale(element),
  );

  /// Call to request the permission
  Future<permission_handler.PermissionStatus> requestPermission({bool checkRationale = false}) =>
      _permissionMutex.protectWrite(
        () async =>
            // The set to current status is already done in the request permission
            // method
            _permissionsManager.requestPermission(element, checkRationale: checkRationale),
      );

  /// Get the current permission status and set the current status
  Future<void> _checkPermissionAndSetStatus({bool hasLeavedTheApp = false}) async {
    var perm = await _permissionsManager.getPermission(element);

    if (hasLeavedTheApp) {
      var idx = 0;
      while (perm == permission_handler.PermissionStatus.denied &&
          idx < PermissionsManager.deniedRequestMaxTryNb) {
        // After having left the app, the permission may take some times to be updated, that's why
        // we wait some times to get the right value
        await Future.delayed(PermissionsManager.deniedRequestGetStatusDuration);
        perm = await _permissionsManager.getPermission(element);
        ++idx;
      }
    }

    setCurrentStatus(perm);
  }

  /// Called when the life cycle state of the app has been updated
  Future<void> _onLifeCycleStateUpdate(AppLifecycleState? state) async {
    final tmpIsInsideApp = _guessNewInsideAppStatus(state);
    // Check permission is we were outside of app (does not count pop-up)
    if (tmpIsInsideApp != isInsideApp) {
      _isInsideAppKeeper.value = tmpIsInsideApp;

      if (tmpIsInsideApp) {
        await _checkPermissionAndSetStatus(hasLeavedTheApp: true);
      }
    }
  }

  /// The method guess if we are currently inside or outside the app
  ///
  /// There is a threshold in the guessing, if we were outside the app, the only status which tells
  /// us that we are in, it's: [AppLifecycleState.resumed].
  /// If we were inside the app, the only status which tells us that we are out, it's:
  /// [AppLifecycleState.paused]
  bool _guessNewInsideAppStatus(AppLifecycleState? state) {
    if (isInsideApp && (state == AppLifecycleState.paused)) {
      // That means, we have leaved the app
      return false;
    }

    if (!isInsideApp && (state == AppLifecycleState.resumed)) {
      // That means we went back to the app
      return true;
    }

    return isInsideApp;
  }

  /// Call this method to close the listening of the Permission watcher
  @override
  Future<void> disposeLifeCycle() async {
    final futures = <Future<void>>[];

    if (_lifeCycleSub != null) {
      futures.add(_lifeCycleSub!.cancel());
    }

    futures.add(_currentStatusKeeper.disposeLifeCycle());

    await Future.wait(futures);

    await _isInsideAppKeeper.disposeLifeCycle();

    await super.disposeLifeCycle();
  }
}
