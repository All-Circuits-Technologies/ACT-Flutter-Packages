// SPDX-FileCopyrightText: 2025 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_dart_utility/src/watchers/shared_watcher.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:meta/meta.dart';

/// Useful class attached to a watcher
///
/// This class is like a token which allows to stop features if the last of its
/// kind has been closed, or to start if at least one has been created.
///
/// When you do not more use the class instance, don't forget to call [disposeLifeCycle] method.
abstract class SharedHandler with MixinWithLifeCycleDispose {
  /// The watcher which this handler takes one place in, until it is closed.
  final SharedWatcher _watcher;

  /// Get the watch linked to the handler
  @protected
  SharedWatcher get watcher => _watcher;

  /// Class constructor
  SharedHandler(SharedWatcher watcher) : _watcher = watcher {
    unawaited(_watcher.attach(this));
  }

  /// Call to close the [SharedHandler]
  ///
  /// Closing a handler which is already closed has no effect.
  @override
  Future<void> disposeLifeCycle() async {
    await _watcher.detach(this);

    await super.disposeLifeCycle();
  }
}
