import "dart:io";
import "dart:math";
import "dart:typed_data";

import "package:crypto/crypto.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

/// A mono 16 bit WAV at [rate] of [silent] silence, [loud] of a tone and
/// [silent] silence again.
Uint8List _wav({
  int rate = 48000,
  Duration silent = const Duration(milliseconds: 200),
  Duration loud = const Duration(milliseconds: 600),
}) {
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
      sound: sound,
    );
    store.addClip(clip, source: source, folder: folder.path);
    final copied = File("${folder.path}/audio/${sound.hash}.wav");
    expect(
      copied.existsSync(),
      isTrue,
      reason: "the audio lands in the talk's audio folder by its hash",
    );
    expect(store.clips, [
      clip,
    ], reason: "the clip is placed in the studio file");
    store.addClip(clip, source: source, folder: folder.path);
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
      sound: sound,
    );
    File("${folder.path}/studio.db").deleteSync();
    expect(
      () => store.addClip(clip, source: source, folder: folder.path),
      throwsA(anything),
      reason: "a write never makes a studio file",
    );
    expect(
      File("${folder.path}/audio/${sound.hash}.wav").existsSync(),
      isFalse,
      reason: "audio copied for a clip that was not written is removed",
    );
  });
}
