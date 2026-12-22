// SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';
import 'dart:collection';

import 'package:act_dart_utility/src/watchers/shared_handler.dart';
import 'package:act_dart_utility/src/watchers/watcher_state.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:meta/meta.dart';
import 'package:mutex/mutex.dart';

/// The class is useful to only do actions if at least one element is using it
///
/// This allow to deactivate features when no one is using it
///
/// This is useful to manage shared resources
abstract class SharedWatcher<T extends SharedHandler> with MixinWithLifeCycleDispose {
  /// If not null, when there is no more handler, the method will wait this duration before calling
  /// [whenNoMoreHandler] method.
  final Duration? thresholdDuration;

  /// This mutex protects the handler set modification, to be sure to not modify the value in
  /// parallel
  final Mutex _handlerMutex;

  /// When the threshold duration is given, this manage the timer linked.
  Timer? _thresholdTimer;

  /// The active handlers which still need the resource protected by this watcher
  ///
  /// The handlers are compared by identity, whatever equality they define.
  final Set<SharedHandler> _handlers;

  /// Returns the current state of the watcher
  @protected
  WatcherState get state => _handlers.isEmpty ? WatcherState.sleep : WatcherState.awake;

  /// Class constructor
  SharedWatcher({this.thresholdDuration})
    : _handlerMutex = Mutex(),
      _handlers = HashSet<SharedHandler>.identity();

  /// {@template act_dart_utility.SharedWatcher.generateHandler}
  /// Generate a handler to use with the watcher
  /// {@endtemplate}
  T generateHandler();

  /// Called by a handler at its creation, to take one place in the watcher
  ///
  /// Does nothing if the handler is already attached.
  @internal
  Future<void> attach(SharedHandler handler) async => _handlerMutex.protect(() async {
    if (!_handlers.add(handler)) {
      return;
    }

    if (_handlers.length == 1) {
      if (_thresholdTimer != null) {
        // No need to call first handler because the whenNoMoreHandler method hasn't been called
        // yet
        _thresholdTimer?.cancel();
        _thresholdTimer = null;
      } else {
        await atFirstHandler();
      }
    }
  });

  /// Called by a handler when it's closed, to release its place in the watcher
  ///
  /// Does nothing if the handler is not attached.
  @internal
  Future<void> detach(SharedHandler handler) async => _handlerMutex.protect(() async {
    if (!_handlers.remove(handler)) {
      return;
    }

    if (_handlers.isEmpty && _thresholdTimer == null) {
      if (thresholdDuration != null) {
        // We wait the threshold duration before calling whenNoMoreHandler
        _thresholdTimer = Timer(thresholdDuration!, _thresholdTimeout);
      } else {
        await whenNoMoreHandler();
      }
    }
  });

  /// {@template act_dart_utility.SharedWatcher.atFirstHandler}
  /// Called when there is no handler and one is created
  /// {@endtemplate}
  @protected
  Future<void> atFirstHandler() async {}

  /// {@template act_dart_utility.SharedWatcher.whenNoMoreHandler}
  /// Called when the last handler is closed
  /// {@endtemplate}
  @protected
  Future<void> whenNoMoreHandler() async {}

  /// Called when the threshold timeout is raised and there is no handler
  Future<void> _thresholdTimeout() async => _handlerMutex.protect(() async {
    _thresholdTimer?.cancel();
    _thresholdTimer = null;

    if (_handlers.isEmpty) {
      // We verify if there is still no handler ; which should be always the case
      // when we are here
      await whenNoMoreHandler();
    }
  });

  /// To call in order to stop properly all running tasks
  ///
  /// The base class cancels the pending threshold timer, so that [whenNoMoreHandler] isn't called
  /// once the watcher is disposed.
  @override
  Future<void> disposeLifeCycle() async {
    _thresholdTimer?.cancel();
    _thresholdTimer = null;

    await super.disposeLifeCycle();
  }
}
