/// Tests of live playback on the test clock, without a window or speakers.
library;

import "dart:io";
import "dart:math";

import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/recording_output.dart";
import "package:presentor_launcher/src/studio/live_sound_player.dart";
import "package:presentor_studio/presentor_studio.dart";

/// Runs the launcher's sound player against a recording output. Pass
/// `tester.binding.clock.now` and advance the clock with `tester.pump`.
class SoundProbe {
  /// Opens [deck] with [library] on the test [clock].
  SoundProbe(Deck deck, DateTime Function() clock, {SoundLibrary? library})
    : show = Presentor(
        signals: Signals(overrides: deck.presentedOverrides),
        slides: deck.slides,
        reviewAdvance: deck.reviewAdvance,
      ),
      _output = RecordingOutput(clock),
      _layer = ValueNotifier(deck.studio ?? StudioLayer.none) {
    if (library != null) _layer.value = _layer.value.withLibrary(library);
    show.playthrough.playAhead(() => true);
    _player = LiveSoundPlayer(
      layer: _layer,
      liveEffects: deck.liveEffects,
      open: () => _output,
      setting: setting,
    );
    _leave = _player.follow(show);
  }

  /// Reads the library and checks for missing recordings and Git LFS pointers.
  static SoundLibrary readLibrary(String folder) {
    final library = SoundLibrary.of(
      StudioStore.read(
        "$folder/${SoundLibrary.file}",
        (store) => store.rows,
        schema: StudioSchema.library,
      ),
    );
    final files = AudioFolders(talk: folder, library: folder);
    for (final sound in library.sounds.values) {
      final clip = BedSource(sound, inLibrary: true).placedAt(Duration.zero);
      final file = File(files.sourceOf(clip));
      if (!file.existsSync() ||
          file.lengthSync() == 0 ||
          (file.lengthSync() < 1024 &&
              String.fromCharCodes(
                file.readAsBytesSync(),
              ).startsWith("version https://git-lfs.github.com/spec/"))) {
        throw StateError(
          "Missing recording or Git LFS pointer for ${sound.name}",
        );
      }
    }
    return library;
  }

  /// The presentation to navigate.
  final Presentor show;

  /// The same mixer switches and levels the presenter controls.
  final setting = LiveSoundSetting()..value = const LiveSoundChoice(on: true);
  final RecordingOutput _output;
  final ValueNotifier<StudioLayer> _layer;
  late final LiveSoundPlayer _player;
  late final VoidCallback _leave;

  /// Time since the output opened, on the same clock as [clips].
  Duration get now => _output.now;

  /// Advances the presentation to the current test time.
  void tick() => show.tick(_output.now);

  /// Applies the same private audio gate as the live presentation host.
  void secretsHidden(bool hidden) => _player.secretsHidden(hidden);

  /// Navigates and changes the mixer in a reproducible order. [advance]
  /// drives the test clock and presentation together. [check] can inspect
  /// every move or let groups of moves settle before checking a destination.
  Future<void> walk({
    required int seed,
    required int steps,
    required Future<void> Function(Duration) advance,
    required Future<void> Function(int step, String trace) check,
  }) async {
    final random = Random(seed);
    final history = <String>[];
    final moves = <String, void Function()>{
      "back": show.previousStage,
      "previous": show.previousSlide,
      "next": show.nextStage,
      "skip": show.skipToNextSlide,
      "resume": show.returnToLive,
      "restart": show.restartStage,
      "music": () =>
          setting.value = setting.value.toggledPart(LiveSoundPart.music),
      "sound": () => setting.value = setting.value.toggled(),
      "jump": () {
        final slide = random.nextInt(show.slides.length);
        show.jumpTo(
          PresentationPosition(
            slide,
            random.nextInt(show.playthrough.stageCount(slide)),
          ),
        );
      },
    };
    final waits = [Duration.zero, 10.ms, 60.ms, 80.ms, 250.ms, 1.seconds];
    for (var step = 0; step < steps; step++) {
      final move = moves.keys.elementAt(random.nextInt(moves.length));
      final wait = waits[random.nextInt(waits.length)];
      history.add("$move/${wait.inMilliseconds}");
      if (history.length > 12) history.removeAt(0);
      final trace = "seed $seed step $step ${history.join(" ")}";
      try {
        moves[move]!();
        await advance(wait);
        await check(step, trace);
      } catch (error, stack) {
        Error.throwWithStackTrace(StateError("$trace\n$error"), stack);
      }
    }
  }

  /// The current gain of each sounding bed voice, including the mixer.
  Iterable<({String name, double gain})> beds(LiveSoundPart part) sync* {
    for (final bed in _output.beds) {
      if (bed.part != part) continue;
      final gain = bed.gain * (_output.levels[part] ?? 1);
      if (gain > 0) yield (name: bed.name, gain: gain);
    }
  }

  /// Requests for individual clips, including their scheduled starts.
  List<({String name, Duration at, LiveSoundPart part, int cents})> get clips =>
      List.unmodifiable([
        for (final voice in _output.voices)
          (
            name: voice.clip.sound.name,
            at: voice.at,
            part: voice.part,
            cents: voice.clip.cents,
          ),
      ]);

  /// Ends the presentation and releases the player's timers and voices.
  Future<void> dispose() async {
    _leave();
    await _player.dispose();
    show.dispose();
    setting.dispose();
    _layer.dispose();
  }
}
