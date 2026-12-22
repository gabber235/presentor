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

extension on List<StudioClip> {
  /// The rows of a studio file that holds these clips.
  StudioRows get rows => StudioRows.empty
      .apply(
        StudioChange([for (final clip in this) RowEdit.clip(clip.id, clip)]),
      )
      .rows;

  /// The layer of these clips, with the test library.
  StudioLayer get layer => rows.layer.withLibrary(_library());
}

extension on StudioLayer {
  /// The layer after the change [change] makes of it.
  StudioLayer applied(StudioChange Function(StudioLayer layer) change) =>
      clips.rows.apply(change(this)).rows.layer;
}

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
      final change = layer.pinning("S/b", _whooshes[1]);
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

    test("a pin takes any sound of the library, and no other", () {
      final layer = StudioLayer(Overrides.none, const [], library: _library());
      expect(
        StudioRows.empty
            .apply(layer.pinning("S/b", _impactA))
            .rows
            .layer
            .clips
            .single
            .sound,
        PinnedSound(_impactA.hash),
        reason: "one spot may play a sound of another kind's group",
      );
      expect(
        () => StudioLayer(Overrides.none, const []).pinning("S/b", _impactA),
        throwsFormatException,
        reason: "a sound the library lacks could not be played",
      );
    });
  });

  group("a looped beat's pick", () {
    final covering = StudioClip(
      track: ClipTrack.pick,
      key: "L/b/drop",
      sound: PinnedSound(_whooshes.first.hash),
      offset: 20.ms,
      gain: -6,
    );
    final cues = [_cue("L/b#1/drop", 1.seconds), _cue("L/b#2/drop", 2.seconds)];
    final kinds = {"L/b#1/drop": _whoosh, "L/b#2/drop": _whoosh};

    test("pinning one round keeps the covering row's gain and offset", () {
      final after = [
        covering,
      ].layer.applied((layer) => layer.pinning("L/b#2/drop", _whooshes[1]));
      final round = after.clips.where((clip) => clip.id == "L/b#2/drop");
      expect(
        round.single.sound,
        PinnedSound(_whooshes[1].hash),
        reason: "the round's row should pin the chosen sound",
      );
      expect(
        (round.single.gain, round.single.offset, round.single.muted),
        (-6.0, 20.ms, false),
        reason:
            "the round's row should start from the covering row's gain, "
            "offset and mute",
      );
      final placed = placeClips(
        cues,
        after.clips,
        kinds: kinds,
        library: _library(),
      );
      expect(
        [for (final clip in placed) (clip.key, clip.sound.name, clip.gain)],
        [
          ("L/b#1/drop", "whoosh_a", -6 + _whooshes.first.levelAt(.low)),
          ("L/b#2/drop", "whoosh_b", -6 + _whooshes[1].levelAt(.low)),
        ],
        reason: "only the pinned round should change its sound, not its gain",
      );
    });

    test("unpinning one round of a covering pin frees only that round", () {
      final layer = [covering].layer;
      final change = layer.pinning("L/b#2/drop", null);
      expect(
        change.isEmpty,
        isFalse,
        reason:
            "a round the covering row pins is pinned, so unpinning it "
            "should write something",
      );
      final after = layer.applied((_) => change);
      final round = after.clips.where((clip) => clip.id == "L/b#2/drop");
      expect(
        (round.single.sound, round.single.gain, round.single.offset),
        (const AutoSound(), -6.0, 20.ms),
        reason:
            "the round should be left to the library, keeping the covering "
            "row's gain and offset",
      );
      final placed = placeClips(
        cues,
        after.clips,
        kinds: kinds,
        library: _library(),
      );
      expect(
        [for (final clip in placed) clip.clip.sound],
        [PinnedSound(_whooshes.first.hash), const AutoSound()],
        reason: "the first round should keep its pin and the second not",
      );
    });

    test("unpinning a round's own pin under a covering pin keeps it free", () {
      final own = covering.copyWith(
        key: "L/b#2/drop",
        sound: PinnedSound(_whooshes[1].hash),
        offset: Duration.zero,
        gain: 0,
      );
      final after = [
        covering,
        own,
      ].layer.applied((layer) => layer.pinning("L/b#2/drop", null));
      expect(
        after.clips.where((clip) => clip.id == "L/b#2/drop").single.sound,
        const AutoSound(),
        reason:
            "a plain row should stay for the round, or the covering pin "
            "would play there again",
      );
    });

    test("unpinning a round that plays the library's pick changes nothing", () {
      final free = covering.copyWith(sound: const AutoSound());
      expect(
        [free].layer.pinning("L/b#2/drop", null).isEmpty,
        isTrue,
        reason: "a round the library picks for has nothing to unpin",
      );
    });
  });

  group("a pinned pick's cut", () {
    final short = StudioSound(
      hash: _hashOf("whoosh_short"),
      name: "whoosh_short",
      format: "wav",
      length: 200.ms,
      loudness: -18,
      peak: -10,
    );
    SoundLibrary withShort() => SoundLibrary(
      {..._library().sounds, short.hash: short},
      {
        "whoosh": [
          for (final sound in _library().groups["whoosh"]!) sound.hash,
          short.hash,
        ],
        "impact": [_impactA.hash],
      },
    );
    final cut = StudioClip(
      track: ClipTrack.pick,
      key: "S/b",
      sound: PinnedSound(_whooshes.first.hash),
      cutIn: 300.ms,
    );

    test("another sound drops the cut that was made in the one before", () {
      final layer = StudioLayer(Overrides.none, [cut], library: withShort());
      final pinned = StudioRows.of(
        layer,
      ).apply(layer.pinning("S/b", short)).rows.layer.clips.single;
      expect(
        (pinned.sound, pinned.cutIn),
        (PinnedSound(short.hash), null),
        reason: "a cut fits only the wave it was made in",
      );
      expect(
        StudioRows.of(layer)
            .apply(layer.pinning("S/b", _whooshes.first))
            .rows
            .layer
            .clips
            .single
            .cutIn,
        300.ms,
        reason: "choosing the same sound again keeps its cut",
      );
    });

    test("a cut past the pinned sound's end is refused", () {
      final layer = StudioLayer(Overrides.none, [cut], library: _library());
      expect(
        () => layer.checkPickCut(cut.copyWith(cutIn: () => 500.ms)),
        throwsFormatException,
        reason: "a pick cut past its 400 ms library sound should be refused",
      );
      expect(
        () => layer.checkPickCut(cut),
        returnsNormally,
        reason: "a cut within the pinned sound should be taken",
      );
    });

    test("a pinned pick cut past its sound plays for no time", () {
      final placed = placeClips(
        [_cue("S/b", 1.seconds)],
        [cut.copyWith(cutIn: () => 500.ms)],
        kinds: {"S/b": _whoosh},
        library: _library(),
      );
      expect(
        placed.single.played,
        Duration.zero,
        reason: "a cut past the sound's end should keep nothing, never less",
      );
    });
  });

  group("only a pin sets a pick's sound", () {
    final pick = StudioClip(
      track: ClipTrack.pick,
      key: "S/b",
      sound: const AutoSound(),
    );

    test("a pick's sound is not set by text", () {
      for (final text in ["auto", _whooshes.first.hash]) {
        expect(
          () => pick.withText(ClipField.sound, text, sounds: const {}),
          throwsA(
            isA<FormatException>().having(
              (error) => error.message,
              "message",
              contains("presentor studio pin"),
            ),
          ),
          reason: "setting a pick's sound to $text should point to pin",
        );
      }
    });

    test("each track reads its own sound column", () {
      expect(
        [
          ClipTrack.pick.soundOf(null, const {}),
          ClipTrack.pick.soundOf(_impactA.hash, const {}),
          ClipTrack.sound.soundOf(_impactA.hash, {_impactA.hash: _impactA}),
        ],
        [const AutoSound(), PinnedSound(_impactA.hash), TalkSound(_impactA)],
        reason:
            "a pick's column names the library's sound or none, any other "
            "track's a sound of its talk",
      );
      expect(
        () => ClipTrack.sound.soundOf(null, const {}),
        throwsFormatException,
        reason: "a sound clip should need a sound of its talk",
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
