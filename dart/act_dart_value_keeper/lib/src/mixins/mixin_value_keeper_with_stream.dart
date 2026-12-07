// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async' show StreamController;

import 'package:act_dart_value_keeper/src/models/value_keeper.dart';
import 'package:act_foundation/act_foundation.dart';

/// {@template act_dart_value_keeper.MixinValueKeeperWithStream}
/// Adds a stream to a ValueKeeper to notify the listeners when the value changes
///
/// Because it adds a stream, it also adds a [disposeLifeCycle] method to close the stream
/// controller when it's no longer needed. Therefore, you should call the [disposeLifeCycle] method
/// when you no longer need the model to avoid memory leaks.
/// {@endtemplate}
mixin MixinValueKeeperWithStream<S extends T, T>
    on BaseValueKeeper<S, T>, MixinWithLifeCycleDispose {
  /// This stream controller is used to notify the listeners when the value changes
  final StreamController<S> _valueStreamController = StreamController<S>.broadcast();

  /// {@template act_dart_value_keeper.MixinValueKeeperWithStream.emitUnchangedValue}
  /// Whether to emit the value in the stream even if it is the same as the current value.
  /// By default, it is false, which means that the stream will only emit a new value if it is
  /// different from the current value
  /// {@endtemplate}
  bool get emitUnchangedValue;

  /// This stream is used to notify the listeners when the value changes
  Stream<S> get valueStream => _valueStreamController.stream;

  /// Tells whether the keeper has been disposed, that is whether its stream controller is closed
  bool get isClosed => _valueStreamController.isClosed;

  /// {@macro act_dart_value_keeper.ValueKeeper.value.setter}
  ///
  /// When the keeper is closed (see [isClosed]), the value is not changed and nothing is emitted:
  /// the call returns without any error
  @override
  set value(S newValue) {
    if (isClosed) {
      // The keeper has been disposed, nothing can be emitted anymore
      return;
    }

    if (!emitUnchangedValue && newValue == value) {
      // Nothing to do
      return;
    }

    super.value = newValue;
    _valueStreamController.add(newValue);
  }

  /// {@macro act_foundation.MixinWithLifeCycleDispose.disposeLifeCycle}
  @override
  Future<void> disposeLifeCycle() async {
    await _valueStreamController.close();

    return super.disposeLifeCycle();
  }
}
