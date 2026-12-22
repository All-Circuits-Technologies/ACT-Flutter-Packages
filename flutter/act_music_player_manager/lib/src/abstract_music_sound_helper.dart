// SPDX-FileCopyrightText: 2020 - 2023 Sami Kouatli <sami.kouatli@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Anthony Loiseau <anthony.loiseau@allcircuits.com>
// SPDX-FileCopyrightText: 2023 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_music_player_manager/src/music_sound.dart';

/// Utility methods to manage [MusicSound] enum
abstract class AbstractMusicSoundHelper<T> {
  /// The list of musics
  final Map<T, MusicSound<T>> musicSounds;

  /// The music sound files list
  List<String>? _filesList;

  /// Class constructor
  ///
  /// [musicSounds] is the different [MusicSound] which can be played
  AbstractMusicSoundHelper({required this.musicSounds}) : super();

  /// Get the files list of all the [MusicSound] available
  List<String> getFilesList() {
    if (_filesList == null) {
      _filesList = [];

      for (final sound in musicSounds.values) {
        _filesList!.add(sound.filePath);
      }
    }

    return _filesList!;
  }
}
