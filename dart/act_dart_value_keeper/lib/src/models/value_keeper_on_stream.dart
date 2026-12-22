// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async' show FutureOr, unawaited;

import 'package:act_dart_value_keeper/src/mixins/mixin_value_keeper_on_stream_update.dart';
import 'package:act_dart_value_keeper/src/models/value_keeper.dart';
import 'package:act_foundation/act_foundation.dart';

/// {@macro act_dart_value_keeper.ValueTypeIsEqualToSetterValue}
///
/// {@macro act_dart_value_keeper.ValueKeeper}
///
/// {@macro act_dart_value_keeper.MixinValueKeeperOnStreamUpdate}
///
/// {@macro act_foundation.MixinWithLifeCycleDispose.disposeLifeCycle}
typedef ValueKeeperOnStream<T, Listened> = BaseValueKeeperOnStream<T, T, Listened>;

/// {@macro act_dart_value_keeper.ValueIsNullableButNotSetter}
///
/// {@macro act_dart_value_keeper.ValueKeeper}
///
/// {@macro act_dart_value_keeper.MixinValueKeeperOnStreamUpdate}
///
/// {@macro act_foundation.MixinWithLifeCycleDispose.disposeLifeCycle}
typedef ValueKeeperOnStreamWithNullInit<T, Listened> = BaseValueKeeperOnStream<T, T?, Listened>;

/// {@macro act_dart_value_keeper.ValueKeeper}
///
/// {@macro act_dart_value_keeper.MixinValueKeeperOnStreamUpdate}
///
/// {@macro act_foundation.MixinWithLifeCycleDispose.disposeLifeCycle}
///
/// {@macro act_dart_value_keeper.SMustBeCastableToT}
class BaseValueKeeperOnStream<S extends T, T, Listened> extends BaseValueKeeper<S, T>
    with MixinWithLifeCycleDispose, MixinValueKeeperOnStreamUpdate<S, T, Listened> {
  /// {@macro act_dart_value_keeper.MixinValueKeeperOnStreamUpdate.parserCallback}
  @override
  final S? Function(Listened listenedValue) parserCallback;

  /// Class constructor
  ///
  /// [logger] reports the errors of the listened stream and of [initListenedValueGetter], see
  /// [initStreamListener].
  BaseValueKeeperOnStream({
    required T initialValue,
    required this.parserCallback,
    required Stream<Listened> listenedStream,
    FutureOr<Listened?> Function()? initListenedValueGetter,
    required MixinActLogger logger,
  }) : super(value: initialValue) {
    unawaited(
      initStreamListener(
        listenedStream: listenedStream,
        initListenedValueGetter: initListenedValueGetter,
        logger: logger,
      ),
    );
  }

  /// Alternative constructor to initialize the stream listener later. In this case, you should call
  /// the [initStreamListener] method to initialize the stream listener when the listened stream is
  /// available.
  BaseValueKeeperOnStream.lateInitStream({required T initialValue, required this.parserCallback})
    : super(value: initialValue);
}
