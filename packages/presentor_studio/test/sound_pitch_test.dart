import "dart:io";
import "dart:math";
import "dart:typed_data";

import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_studio/testing.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

/// The largest step from one sample to the next in [samples].
double _largestStep(List<double> samples) {
  var largest = 0.0;
  for (var index = 1; index < samples.length; index++) {
    largest = max(largest, (samples[index] - samples[index - 1]).abs());
  }
  return largest;
}

/// The frequency of a pure tone in [samples] at [rate], from its rising
/// zero crossings, each placed between its two samples.
double _frequency(List<double> samples, int rate) {
  final crossings = <double>[];
  for (var index = 1; index < samples.length; index++) {
    final (a, b) = (samples[index - 1], samples[index]);
    if (a < 0 && b >= 0) crossings.add(index - 1 + a / (a - b));
  }
  return (crossings.length - 1) * rate / (crossings.last - crossings.first);
}

/// A short hit: a 900 Hz tone that starts at full level and decays, as a
/// click or pop does.
List<double> _hit(int frames) => [
  for (var i = 0; i < frames; i++)
    sin(2 * pi * 900 * i / 48000) * exp(-i / 2400) * 0.9,
];

void main() {
  late Directory folder;

  setUp(() => folder = Directory.systemTemp.createTempSync("sound_pitch"));
  tearDown(() => folder.deleteSync(recursive: true));

  group("a stretch rendered in Dart", () {
    const rate = 48000;
    final tone = Float64List.fromList([
      for (var i = 0; i < rate; i++) sin(2 * pi * 440 * i / rate) * 0.5,
    ]);

    for (final speed in [0.25, 0.6, 1.7, 4.0]) {
      test("at $speed keeps its pitch and its loudness", () {
        final stretched = timeStretched([tone], speed, rate: rate).single;
        expect(
          stretched.length,
          (rate / speed).round(),
          reason: "it should last exactly its frames over the speed",
        );
        expect(
          _frequency(stretched, rate),
          closeTo(440, 6),
          reason: "only its length should change",
        );
        expect(
          stretched.fold<double>(0, (top, sample) => max(top, sample.abs())),
          closeTo(0.5, 0.05),
          reason: "pieces that overlap should add up to one voice",
        );
      });
    }

    test("starts at once and keeps the sides of a stereo sound", () {
      final hit = Float64List.fromList(_hit(9600));
      final quiet = Float64List.fromList([
        for (final sample in hit) sample / 2,
      ]);
      final [left, right] = timeStretched([hit, quiet], 0.5, rate: rate);
      expect(
        left.take(400).toList(),
        hit.take(400).toList(),
        reason: "the start of a hit is what is heard of it",
      );
      expect(
        [
          for (var i = 0; i < left.length; i++) (left[i] - right[i] * 2).abs(),
        ].reduce(max),
        lessThan(1e-9),
        reason: "both sides should move together",
      );
    });
  });

  group("a pitch shift rendered in Dart", () {
    for (final cents in [30, -30, 17, -17]) {
      test("$cents cents never steps further than the source does", () {
        final source = _hit(9600);
        final speed = pow(2, cents / 1200).toDouble();
        final shifted = pitchShifted(source, speed);
        expect(
          shifted.length,
          (source.length / speed).round(),
          reason: "a shift should last exactly the source's frames over speed",
        );
        expect(
          _largestStep(shifted),
          lessThanOrEqualTo(_largestStep(source) * max(1, speed) + 1e-12),
          reason:
              "no sample should jump further from the one before than the "
              "source does at this speed, so a shift adds no click",
        );
        final tail = source
            .sublist(source.length - speed.ceil() - 1)
            .map((sample) => sample.abs())
            .reduce(max);
        expect(
          shifted.first,
          source.first,
          reason: "a shift should start where the source starts",
        );
        expect(
          shifted.last.abs(),
          lessThanOrEqualTo(tail + 1e-12),
          reason:
              "a shift should end no louder than the last samples of the "
              "source, so it adds no edge at its end",
        );
      });
    }

    test("a shifted WAV has its exact length and its new pitch", () {
      const rate = 48000;
      final tone = [
        for (var i = 0; i < rate ~/ 4; i++)
          (sin(2 * pi * 1000 * i / rate) * 0.5 * 32767).round(),
      ];
      final source = File("${folder.path}/tone.wav")
        ..writeAsBytesSync(wavOf(tone, rate: rate));
      final target = File("${folder.path}/build/pitched/tone_30.wav");
      source.pitchedTo(target, 30);

      final read = target.wavSamples();
      final speed = pow(2, 30 / 1200).toDouble();
      expect(
        (read.rate, read.channels.length, read.channels.single.length),
        (rate, 1, (tone.length / speed).round()),
        reason:
            "the shifted file should keep its rate and channels, and "
            "last the source's frames over speed",
      );
      expect(
        1200 * log(_frequency(read.channels.single, rate) / 1000) / ln2,
        closeTo(30, 0.5),
        reason: "a 1 kHz tone shifted 30 cents should play 30 cents higher",
      );
    });

    test("a pick's shifted file is rendered once and kept in build", () {
      const rate = 48000;
      final talk = Directory("${folder.path}/talk")..createSync();
      final library = Directory("${folder.path}/sounds/audio")
        ..createSync(recursive: true);
      final made = File("${folder.path}/pop.wav")
        ..writeAsBytesSync(
          wavOf([
            for (var i = 0; i < 4800; i++)
              (sin(2 * pi * 800 * i / rate) * 0.4 * 32767).round(),
          ], rate: rate),
        );
      final sound = made.measuredWav(name: "pop");
      made.copySync("${library.parent.path}/${sound.file}");
      final folders = AudioFolders(
        talk: talk.path,
        library: library.parent.path,
      );
      final placed = PlacedClip(
        StudioClip(
          track: ClipTrack.pick,
          key: "S/a",
          sound: PinnedSound(sound.hash),
        ),
        sound,
        "S/a",
        Duration.zero,
        cents: 24,
      );

      final path = folders.readyPathOf(placed);
      expect(
        path,
        "${talk.path}/${AudioFolders.pitched}/${sound.hash}_24.wav",
        reason:
            "a shifted pick should be cached in the talk's build folder "
            "by its hash and cents",
      );
      final rendered = File(path).lastModifiedSync();
      expect(
        folders.readyPathOf(placed),
        path,
        reason: "the same shift should be found again",
      );
      expect(
        File(path).lastModifiedSync(),
        rendered,
        reason: "a shift already rendered should not be rendered again",
      );
      expect(
        folders.readyPathOf(
          PlacedClip(placed.clip, sound, "S/b", Duration.zero),
        ),
        "${library.parent.path}/${sound.file}",
        reason: "a pick that is not shifted should play its own file",
      );
    });
  });
}
