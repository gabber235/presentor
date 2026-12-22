import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

StudioSound _sound(String name, Duration length, {Duration? hit}) =>
    StudioSound(
      hash: name.codeUnits
          .map((unit) => unit.toRadixString(16).padLeft(2, "0"))
          .join()
          .padRight(64, "0"),
      name: name,
      format: "wav",
      length: length,
      loudness: -18,
      peak: -10,
      hit: hit,
    );

const _draw = SoundKind(
  "draw",
  landing: SoundLanding.start,
  ending: SoundEnding.beat,
);
const _whoosh = SoundKind("whoosh");

final _long = _sound("long", 2.seconds, hit: 400.ms);
final _bed = _sound("bed", 4.seconds);
final _theme = _sound("theme", 5.seconds);

/// Places the pick of a beat that starts at 1 s and ends at 1.6 s, with the
/// presenter's [row].
PlacedClip _placed({
  SoundKind kind = _draw,
  StudioClip? row,
  SoundLibrary? library,
}) => placeClips(
  [
    (key: "S/line", kind: StudioKind.beat, at: 1.seconds),
    (key: "S/line@end", kind: StudioKind.mark, at: 1600.ms),
  ],
  [?row],
  kinds: {"S/line": kind},
  library:
      library ??
      SoundLibrary(
        {_long.hash: _long},
        {
          "draw": [_long.hash],
          "whoosh": [_long.hash],
        },
      ),
).single;

StudioClip _row({
  ClipFit? fit,
  Duration? length,
  Duration? cutIn,
  Duration? cutOut,
  Duration fadeOut = Duration.zero,
}) => StudioClip(
  track: ClipTrack.pick,
  key: "S/line",
  sound: PinnedSound(_long.hash),
  fit: fit,
  length: length,
  cutIn: cutIn,
  cutOut: cutOut,
  fadeOut: fadeOut,
);

StudioClip _music(
  String id,
  StudioSound sound,
  String key, {
  bool loop = false,
  String? until,
  Duration? handover,
  Duration fadeOut = Duration.zero,
}) => StudioClip(
  track: ClipTrack.music,
  id: id,
  key: key,
  sound: TalkSound(sound),
  loop: loop,
  until: until,
  handover: handover,
  fadeOut: fadeOut,
);

final _stages = <StudioCue>[
  (key: "S/a", kind: StudioKind.stage, at: Duration.zero),
  (key: "S/b", kind: StudioKind.stage, at: 10.seconds),
  (key: "S/c", kind: StudioKind.stage, at: 20.seconds),
];

