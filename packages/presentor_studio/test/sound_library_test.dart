import "dart:io";
import "dart:math";
import "dart:typed_data";

import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_studio/testing.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:sqlite3/sqlite3.dart";
import "package:test/test.dart";

/// A mono 16 bit WAV at 48 kHz: [silent] silence, [loud] of a 1 kHz sine
/// whose peak is [peak] of full scale, and [silent] silence again.
Uint8List _sine({
  double peak = 0.1,
  Duration loud = const Duration(seconds: 1),
  Duration silent = Duration.zero,
}) {
  const rate = 48000;
  final quiet = rate * silent.inMicroseconds ~/ 1000000;
  final tone = rate * loud.inMicroseconds ~/ 1000000;
  return wavOf([
    for (var i = 0; i < quiet; i++) 0,
    for (var i = 0; i < tone; i++)
      (sin(2 * pi * 1000 * i / rate) * peak * 32767).round(),
    for (var i = 0; i < quiet; i++) 0,
  ], rate: rate);
}

void main() {
  late Directory folder;

  setUp(() => folder = Directory.systemTemp.createTempSync("sound_library"));
  tearDown(() => folder.deleteSync(recursive: true));

  File write(String name, Uint8List bytes) =>
      File("${folder.path}/$name")..writeAsBytesSync(bytes);

  group("loudness in Dart", () {
    test("a mono 1 kHz sine at -20 dBFS measures about -20 LUFS", () {
      final sound = write("sine.wav", _sine()).measuredWav(name: "sine");
      expect(
        sound.loudness,
        closeTo(-20.0, 0.3),
        reason:
            "BS.1770 gives one channel of a 1 kHz sine of peak 0.1 -23 LUFS; "
            "a mono file plays on both sides, so it sums as two, 3 dB more",
      );
    });

    test("loudness is of the loud part, after the silence is trimmed", () {
      final bare = write("bare.wav", _sine()).measuredWav(name: "bare");
      final padded = write(
        "padded.wav",
        _sine(silent: 2.seconds),
      ).measuredWav(name: "padded");
      final short = write(
        "short.wav",
        _sine(loud: 150.ms, silent: 300.ms),
      ).measuredWav(name: "short");
      expect(
        padded.loudness,
        closeTo(bare.loudness!, 0.1),
        reason: "silence around a sound should not make it measure quieter",
      );
      expect(
        short.loudness,
        closeTo(bare.loudness!, 0.3),
        reason: "a hit shorter than a loudness window is measured over itself",
      );
    });

    test("a sound hits where it first is about as loud as it gets", () {
      const rate = 48000;
      Uint8List shaped(double Function(double seconds) level) => wavOf([
        for (var i = 0; i < rate; i++)
          (sin(2 * pi * 1000 * i / rate) * level(i / rate) * 20000).round(),
      ], rate: rate);
      final swell = write(
        "swell.wav",
        shaped((at) => at < 0.4 ? at / 0.4 : max(0, 1 - (at - 0.4) / 0.3)),
      ).measuredWav(name: "swell");
      final knock = write(
        "knock.wav",
        shaped((at) => at < 0.1 ? 0 : exp(-(at - 0.1) * 20)),
      ).measuredWav(name: "knock");
      expect(
        swell.hit!.inMilliseconds,
        closeTo(356, 6),
        reason:
            "a sound that swells for 400 ms should hit within 1 dB of its top",
      );
      expect(
        knock.hit!.inMilliseconds,
        closeTo(105, 4),
        reason: "a knock after 100 ms of silence should hit as it is struck",
      );
    });

    test("a sound's peak is measured in dBFS over where it sounds", () {
      final sound = write(
        "half.wav",
        _sine(peak: 0.5, silent: 200.ms),
      ).measuredWav(name: "half");
      expect(
        sound.peak,
        closeTo(-6.02, 0.05),
        reason: "a sine of half of full scale should peak at -6 dBFS",
      );
    });

    test("a loud spike in a quiet sound caps its evening gain", () {
      const rate = 48000;
      final spiky = write(
        "spiky.wav",
        wavOf([
          for (var i = 0; i < rate ~/ 2; i++)
            if (i == rate ~/ 4)
              (0.9 * 32767).round()
            else
              (sin(2 * pi * 1000 * i / rate) * 0.01 * 32767).round(),
        ], rate: rate),
      ).measuredWav(name: "spiky");
      expect(
        spiky.loudness,
        lessThan(StudioSound.evenedLoudness),
        reason: "the spike should not make the sound measure loud",
      );
      expect(
        spiky.peak! + spiky.evenedGain,
        closeTo(StudioSound.peakCeiling, 0.01),
        reason:
            "a quiet sound with a loud spike should be raised only until the "
            "spike reaches -1 dBFS",
      );
    });

    test("twice the amplitude measures 6 dB louder", () {
      final quiet = write("q.wav", _sine()).measuredWav(name: "q");
      final loud = write("l.wav", _sine(peak: 0.2)).measuredWav(name: "l");
      expect(
        loud.loudness! - quiet.loudness!,
        closeTo(6.02, 0.05),
        reason: "loudness should follow the level of the sound",
      );
    });
  });

  group("the library file", () {
    test("a library file has the sounds, groups and conflicts tables", () {
      final path = "${folder.path}/library.db";
      StudioStore.create(path, schema: StudioSchema.library).close();

      final db = sqlite3.open(path);
      addTearDown(db.close);
      expect(
        {
          for (final row in db.select(
            "SELECT name FROM sqlite_master WHERE type = 'table'",
          ))
            row["name"] as String,
        },
        {for (final table in StudioSchema.library.tables) table.name},
        reason: "a library file should hold only the library's tables",
      );
      expect(
        StudioSchema.of(db),
        StudioSchema.library,
        reason: "a library file should say it is one by its application id",
      );
    });

    test("adding a sound copies its audio by hash and puts it in a group", () {
      final library = "${folder.path}/sounds";
      Directory(library).createSync();
      final source = write("whoosh.wav", _sine(silent: 50.ms));
      final store = StudioStore.create(
        "$library/${SoundLibrary.file}",
        schema: StudioSchema.library,
      );
      addTearDown(store.close);

      final sound = source
          .measuredWav(name: "whoosh")
          .withCredits(source: "own", license: "CC0-1.0", author: "Kenney");
      store.apply(
        StudioChange(
          [
            RowEdit.sound(sound.hash, sound),
            RowEdit.group("whoosh", sound.hash),
          ],
          audio: {sound.hash: source.path},
        ),
        folder: library,
      );

      final read = store.library;
      expect(read.groupOf("whoosh"), [
        sound,
      ], reason: "the sound should be in the whoosh group, with its loudness");
      expect(
        File("$library/${sound.file}").existsSync(),
        isTrue,
        reason: "its audio should be copied into sounds/audio by its hash",
      );
      expect(
        read.sounds[sound.hash]?.license,
        "CC0-1.0",
        reason: "the library should keep the license of every sound",
      );
    });

    test(
      "a talk file of schema 3 gains the pick track and the muted column",
      () {
        final path = "${folder.path}/studio.db";
        final db = sqlite3.open(path);
        StudioStore.migrate(db, to: 3);
        db
          ..execute("DROP TABLE clips")
          ..execute(
            "CREATE TABLE clips (id TEXT NOT NULL, key TEXT NOT NULL, track "
            "TEXT NOT NULL, sound TEXT NOT NULL, offset_ms INTEGER NOT NULL "
            "DEFAULT 0, gain_db REAL NOT NULL DEFAULT 0, in_ms INTEGER, out_ms "
            "INTEGER, PRIMARY KEY (id))",
          )
          ..close();

        final store = StudioStore.create(path);
        addTearDown(store.close);
        store.apply(
          StudioChange([
            RowEdit.clip(
              "S/a",
              StudioClip(
                track: ClipTrack.pick,
                key: "S/a",
                sound: const AutoSound(),
                muted: true,
              ),
            ),
          ]),
        );
        expect(
          store.clips.single,
          StudioClip(
            track: ClipTrack.pick,
            key: "S/a",
            sound: const AutoSound(),
            muted: true,
          ),
          reason:
              "a file brought up from schema 3 should hold a pick row whose "
              "sound is left to the library",
        );
      },
    );
  });
}
