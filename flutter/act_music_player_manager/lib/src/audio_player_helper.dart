// SPDX-FileCopyrightText: 2020 - 2023 Sami Kouatli <sami.kouatli@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:audioplayers/audioplayers.dart';

/// Helper which contains all the needed elements for extending the AudioPlayer
class AudioPlayerHelper {
  /// The used audio player
  AudioPlayer audioPlayer;

  /// This is used to get the time elapsed since the last `start`
  Stopwatch elapsedTimer;

  /// Class constructor
  AudioPlayerHelper({required this.audioPlayer}) : elapsedTimer = Stopwatch();

  /// Test if the elapsed timer value is equals or more than the duration given
  bool isElapsedEqOrAfterDuration(Duration durationToTest) =>
      elapsedTimer.elapsed.compareTo(durationToTest) >= 0;

  /// Only useful in iOS to prevent fatal errors
  static void monitorNotifications(PlayerState value) {}
}