void main() {
  group("a sound beside its beat", () {
    test("of a kind that ends with its beat is cut there with a fade", () {
      final placed = _placed();
      expect(
        (placed.end, placed.fadeOut),
        (1600.ms, PlacedClip.cutFade),
        reason: "a drawing sound is over once its line is",
      );
    });

    test("of any other kind rings on", () {
      final placed = _placed(kind: _whoosh);
      expect(
        placed.end - placed.start,
        2.seconds,
        reason: "a whoosh may end by itself",
      );
    });

    test("ends where the presenter cut it, also past the beat", () {
      expect(
        _placed(row: _row(cutOut: 900.ms)).end,
        1900.ms,
        reason: "a cut by hand wins over the end of the beat",
      );
    });

    test("is cut with any beat once told to", () {
      final placed = _placed(
        kind: _whoosh,
        row: _row(fit: ClipFit.cut, fadeOut: 300.ms),
      );
      expect(
        (placed.lands, placed.end, placed.fadeOut),
        (1.seconds, 1600.ms, 300.ms),
        reason: "it still lands on its hit, and keeps the fade it was given",
      );
    });

    test("is stretched to end with its beat", () {
      final placed = _placed(row: _row(fit: ClipFit.stretch));
      expect(
        (placed.start, (placed.end - 1600.ms).abs() < 2.ms, placed.rendered),
        (1.seconds, true, true),
        reason: "all of the sound plays within the beat",
      );
      final led = _placed(
        kind: _whoosh,
        row: _row(fit: ClipFit.stretch),
      );
      expect(
        (led.lands, (led.end - 1600.ms).abs() < 2.ms),
        (1.seconds, true),
        reason: "a sound with a run up still hits on its moment",
      );
    });

    test("is stretched to a length of its own", () {
      final placed = _placed(
        row: _row(fit: ClipFit.stretch, length: 3.seconds, cutIn: 500.ms),
      );
      expect(
        (placed.stretch, placed.end - placed.start, placed.from),
        (0.5, 3.seconds, 1.seconds),
        reason: "what is left of it plays at half speed",
      );
    });

    test("is never stretched beyond what still sounds like it", () {
      expect(
        _placed(
          row: _row(fit: ClipFit.stretch, length: 60.seconds),
        ).stretch,
        PlacedClip.stretches.slowest,
        reason: "a sound at a tenth of its speed is noise",
      );
    });

    test("has the file of its stretch to itself", () {
      const folders = AudioFolders(talk: "talk", library: "sounds");
      expect(
        folders.pathOf(
          _placed(
            row: _row(fit: ClipFit.stretch, length: 4.seconds),
          ),
        ),
        "talk/build/pitched/${_long.hash}_0_500.wav",
        reason: "another length is another rendering",
      );
    });
  });

  test("a kind that ends with its beat picks a sound of about its length", () {
    final sounds = [
      for (var tenth = 2; tenth <= 24; tenth += 2)
        _sound("stroke$tenth", (tenth * 100).ms),
    ];
    final library = SoundLibrary(
      {for (final sound in sounds) sound.hash: sound},
      {
        "draw": [for (final sound in sounds) sound.hash],
      },
    );
    final heard = _placed(library: library).sound.length;
    expect(
      heard >= 600.ms && heard <= 1.seconds,
      isTrue,
      reason: "a line of 600 ms should get a short stroke, not $heard",
    );
  });

  group("music", () {
    test("plays once unless it loops", () {
      final placed = placeClips(_stages, [
        _music("bed", _bed, "S/a"),
      ], length: 30.seconds).single;
      expect(
        (placed.loops, placed.end),
        (false, 4.seconds),
        reason: "looping is off until it is asked for",
      );
    });

    test("loops until the play ends, round on round", () {
      final placed = placeClips(_stages, [
        _music("bed", _bed, "S/a", loop: true, fadeOut: 1.seconds),
      ], length: 30.seconds).single;
      expect(placed.end, 30.seconds, reason: "it fills the talk");
      final mix = [placed].mixFrom(5.seconds);
      expect(
        [for (final part in mix.take(3)) (part.delay, part.seek, part.plays)],
        [
          (Duration.zero, 1.seconds, 3.seconds),
          (3.seconds, Duration.zero, 4.seconds),
          (7.seconds, Duration.zero, 4.seconds),
        ],
        reason: "each round starts where the one before it stops",
      );
      expect(
        [for (final part in mix) part.fades.length],
        [0, 0, 0, 0, 0, 0, 1],
        reason: "only the last round fades out",
      );
    });

    test("fades to the next piece over its own time", () {
      final placed = placeClips(_stages, [
        _music("bed", _bed, "S/a", loop: true, handover: 2.seconds),
        _music("theme", _theme, "S/b"),
      ], length: 30.seconds);
      expect(
        placed.first.end,
        12.seconds,
        reason: "the first piece fades out for two seconds",
      );
      expect(
        [placed.first].mixFrom(Duration.zero).last.startsAt,
        1,
        reason: "the last round starts before the fade",
      );
    });

    test("stops where it is told to", () {
      final placed = placeClips(_stages, [
        _music("bed", _bed, "S/a", loop: true, until: "S/c"),
      ], length: 30.seconds).single;
      expect(
        (placed.fadeAt, placed.end),
        (20.seconds, 20300.ms),
        reason: "it fades out as the third stage starts",
      );
    });

    test("is the only thing that loops", () {
      expect(
        () => StudioClip(
          track: ClipTrack.sound,
          id: "tick",
          key: "S/a",
          sound: TalkSound(_bed),
          loop: true,
        ),
        throwsFormatException,
        reason: "an effect that never ends is a mistake",
      );
    });
  });

  test("a clip keeps its fit and its loop through its row", () {
    final clip = _music("bed", _bed, "S/a", loop: true, until: "S/b");
    expect(
      StudioClip.ofRow(clip.toRow(), {_bed.hash: _bed}),
      clip,
      reason: "the file should hold every setting",
    );
    final row = _row(fit: ClipFit.stretch, length: 700.ms);
    expect(
      StudioClip.ofRow(row.toRow(), const {}),
      row,
      reason: "the file should hold how a pick fits",
    );
  });
}
