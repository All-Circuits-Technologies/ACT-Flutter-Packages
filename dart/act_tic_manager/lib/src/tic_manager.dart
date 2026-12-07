// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_dart_life_cycle/act_dart_life_cycle.dart';
import 'package:act_tic_manager/src/tic_generator.dart';
import 'package:act_tic_manager/src/tic_modulo.dart';
import 'package:rxdart/streams.dart';

/// Builder for creating the TicManager
class TicBuilder extends AbsLifeCycleFactory<TicManager> {
  /// A factory to create a manager instance
  TicBuilder() : super(TicManager.new);

  /// List of manager dependence
  @override
  Iterable<Type> dependsOn() => [];
}

/// Tic manager helps synchronizing UI updates.
///
/// This manager creates timer-based streams used by widgets to synchronize
/// their animations. Those streams generates incremental numbers from 0 to
/// [countersMaxValue] (wrapping to zero on overflow).
class TicManager extends AbsWithLifeCycle {
  /// Tic counters wrap on signed 32bit values.
  ///
  /// Please keep it 2^x so we masks can be used easily.
  static const countersMaxValue = 0xffffffff;

  /// Main 500ms clock generator.
  ///
  /// All tic derive from this generator, or from a tic derived from it.
  /// Unfortunately, since I started using rx in this class, Stream.periodic
  /// somehow stopped working hence I manually generate this tic, in a less
  /// efficient way than Dart Stream.periodic which stops generating numbers
  /// when nobody listen.
  final TicGenerator _ticGen500ms;

  /// This modulo is used to generate [tic1s] in sync with [tic500ms].
  late final TicModulo _ticGen1s;

  /// This tic generates an incremental number at 500 milliseconds rate.
  ///
  /// Note that [Stream.periodic] internals increments its integer counter
  /// without taking are of negative wrapping. This is the reason why
  /// we mask it so we return a unsigned 32-bits wrapping counter instead
  /// of [Stream.periodic] signed 64-bits wrapping counter. Generated numbers
  /// are wrapped from 0 to [countersMaxValue].
  ValueStream<int> get tic500ms => _ticGen500ms.stream;

  /// This tic generates an incremental number at 1 second rate.
  ///
  /// Generated numbers are wrapped from 0 to [countersMaxValue].
  ValueStream<int> get tic1s => _ticGen1s.stream;

  /// Initialize all tics.
  ///
  /// Actually start them all too. We may want to handle idle cases one day.
  TicManager() : _ticGen500ms = TicGenerator(const Duration(milliseconds: 500)), super() {
    _ticGen1s = TicModulo(tic500ms, 2);
  }

  /// Stop the generators: the tic streams are closed and no timer stays running.
  @override
  Future<void> disposeLifeCycle() async {
    // The modulo listens to the main generator: it stops first
    await _ticGen1s.disposeLifeCycle();
    await _ticGen500ms.disposeLifeCycle();

    await super.disposeLifeCycle();
  }
}
