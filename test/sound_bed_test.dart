import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

StudioSound _sound(String name, {int copy = 0}) => StudioSound(
  hash: "$copy${name.codeUnits.map((unit) => unit.toRadixString(16)).join()}"
      .padRight(64, "0"),
  name: name,
  format: "wav",
  length: 10.seconds,
);

SoundBook _book(
  List<StudioSound> library, {
  List<StudioSound> talk = const [],
}) => SoundBook(
  StudioLayer(Overrides.none, [
    for (final sound in talk)
      StudioClip(
        id: sound.name,
        key: "Slide/stage",
        track: ClipTrack.sound,
        sound: TalkSound(sound),
      ),
  ]).withLibrary(
    SoundLibrary({for (final sound in library) sound.hash: sound}, const {}),
  ),
);

final _intensity = Signal.constant(0.0, debugLabel: "intensity");

void main() {
  test("speech retains its authored recording level", () {
    final sound = StudioSound(
      hash: "1".padRight(64, "0"),
      name: "speech",
      format: "wav",
      length: 10.seconds,
      loudness: -12,
      peak: -2,
    );
    final book = _book([sound]);
    final source = book.sourceOf(
      const SoundTrack("speech", gain: -3),
      part: LiveSoundPart.voice,
    )!;
    expect(
      source.gain,
      -3,
      reason: "A mastered voice must keep its recorded balance",
    );
    expect(
      book.sourceOf(const SoundTrack("speech"))!.gain,
      -6,
      reason: "Music still uses measured loudness",
    );
  });
  SoundBed quiz() => SoundBed.stems([
    const SoundTrack("calm"),
    SoundTrack("tense", level: _intensity),
  ]);

  test("two beds that say the same are one bed", () {
    expect(quiz(), quiz(), reason: "a bed made again should be the same");
    expect(
      SoundBed.shuffle(const [SoundTrack("calm")], seed: 1),
      isNot(SoundBed.shuffle(const [SoundTrack("calm")], seed: 2)),
      reason: "another seed should be another bed",
    );
    expect(
      SoundBed.loop(const SoundTrack("calm")),
      isNot(SoundBed.once(const SoundTrack("calm"))),
      reason: "a loop should not be the same as playing once",
    );
  });

  test("a track is a sound of the talk before one of the library", () {
    final own = _sound("fire", copy: 1);
    final book = _book([_sound("fire"), _sound("rain")], talk: [own]);
    expect(
      book.sourceOf(const SoundTrack("fire"))?.sound,
      own,
      reason: "the talk's own fire should win",
    );
    expect(
      book.sourceOf(const SoundTrack("rain"))?.inLibrary,
      isTrue,
      reason: "the rain should come from the library",
    );
    expect(
      book.sourceOf(const SoundTrack("wind")),
      isNull,
      reason: "a sound nobody has should not be found",
    );
    expect(
      _book([
        _sound("fire"),
        _sound("fire", copy: 1),
      ]).sourceOf(const SoundTrack("fire")),
      isNull,
      reason: "a name two sounds have should not be guessed",
    );
    expect(
      book.sourceOf(SoundTrack("rain", from: 11.seconds)),
      isNull,
      reason: "a cut past the end keeps nothing to play",
    );
  });

  test("a missing stem leaves its level to the first that is there", () {
    final bed = _book([_sound("calm")]).find(
      SoundBed.stems([
        SoundTrack("calm", level: _intensity),
        const SoundTrack("tense"),
      ]),
    );
    expect(bed.levelsIn((_) => 0), [
      1,
    ], reason: "the stem that is there should carry the piece");
    expect(
      bed.missing.single.name,
      "tense",
      reason: "the missing stem should be named",
    );
  });

  test("a level that is no number is silence", () {
    expect(
      SoundTrack("calm", level: _intensity).levelIn((_) => double.nan),
      0,
      reason: "a broken level should never reach the speakers",
    );
  });

  test("a derived lane follows what it is derived from", () {
    final signals = Signals();
    final victory = SoundBed.once(const SoundTrack("fanfare"));
    signals.derive(
      SoundLane.music,
      (read) => read.read(_intensity) >= 1 ? victory : quiz(),
    );
    final changes = <SoundBed?>[];
    signals
      ..listen(SoundLane.music, (_, bed) => changes.add(bed))
      ..set(_intensity, 1.0);
    expect(
      [signals.read(SoundLane.music), changes.last],
      [victory, victory],
      reason: "the rule should choose the victory music",
    );
  });
}
