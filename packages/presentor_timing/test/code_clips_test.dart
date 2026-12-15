import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

/// A made up sha256 of the audio called [name], the same for one name.
String _hashOf(String name) => [
  for (final unit in name.codeUnits) unit.toRadixString(16).padLeft(2, "0"),
].join().padRight(64, "0").substring(0, 64);

StudioSound _sound(String name) => StudioSound(
  hash: _hashOf(name),
  name: name,
  format: "wav",
  length: 400.ms,
  loudness: -18,
  peak: -10,
  source: "https://example.org/$name",
  license: "CC0-1.0",
  author: "Example",
);

const _whoosh = SoundKind("whoosh", importance: SoundImportance.low);
const _impact = SoundKind("impact", importance: SoundImportance.high);

final _whooshes = [_sound("whoosh_a"), _sound("whoosh_b")];
final _impactA = _sound("impact_a");

SoundLibrary _library() => SoundLibrary(
  {
    for (final sound in [..._whooshes, _impactA]) sound.hash: sound,
  },
  {
    "whoosh": [for (final sound in _whooshes) sound.hash],
    "impact": [_impactA.hash],
  },
);

StudioCue _cue(String key, Duration at) => (
  key: key,
  kind: ScriptKey.isMark(key) ? StudioKind.mark : StudioKind.beat,
  at: at,
);

void main() {
  group("cues of marks and ends", () {
    test("a beat's end is a mark of its own key", () {
      expect(
        ScriptKey.end("Launch/fall/drop"),
        "Launch/fall/drop@${ScriptKey.endMark}",
        reason: "the end of a beat should be cued under the beat's end mark",
      );
      expect(
        ScriptKey.isMark(ScriptKey.end("Launch/fall/drop")),
        isTrue,
        reason: "the end of a beat should read as a mark key",
      );
    });

    test("a hit names the cue it plays with", () {
      expect(
        [
          _whoosh.keyIn("S/b"),
          _whoosh.at("arrive").keyIn("S/b"),
          _whoosh.atEnd.keyIn("S/b"),
        ],
        ["S/b", "S/b@arrive", "S/b@end"],
        reason:
            "a kind hits the beat's own cue, its mark's or its end's, by key",
      );
    });
  });

  group("code clips", () {
    test("a beat with several sounds plays each at its hit", () {
      final placed = placeClips(
        [_cue("S/b", 1.seconds), _cue("S/b@end", 1.seconds + 600.ms)],
        const [],
        kinds: {"S/b": _whoosh, "S/b@end": _impact},
        library: _library(),
      );
      expect(
        [for (final clip in placed) (clip.key, clip.kind, clip.start)],
        [("S/b", _whoosh, 1.seconds), ("S/b@end", _impact, 1600.ms)],
        reason:
            "a whoosh at the start and an impact at the end should both play",
      );
      expect(
        placed.last.sound,
        _impactA,
        reason: "a placed pick should carry the sound it plays",
      );
    });

    test("a plain sound clip plays at a mark's cue", () {
      final tick = _sound("tick");
      final placed = placeClips(
        [_cue("S/b", 1.seconds), _cue("S/b@hit", 1.seconds + 250.ms)],
        [
          StudioClip(
            id: "tick",
            track: ClipTrack.sound,
            key: "S/b@hit",
            sound: TalkSound(tick),
          ),
        ],
      );
      expect(
        [for (final clip in placed) (clip.key, clip.start, clip.sound)],
        [("S/b@hit", 1250.ms, tick)],
        reason: "a sound clip keyed by a mark should start at the mark",
      );
    });

    test("a pick row overrides the clip its code declares", () {
      final placed = placeClips(
        [_cue("S/b", 1.seconds)],
        [
          StudioClip(
            track: ClipTrack.pick,
            key: "S/b",
            sound: PinnedSound(_whooshes[1].hash),
            offset: -20.ms,
          ),
        ],
        kinds: {"S/b": _whoosh},
        library: _library(),
      );
      expect(
        (placed.single.sound, placed.single.start, placed.single.kind),
        (_whooshes[1], 980.ms, _whoosh),
        reason:
            "a pin should play its library sound, nudged, as a pick of the "
            "kind its code declares",
      );
    });

    test("a pick row with no code clip plays nothing", () {
      final placed = placeClips(
        [_cue("S/b", 1.seconds)],
        [
          StudioClip(
            track: ClipTrack.pick,
            key: "S/b",
            sound: PinnedSound(_whooshes[0].hash),
          ),
        ],
        library: _library(),
      );
      expect(
        placed,
        isEmpty,
        reason: "a pick row whose beat no longer hits a kind should not play",
      );
    });

    test("a muted pick is not the last sound of its kind", () {
      List<PlacedClip> place(List<StudioClip> rows) => placeClips(
        [_cue("S/a", 1.seconds), _cue("S/b", 1.seconds + 200.ms)],
        rows,
        kinds: {"S/a": _whoosh, "S/b": _whoosh},
        library: _library(),
      );
      final alone = placeClips(
        [_cue("S/b", 1.seconds + 200.ms)],
        const [],
        kinds: {"S/b": _whoosh},
        library: _library(),
      ).single;
      final after = place([
        StudioClip(
          track: ClipTrack.pick,
          key: "S/a",
          sound: const AutoSound(),
          muted: true,
        ),
      ]).single;
      expect(
        (after.sound, after.cents),
        (alone.sound, 0),
        reason:
            "the pick after a muted one should play as if the muted one "
            "never sounded: its own seeded sound at its own pitch",
      );
    });
  });

  group("pins point into the library", () {
    test("a pin writes the library hash with no copy", () {
      final layer = StudioLayer(Overrides.none, const [], library: _library());
      final change = layer.pinning("S/b", "whoosh", _whooshes[1]);
      expect(
        [...change.audio.keys, ...change.brings.keys],
        isEmpty,
        reason: "a pin should copy neither audio nor a sound row into the talk",
      );
      final applied = StudioRows.empty.apply(change).rows;
      expect(
        applied.rowsOf(StudioTable.sounds),
        isEmpty,
        reason: "the talk should hold no sound row for a pin",
      );
      expect(
        applied.layer.clips.single.sound,
        PinnedSound(_whooshes[1].hash),
        reason: "the pick row should name the library sound by its hash",
      );
    });

    test("a pin of a sound outside the kind's group is refused", () {
      final layer = StudioLayer(Overrides.none, const [], library: _library());
      expect(
        () => layer.pinning("S/b", "whoosh", _impactA),
        throwsFormatException,
        reason: "a pin should name a sound of its kind's group",
      );
    });
  });

  group("kinds", () {
    test("a kind is keyed by its name", () {
      expect(
        const SoundKind("whoosh"),
        _whoosh,
        reason: "two declarations of one kind should be the one kind",
      );
    });
  });
}
