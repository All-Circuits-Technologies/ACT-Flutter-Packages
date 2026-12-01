// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_tic_manager/src/tic_manager.dart';
import 'package:rxdart/streams.dart';
import 'package:rxdart/subjects.dart';

/// This class generate a periodic rx value stream at wanted rate.
///
/// Value is always positive or zero and wraps at [TicManager.countersMaxValue].
class TicGenerator {
  /// Current value is incremented and announced each time timer fires.
  ///
  /// This value is always positive and wraps at [TicManager.countersMaxValue].
  int _counter;

  /// This stream controller contains the value stream.
  final BehaviorSubject<int> _streamController;

  /// This is the stream you want to listen to.
  ValueStream<int> get stream => _streamController.stream;

  /// Create a main tic which produce incremental numbers at given [interval].
  TicGenerator(Duration interval)
    : assert(!interval.isNegative, "The interval duration can't be negative"),
      assert(interval != Duration.zero, "The interval duration can't be equal to zero"),
      _counter = 0,
      _streamController = BehaviorSubject<int>.seeded(0) {
    Timer.periodic(interval, (timer) {
      _counter++;
      _counter &= TicManager.countersMaxValue;
      _streamController.add(_counter);
    });
  }
}
