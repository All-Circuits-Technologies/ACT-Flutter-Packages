// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_tic_manager/src/tic_manager.dart';
import 'package:rxdart/streams.dart';
import 'package:rxdart/subjects.dart';

/// This class generates a slow tick stream based on a [source] tic stream.
///
/// Generated tic is synchronized with [source] so it generates an event each
/// time [source] generates a counter factor of [modulo].
class TicModulo {
  /// The tic stream source which si divided by [modulo].
  final Stream<int> source;

  /// How many [source] events should be received before generating our event.
  final int modulo;

  /// Stream controller used to generate our events.
  final BehaviorSubject<int> _streamController;

  /// Internal counter.
  int _counter;

  /// Return the stream animated by this generator.
  ///
  /// This stream delivers incremental counter on a [source] rate / [modulo].
  ValueStream<int> get stream => _streamController.stream;

  /// Create a tick modulo.
  ///
  /// Resulting [stream] will generate one tic each [modulo] ticks of [source].
  TicModulo(this.source, this.modulo)
    : assert(
        modulo > 1,
        "The module as to be greater than one in order to be really relevant here",
      ),
      _streamController = BehaviorSubject<int>(),
      _counter = 0 {
    source.listen(_onSourceTic);
  }

  /// Called on each tic of the [source]: when the [counter] is a multiple of [modulo], the internal
  /// counter is incremented and sent on the [stream].
  void _onSourceTic(int counter) {
    if ((counter % modulo) == 0) {
      _counter++;
      _counter &= TicManager.countersMaxValue;
      _streamController.add(_counter);
    }
  }
}
