// SPDX-FileCopyrightText: 2020 - 2023 Sami Kouatli <sami.kouatli@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

/// Represents a music sound to play
@immutable
class MusicSound<T> extends Equatable {
  /// The representation of the music
  final T value;

  /// The music file path
  final String filePath;

  /// Class constructor
  const MusicSound({required this.value, required this.filePath});

  /// Class properties
  @override
  List<Object?> get props => [value, filePath];
}
