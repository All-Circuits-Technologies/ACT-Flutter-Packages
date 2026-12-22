// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'dart:async';

import 'package:act_life_cycle/act_life_cycle.dart';
import 'package:act_logger_manager/act_logger_manager.dart';
import 'package:act_music_player_manager/act_music_player_manager.dart';
import 'package:act_test_utility/act_test_utility.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The sounds an application plays.
enum _Sound {
  /// The sound of a button being pressed.
  click,

  /// A sound the application knows nothing about.
  unknown,
}

/// The sounds of the application under test.
class _SoundHelper extends AbstractMusicSoundHelper<_Sound> {
  /// Class constructor
  _SoundHelper()
    : super(
        musicSounds: const {_Sound.click: MusicSound(value: _Sound.click, filePath: "click.mp3")},
      );
}

/// An audio cache which can't be cleared.
class _UnclearableAudioCache extends AudioCache {
  /// Fails, the way a cache whose files can't be deleted does.
  @override
  Future<void> clearAll() => Future<void>.error(StateError("The cache can't be cleared"));
}

/// Runs [body] and returns what it returned, with the lines it wrote to the console.
Future<(T, List<String>)> _withConsoleLines<T>(Future<T> Function() body) async {
  final lines = <String>[];

  final result = await runZoned(
    body,
    zoneSpecification: ZoneSpecification(print: (self, parent, zone, line) => lines.add(line)),
  );

  return (result, lines);
}

/// Initializes [manager] without loading any sound.
///
/// The audio platform answers nothing, and the audio cache already holds a file: the manager
/// considers that another one loaded the sounds, and loads none itself.
Future<void> _initWithoutLoadingSounds(MusicPlayerManager<_Sound> manager) async {
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger
    ..setMockMethodCallHandler(
      const MethodChannel("xyz.luan/audioplayers.global"),
      (call) async => null,
    )
    ..setMockStreamHandler(
      const EventChannel("xyz.luan/audioplayers.global/events"),
      MockStreamHandler.inline(onListen: (arguments, events) {}),
    );

  final initialCache = AudioCache.instance;
  addTearDown(() => AudioCache.instance = initialCache);
  AudioCache.instance = AudioCache()..loadedFiles["click.mp3"] = Uri.file("/click.mp3");

  await manager.initLifeCycle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MusicPlayerManager<_Sound> manager;

  setUp(() async {
    FakeGlobalManager.install();
    manager = MusicPlayerManager<_Sound>(
      audioFilePrefix: "assets/sounds/",
      musicSoundsHelper: _SoundHelper(),
    );
    await _initWithoutLoadingSounds(manager);
  });

  group("MusicPlayerBuilder", () {
    test("depends on the logger manager", () {
      expect(
        MusicPlayerBuilder<_Sound>(
          audioFilePrefix: "assets/sounds/",
          musicSoundsHelper: _SoundHelper(),
        ).dependsOn(),
        [LoggerManager],
      );
    });

    test("builds a manager which reads its sounds from the folder it is given", () {
      final built = MusicPlayerBuilder<_Sound>(
        audioFilePrefix: "assets/sounds/",
        musicSoundsHelper: _SoundHelper(),
      ).factory();

      expect(built.audioFilePrefix, "assets/sounds/");
    });

    test("is a factory of the manager of its sounds, the type the manager is registered with", () {
      expect(
        MusicPlayerBuilder<_Sound>(
          audioFilePrefix: "assets/sounds/",
          musicSoundsHelper: _SoundHelper(),
        ),
        isA<AbsLifeCycleFactory<MusicPlayerManager<_Sound>>>(),
      );
    });
  });

  group("MusicPlayerManager.disposeLifeCycle", () {
    late AudioCache initialCache;

    setUp(() => initialCache = AudioCache.instance);

    tearDown(() => AudioCache.instance = initialCache);

    test("logs an error and ends when the audio cache can't be cleared", () async {
      AudioCache.instance = _UnclearableAudioCache();

      final (_, lines) = await _withConsoleLines(() async {
        await expectLater(manager.disposeLifeCycle(), completes);
      });

      expect(lines.single, allOf(contains("[error]"), contains("[musicPlayer]")));
    });
  });

  group("MusicPlayerManager.play", () {
    test("refuses a sound the application never declared", () async {
      final (_, lines) = await _withConsoleLines(() => manager.play(_Sound.unknown));

      expect(lines.single, contains("[error]"));
    });

    test("plays nothing when the sounds have not been loaded yet", () async {
      await expectLater(manager.play(_Sound.click), completes);
    });
  });

  group("MusicPlayerManager.stop", () {
    test("refuses a sound the application never declared", () async {
      final (_, lines) = await _withConsoleLines(() => manager.stop(_Sound.unknown));

      expect(lines.single, contains("[error]"));
    });

    test("stops nothing when the sounds have not been loaded yet", () async {
      await expectLater(manager.stop(_Sound.click, stopAllSounds: true), completes);
    });
  });

  group("MusicPlayerManager.getDuration", () {
    test("returns nothing for a sound the application never declared", () async {
      final (duration, lines) = await _withConsoleLines(() => manager.getDuration(_Sound.unknown));

      expect(duration, isNull);
      expect(lines.single, contains("[error]"));
    });

    test("returns nothing for a sound which has not been loaded yet", () async {
      final duration = await manager.getDuration(_Sound.click);
      expect(duration, isNull);
    });
  });

  group("MusicPlayerManager.onPlayerComplete", () {
    test("returns no stream for a sound the application never declared", () async {
      final (stream, lines) = await _withConsoleLines(
        () async => manager.onPlayerComplete(_Sound.unknown),
      );

      expect(stream, isNull);
      expect(lines.single, contains("[error]"));
    });

    test("returns no stream for a sound which has not been loaded yet", () {
      expect(manager.onPlayerComplete(_Sound.click), isNull);
    });
  });
}
