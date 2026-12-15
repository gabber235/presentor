import "dart:io";
import "dart:math";
import "dart:typed_data";

import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_cli/presentor_cli.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_studio/testing.dart";
import "package:presentor_test/presentor_test.dart";

final _height = Signal.constant(0.0, debugLabel: "height");

abstract final class _Sounds {
  static const pop = SoundKind("pop");
  static const impact = SoundKind("impact", importance: SoundImportance.high);
}

class _Crash extends Slide {
  const _Crash();

  @override
  String get id => "Crash";

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => Center(
      child: Container(
        width: 40,
        height: 20 + 40 * ref.watch(_height),
        color: const Color(0xFF3366FF),
      ),
    ),
  );

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("crash", (ref) sync* {
      yield* ref.waitFor(100.ms);
      yield* ref.all([
        Beat("a", 300.ms, (time) => _height(1.0, time), sounds: [_Sounds.pop]),
        Beat("b", 300.ms, (time) => _height(1.0, time), sounds: [_Sounds.pop]),
        Beat(
          "c",
          300.ms,
          (time) => _height(1.0, time),
          sounds: [_Sounds.impact],
        ),
      ]);
      yield* ref.waitFor(500.ms);
    });
    yield* ref.stage("after", (ref) sync* {
      yield* ref.waitFor(300.ms);
    });
  }
}

/// The audio of [film], decoded to stereo 48 kHz samples.
Float64List _samples(File film) {
  final result = Process.runSync("ffmpeg", [
    ...["-hide_banner", "-loglevel", "error", "-i", film.path],
    ...["-ac", "2", "-ar", "48000", "-f", "f32le", "-"],
  ], stdoutEncoding: null);
  if (result.exitCode != 0) throw StateError("ffmpeg: ${result.stderr}");
  final bytes = Uint8List.fromList(result.stdout as List<int>);
  return Float64List.fromList(Float32List.sublistView(bytes));
}

/// The highest level of [samples], in dB of full scale.
double _peak(Float64List samples) =>
    20 *
    log(samples.fold<double>(0, (top, value) => max(top, value.abs()))) /
    ln10;

void main() {
  setUpAll(loadAppFonts);
  setUp(Playthrough.forgetShared);

  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync("film_limit"));
  tearDown(() => folder.deleteSync(recursive: true));

  final deck = Deck(
    title: "Crash",
    slides: const [_Crash()],
    designSize: const Size(160, 90),
  );

  /// A library at `sounds/` in [folder]: a pop of a 1000 Hz tone and an
  /// impact of a 400 Hz one, each a 2.5 ms burst near full scale over a quiet
  /// bed of 400 ms, so each is quiet but peaks near 0 dBFS.
  List<StudioSound> library() {
    final sounds = Directory("${folder.path}/sounds/audio")
      ..createSync(recursive: true);
    final path = "${folder.path}/sounds/${SoundLibrary.file}";
    final edits = <RowEdit>[];
    final audio = <String, String>{};
    final made = <StudioSound>[];
    for (final (kind, hertz) in [("pop", 1000), ("impact", 400)]) {
      final file = File("${folder.path}/$kind.wav")
        ..writeAsBytesSync(
          wavOf([
            for (var index = 0; index < 19200; index++)
              (sin(2 * pi * hertz * index / 48000) *
                      (index < 120 ? 0.9 : 0.01) *
                      32767)
                  .round(),
          ], rate: 48000),
        );
      final sound = file
          .measuredWav(name: kind)
          .withCredits(source: "own", license: "CC0-1.0", author: "test");
      made.add(sound);
      edits.addAll([
        RowEdit.sound(sound.hash, sound),
        RowEdit.group(kind, sound.hash),
      ]);
      audio[sound.hash] = file.path;
    }
    StudioStore.create(path, schema: StudioSchema.library)
      ..apply(StudioChange(edits, audio: audio), folder: sounds.parent.path)
      ..close();
    return made;
  }

  testWidgets("loud picks that sound together never peak over -1 dBFS", (
    tester,
  ) async {
    final sounds = library();
    for (final sound in sounds) {
      expect(
        sound.peak! - sound.loudness!,
        greaterThan(20),
        reason:
            "${sound.name} should peak far over its loudness, so evening "
            "would lift it to full scale without a cap",
      );
    }
    final film = File("${folder.path}/crash.mkv");
    final request =
        DeckRequest.parse([
          ...["film", "crash", "--fps", "30", "--output", film.path],
        ]).forRun(
          deck: "crash",
          out: "${folder.path}/out",
          studioFile: "${folder.path}/talk/studio.db",
          libraryFile: "${folder.path}/sounds/${SoundLibrary.file}",
        );
    await runDeckRequest(tester, {"crash": deck}, request);

    final peak = await tester.runAsync(() async => _peak(_samples(film)));
    expect(
      peak,
      lessThanOrEqualTo(StudioSound.peakCeiling + 0.001),
      reason:
          "two pops and a high impact at once should be limited to the "
          "-1 dBFS ceiling in the film, within the one 16 bit step a "
          "rounded sample may land over it",
    );
    expect(
      peak,
      greaterThan(StudioSound.peakCeiling - 3),
      reason: "the limiter should only catch peaks, not quieten the mix",
    );
  });
}
