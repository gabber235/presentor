import "dart:io";
import "dart:math";
import "dart:typed_data";

import "package:crypto/crypto.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_studio/testing.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

import "windows_files.dart";

/// A mono 16 bit WAV at [rate] of [silent] silence, [loud] of a tone and
/// [silent] silence again.
Uint8List _wav({int rate = 48000, Duration? silent, Duration? loud}) {
  silent ??= 200.ms;
  loud ??= 600.ms;
  final quiet = rate * silent.inMicroseconds ~/ 1000000;
  final tone = rate * loud.inMicroseconds ~/ 1000000;
  final samples = [
    for (var i = 0; i < quiet; i++) 0,
    for (var i = 0; i < tone; i++) (sin(i / 10) * 12000).round(),
    for (var i = 0; i < quiet; i++) 0,
  ];
  return wavOf(samples, rate: rate);
}

void main() {
  late Directory folder;

  setUp(() => folder = Directory.systemTemp.createTempSync("studio_sound"));
  tearDown(() => folder.deleteSync(recursive: true));

  test("the audio id covers every chunk including a partial last one", () {
    final bytes = Uint8List.fromList(List.generate(800017, (i) => i % 251));
    final file = File("${folder.path}/long.wav")..writeAsBytesSync(bytes);
    expect(
      file.sha256Hex,
      sha256.convert(bytes).toString(),
      reason: "A streamed recording must keep its Git LFS id",
    );
  });

  test("a long compressed recording measures as loud as its WAV", () {
    final wav = File("${folder.path}/long_take.wav")
      ..writeAsBytesSync(_wav(loud: 8.seconds));
    final flac = File("${folder.path}/long_take.flac");
    final encoded = Process.runSync("ffmpeg", [
      "-loglevel",
      "error",
      "-i",
      wav.path,
      flac.path,
    ]);
    expect(encoded.exitCode, 0, reason: "The fixture must encode");
    final (long, plain) = (
      flac.measured(name: "Take"),
      wav.measured(name: "Take"),
    );
    expect(
      [long.loudness, long.peak],
      [closeTo(plain.loudness!, 0.2), closeTo(plain.peak!, 0.2)],
      reason: "Both meters must follow one rule, a mono file on both sides",
    );
    expect(
      long.hit!.inMilliseconds,
      closeTo(plain.hit!.inMilliseconds, 5),
      reason: "A compressed recording should hit where its WAV does",
    );
  });

  test("a compressed take uses decoded duration and preserves pauses", () {
    final wav = File("${folder.path}/take.wav")..writeAsBytesSync(_wav());
    final mp3 = File("${folder.path}/-take.mp3");
    final encoded = Process.runSync("ffmpeg", [
      "-loglevel",
      "error",
      "-i",
      wav.path,
      mp3.path,
    ]);
    expect(
      encoded.exitCode,
      0,
      reason: "The fixture must encode before the probe runs",
    );
    final sound = mp3.measured(name: "Take");
    expect(
      sound.length,
      1.seconds,
      reason: "MP3 encoder padding is not part of the recording",
    );
    expect(
      sound.start.inMilliseconds,
      closeTo(200, 5),
      reason: "The measured start is on the decoded clock",
    );
    expect(
      sound.end.inMilliseconds,
      closeTo(800, 13),
      reason:
          "Silence at the end can be trimmed for effects, to half the 26 ms "
          "of an MP3 frame, which ffmpeg releases decode to different ends",
    );
    expect(
      sound.loudness,
      closeTo(wav.measured(name: "Take").loudness!, 0.6),
      reason: "A compressed effect measures as loud as its WAV",
    );
    final mislabeled = mp3.copySync("${folder.path}/wrong.wav");
    expect(
      () => mislabeled.measured(name: "Wrong"),
      throwsFormatException,
      reason: "An invalid WAV must fail on import before film export",
    );
  });

  test("a compressed WAV that is imported can be stretched", () {
    final folders = AudioFolders(
      talk: folder.path,
      library: "${folder.path}/library",
    );
    final wav = File("${folder.path}/plain.wav")..writeAsBytesSync(_wav());
    final compressed = File("${folder.path}/compressed.wav");
    final encoded = Process.runSync("ffmpeg", [
      ...["-loglevel", "error", "-i", wav.path],
      ...["-c:a", "pcm_mulaw", compressed.path],
    ]);
    expect(encoded.exitCode, 0, reason: "The fixture must encode");
    final sound = compressed.measured(name: "Take");
    Directory("${folder.path}/audio").createSync();
    compressed.copySync("${folder.path}/${sound.file}");
    final placed = PlacedClip(
      StudioClip(
        id: "take",
        track: ClipTrack.narration,
        key: StudioClip.fixed,
        sound: TalkSound(sound),
        cutIn: 200.ms,
        cutOut: 700.ms,
        fit: ClipFit.stretch,
        length: 1.seconds,
      ),
      sound,
      StudioClip.fixed,
      Duration.zero,
    );
    final ready = File(folders.readyPathOf(placed));
    expect(
      ready.measuredWav(name: "Ready").length,
      2.seconds,
      reason: "What Studio accepts it should also play slower",
    );
    expect(
      ready.parent.listSync(),
      hasLength(1),
      reason: "No half made file should stay behind",
    );
  });

  test("a WAV is measured in Dart: its length and where it sounds", () {
    final file = File("${folder.path}/take.wav")..writeAsBytesSync(_wav());
    final sound = file.measuredWav(name: "take");
    expect(
      sound.hash,
      sha256.convert(file.readAsBytesSync()).toString(),
      reason: "a sound is named by the sha256 of its bytes",
    );
    expect(sound.format, "wav", reason: "the format is the file's");
    expect(
      sound.length,
      1000.ms,
      reason: "200 ms silence, 600 ms tone and 200 ms silence last a second",
    );
    expect(
      (sound.start - 200.ms).inMilliseconds.abs() <= 2,
      isTrue,
      reason: "it sounds from where the tone starts, got ${sound.start}",
    );
    expect(
      (sound.end - 800.ms).inMilliseconds.abs() <= 2,
      isTrue,
      reason: "it sounds until where the tone ends, got ${sound.end}",
    );
  });

  test("silence shorter than 10 ms counts as sound, as ffmpeg's rule", () {
    final short = File("${folder.path}/short.wav")
      ..writeAsBytesSync(_wav(silent: 5.ms));
    final long = File("${folder.path}/long.wav")
      ..writeAsBytesSync(_wav(silent: 20.ms));

    final shortSound = short.measuredWav(name: "short");
    expect(
      shortSound.start,
      Duration.zero,
      reason: "5 ms of silence before the tone is too short to cut",
    );
    expect(
      shortSound.end,
      shortSound.length,
      reason: "5 ms of silence after the tone is too short to cut",
    );
    final longSound = long.measuredWav(name: "long");
    expect(
      longSound.start,
      20.ms,
      reason: "20 ms of silence before the tone is cut",
    );
    expect(
      longSound.end,
      longSound.length - 20.ms,
      reason: "20 ms of silence after the tone is cut",
    );
  });

  test("a mono sound measures as loud as its stereo copy, as both sides", () {
    final tone = [
      for (var i = 0; i < 48000; i++) (sin(i / 10) * 12000).round(),
    ];
    final mono = File("${folder.path}/mono.wav")
      ..writeAsBytesSync(wavOf(tone, rate: 48000));
    final stereo = File("${folder.path}/stereo.wav")
      ..writeAsBytesSync(
        wavOf(
          [
            for (final sample in tone) ...[sample, sample],
          ],
          rate: 48000,
          channels: 2,
        ),
      );
    final monoSound = mono.measuredWav(name: "mono");
    final stereoSound = stereo.measuredWav(name: "stereo");
    expect(
      monoSound.loudness,
      closeTo(stereoSound.loudness!, 0.01),
      reason:
          "a mono sound plays on both sides at unity, so BS.1770 should sum "
          "it as two channels, as loud as the stereo file of it",
    );
    expect(
      monoSound.peak,
      closeTo(stereoSound.peak!, 1e-9),
      reason: "the peak of a side is the same for both",
    );
  });

  test("a file that is no WAV is refused", () {
    final file = File("${folder.path}/x.wav")..writeAsStringSync("nope");
    expect(
      () => file.measuredWav(name: "x"),
      throwsFormatException,
      reason: "bytes without a RIFF WAVE header are no WAV",
    );
  });

  test("adding a clip copies its audio by content and places it", () {
    final store = StudioStore.create("${folder.path}/studio.db");
    addTearDown(store.close);
    final source = File("${folder.path}/take.wav")..writeAsBytesSync(_wav());
    final sound = source.measuredWav(name: "take");
    final clip = StudioClip(
      track: ClipTrack.voice,
      key: "Launch/intro",
      sound: TalkSound(sound),
    );
    store.apply(
      StudioChange(
        [RowEdit.clip(clip.id, clip)],
        audio: {clip.sound.hash!: source.path},
      ),
      folder: folder.path,
    );
    final copied = File("${folder.path}/audio/${sound.hash}.wav");
    expect(
      copied.existsSync(),
      isTrue,
      reason: "the audio lands in the talk's audio folder by its hash",
    );
    expect(store.clips, [
      clip,
    ], reason: "the clip is placed in the studio file");
    store.apply(
      StudioChange(
        [RowEdit.clip(clip.id, clip)],
        audio: {clip.sound.hash!: source.path},
      ),
      folder: folder.path,
    );
    expect(
      Directory("${folder.path}/audio").listSync(),
      hasLength(1),
      reason: "the same audio added twice is one file",
    );
  });

  test("a clip that cannot be written takes its new audio back out", () {
    final store = StudioStore.create("${folder.path}/studio.db");
    addTearDown(store.close);
    final source = File("${folder.path}/take.wav")..writeAsBytesSync(_wav());
    final sound = source.measuredWav(name: "take");
    final clip = StudioClip(
      track: ClipTrack.voice,
      key: "Launch/intro",
      sound: TalkSound(sound),
    );
    File("${folder.path}/studio.db").deleteSync();
    expect(
      () => store.apply(
        StudioChange(
          [RowEdit.clip(clip.id, clip)],
          audio: {clip.sound.hash!: source.path},
        ),
        folder: folder.path,
      ),
      throwsA(anything),
      reason: "a write never makes a studio file",
    );
    expect(
      File("${folder.path}/audio/${sound.hash}.wav").existsSync(),
      isFalse,
      reason: "audio copied for a clip that was not written is removed",
    );
  }, skip: replacedWhileOpen);
}
