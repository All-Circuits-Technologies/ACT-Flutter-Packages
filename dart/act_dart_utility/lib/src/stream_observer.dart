// SPDX-FileCopyrightText: 2024 Théo Magne <theo.magne@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_dart_value_keeper/act_dart_value_keeper.dart';
import 'package:act_foundation/act_foundation.dart';
import 'package:meta/meta.dart';

/// [StreamObserver] is an abstract class that listens to a [Stream] and checks if the value
/// received on the stream is valid or not. The validity of the value is published on a [Stream].
abstract class StreamObserver<T> with MixinWithLifeCycleDispose {
  /// Subscription to the [Stream] we listen to.
  late final StreamSubscription _subscription;

  /// True if the value we listen to is valid, false otherwise, and the stream of its changes.
  final ValueKeeperWithStream<bool> _validityKeeper;

  /// True if the value we listen to is valid, false otherwise.
  bool get isValid => _validityKeeper.value;

  /// Stream which publishes the validity of the value when it changes.
  Stream<bool> get stream => _validityKeeper.valueStream;

  /// Class constructor.
  StreamObserver({required Stream<T> stream, required T Function() get})
    : _validityKeeper = ValueKeeperWithStream(value: false) {
    _subscription = stream.listen(_onData);
    _validityKeeper.value = isNewValueValid(get());
  }

  /// {@template StreamObserver.isNewValueValid}
  /// Implement this method in the derived class to check if the value received on the stream is
  /// valid or not.
  /// {@endtemplate}
  @protected
  bool isNewValueValid(T value);

  /// Method called when a new value is received on the stream we listen to.
  Future<void> _onData(T value) async {
    // The keeper emits only when the validity changes
    _validityKeeper.value = isNewValueValid(value);
  }

  /// Cancel the subscription to the stream and close the stream controller.
  @override
  Future<void> disposeLifeCycle() async {
    await _subscription.cancel();
    await _validityKeeper.disposeLifeCycle();

    await super.disposeLifeCycle();
  }
}
