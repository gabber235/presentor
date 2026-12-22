import "dart:io";
import "dart:math";

import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_studio/testing.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync("metering"));
  tearDown(() => folder.deleteSync(recursive: true));

  test("sounds kept without a loudness are measured where they lie", () {
    final wav = File("${folder.path}/tone.wav")
      ..writeAsBytesSync(
        wavOf([
          for (var i = 0; i < 48000; i++) (sin(i / 10) * 12000).round(),
        ], rate: 48000),
      );
    final measured = wav.measuredWav(name: "tone");
    final unmeasured = StudioSound.of({
      ...measured.values,
      SoundField.loudness: null,
      SoundField.peak: null,
    }).withCredits(source: "own", license: "CC0-1.0", author: "test");
    final gone = StudioSound(
      hash: "0" * 64,
      name: "gone",
      format: "wav",
      length: 1.seconds,
    );
    final talk = "${folder.path}/talk";
    final library = "${folder.path}/sounds";
    for (final (file, schema) in [
      ("$talk/studio.db", StudioSchema.talk),
      ("$library/${SoundLibrary.file}", StudioSchema.library),
    ]) {
      File(file).parent.createSync(recursive: true);
      StudioStore.create(file, schema: schema)
        ..apply(
          StudioChange(
            [
              for (final sound in [unmeasured, gone])
                RowEdit.sound(sound.hash, sound),
            ],
            audio: {unmeasured.hash: wav.path},
          ),
          folder: File(file).parent.path,
        )
        ..close();
    }
    final folders = AudioFolders(talk: talk, library: library);

    expect(
      folders.meterSounds("$talk/studio.db"),
      2,
      reason: "the sound of the talk and of the library should be measured",
    );
    for (final (file, schema) in [
      ("$talk/studio.db", StudioSchema.talk),
      ("$library/${SoundLibrary.file}", StudioSchema.library),
    ]) {
      final sounds = StudioStore.read(
        file,
        (store) => store.sounds,
        schema: schema,
      );
      final sound = sounds[unmeasured.hash]!;
      expect(
        [sound.loudness, sound.peak, sound.author],
        [measured.loudness, measured.peak, "test"],
        reason: "its loudness should be there and its credits untouched",
      );
      expect(
        sounds[gone.hash]!.loudness,
        isNull,
        reason: "a sound without its audio should stay as it is",
      );
    }
    expect(
      folders.meterSounds("$talk/studio.db"),
      0,
      reason: "a measured sound should not be measured again",
    );
  });

  test("a sound of the library without a hit is measured again", () {
    final wav = File("${folder.path}/tone.wav")
      ..writeAsBytesSync(
        wavOf([
          for (var i = 0; i < 48000; i++)
            (sin(i / 10) * 12000 * min(1, i / 24000)).round(),
        ], rate: 48000),
      );
    final measured = wav.measuredWav(name: "tone");
    final before = StudioSound.of({...measured.values, SoundField.hit: null});
    final library = "${folder.path}/sounds";
    final file = "$library/${SoundLibrary.file}";
    Directory(library).createSync();
    StudioStore.create(file, schema: StudioSchema.library)
      ..apply(
        StudioChange(
          [RowEdit.sound(before.hash, before)],
          audio: {before.hash: wav.path},
        ),
        folder: library,
      )
      ..close();
    final folders = AudioFolders(talk: folder.path, library: library);
    expect(
      [
        folders.meterSounds("${folder.path}/studio.db"),
        folders.meterSounds("${folder.path}/studio.db"),
      ],
      [1, 0],
      reason: "it should be measured for its hit once",
    );
    expect(
      StudioStore.read(
        file,
        (store) => store.sounds,
        schema: StudioSchema.library,
      )[before.hash],
      measured,
      reason: "its hit should be filled in and the rest stay as it was",
    );
  });

  test("a talk without a studio file gets none", () {
    final folders = AudioFolders(talk: folder.path, library: folder.path);
    expect(
      [folders.meterSounds("${folder.path}/studio.db"), folder.listSync()],
      [0, isEmpty],
      reason: "measuring should never make a file",
    );
  });
}
