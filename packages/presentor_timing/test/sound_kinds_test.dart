import "dart:math";

import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

/// A made up sha256 of the audio called [name], the same for one name.
String _hashOf(String name) => [
  for (final unit in name.codeUnits) unit.toRadixString(16).padLeft(2, "0"),
].join().padRight(64, "0").substring(0, 64);

StudioSound _sound(String name, {double loudness = -18, Duration? hit}) =>
    StudioSound(
      hash: _hashOf(name),
      name: name,
      format: "wav",
      length: 400.ms,
      start: 20.ms,
      end: 300.ms,
      loudness: loudness,
      peak: -10,
      hit: hit,
      source: "https://kenney.nl/assets/interface-sounds",
      license: "CC0-1.0",
      author: "Kenney",
    );

const _whoosh = SoundKind("whoosh", importance: SoundImportance.low);
const _pop = SoundKind("pop");
const _impact = SoundKind("impact", importance: SoundImportance.high);

typedef _Hit = ({StudioCue cue, SoundKind kind});

_Hit _cue(String key, Duration at, SoundKind kind) =>
    (cue: (key: key, kind: StudioKind.beat, at: at), kind: kind);

List<PlacedClip> _place(
  Iterable<_Hit> hits,
  Iterable<StudioClip> clips, {
  SoundLibrary library = SoundLibrary.none,
}) => placeClips(
  [for (final hit in hits) hit.cue],
  clips,
  kinds: {for (final hit in hits) hit.cue.key: hit.kind},
  library: library,
);

final _whooshes = [
  _sound("whoosh_a"),
  _sound("whoosh_b", loudness: -24),
  _sound("whoosh_c", loudness: -12),
];

SoundLibrary _library() => SoundLibrary(
  {
    for (final sound in [..._whooshes, _sound("pop_a"), _sound("impact_a")])
      sound.hash: sound,
  },
  {
    "whoosh": [for (final sound in _whooshes) sound.hash],
    "pop": [_hashOf("pop_a")],
    "impact": [_hashOf("impact_a")],
    "tick": const [],
  },
);

void main() {
  group("sound kinds", () {
    test("a kind has a name and an importance that sets its level", () {
      expect(
        (_whoosh.name, _whoosh.importance),
        ("whoosh", SoundImportance.low),
        reason: "a kind should keep the name and importance it was made with",
      );
      expect(
        _pop.importance,
        SoundImportance.normal,
        reason: "a kind without an importance should be normal",
      );
      expect(
        [for (final importance in SoundImportance.values) importance.level],
        [-6.0, 0.0, 3.0],
        reason: "low should be -6 dB, normal 0 dB and high +3 dB",
      );
      expect(
        () => SoundKind.check("my whoosh"),
        throwsFormatException,
        reason: "a kind's name should be one word",
      );
    });

    test("a kind hits a beat's start, a mark or its end", () {
      final atMark = _whoosh.at("arrive");
      expect(
        (_whoosh.kind, _whoosh.mark, _whoosh.end),
        (_whoosh, null, false),
        reason: "a kind on its own should hit the start of its beat",
      );
      expect(
        (atMark.kind, atMark.mark, atMark.end),
        (_whoosh, "arrive", false),
        reason: "at should hit the mark it names",
      );
      expect(
        (_whoosh.atEnd.kind, _whoosh.atEnd.mark, _whoosh.atEnd.end),
        (_whoosh, null, true),
        reason: "atEnd should hit the end of its beat",
      );
    });
  });

  group("the folder library", () {
    test(
      "rows hold sounds by hash with loudness and credits, groups by kind",
      () {
        final library = _library();
        final rows = StudioRows.of(
          StudioLayer.none,
        ).apply(library.writing).rows;
        final read = SoundLibrary.of(rows);

        expect(
          read.sounds[_hashOf("whoosh_b")],
          _sound("whoosh_b", loudness: -24),
          reason:
              "a library sound should keep its hash, loudness, source, license "
              "and author through its row",
        );
        expect(
          [for (final sound in read.groupOf("whoosh")) sound.name],
          ["whoosh_a", "whoosh_b", "whoosh_c"],
          reason: "a group should hold the sounds of its kind, by hash",
        );
        expect(
          read.groupOf("rise"),
          isEmpty,
          reason: "a kind the library has no group for should have no sounds",
        );
      },
    );

    test("loudness is evened: each sound gets the gain to one level", () {
      expect(
        [for (final sound in _whooshes) sound.evenedGain],
        [0.0, 6.0, -6.0],
        reason:
            "a sound measured at -24 LUFS should be raised 6 dB and one at "
            "-12 LUFS lowered 6 dB, so every sound of a group sounds alike",
      );
    });

    test("evening never lifts a sound's peak above -1 dBFS", () {
      StudioSound peaking(double loudness, double peak) => StudioSound(
        hash: _hashOf("peak$loudness$peak"),
        name: "peak",
        format: "wav",
        length: 400.ms,
        loudness: loudness,
        peak: peak,
      );
      final spiky = peaking(-34, -3);
      expect(
        spiky.evenedGain,
        2.0,
        reason:
            "a quiet sound with a loud peak should be raised only until its "
            "peak reaches -1 dBFS, staying under -18 LUFS",
      );
      expect(
        spiky.peak! + spiky.evenedGain,
        lessThanOrEqualTo(StudioSound.peakCeiling),
        reason: "the evened peak should stay at or under -1 dBFS",
      );
      expect(
        peaking(-30, -20).evenedGain,
        12.0,
        reason: "a sound with room under its peak should be evened fully",
      );
      expect(
        peaking(-10, -0.5).evenedGain,
        -8.0,
        reason: "lowering a loud sound is never capped",
      );
    });

    test("a sound measured for loudness needs its peak", () {
      expect(
        () => StudioSound(
          hash: _hashOf("unpeaked"),
          name: "unpeaked",
          format: "wav",
          length: 400.ms,
          loudness: -18,
        ),
        throwsFormatException,
        reason: "a loudness without a peak should not read, with no fallback",
      );
    });

    test("credits name every sound with its source, license and author", () {
      final credits = _library().credits;
      expect(
        credits,
        allOf(
          contains("whoosh_b"),
          contains("CC0-1.0"),
          contains("Kenney"),
          contains("https://kenney.nl/assets/interface-sounds"),
        ),
        reason: "CREDITS.md should be written from the library's rows",
      );
    });
  });

  group("picking", () {
    test("a kind's cue plays a pick from its group at its level", () {
      final placed = _place(
        [_cue("Launch/swoosh", 1.seconds, _whoosh)],
        const [],
        library: _library(),
      );

      expect(placed, hasLength(1), reason: "one cue should play one pick");
      final pick = placed.single;
      expect(
        _whooshes.map((sound) => sound.hash),
        contains(pick.sound.hash),
        reason: "the pick should be a sound of the whoosh group",
      );
      expect(
        (pick.clip.track, pick.clip.sound, pick.kind),
        (ClipTrack.pick, const AutoSound(), _whoosh),
        reason: "an automatic pick should play on the pick track",
      );
      expect(
        pick.level,
        pick.sound.evenedGain + SoundImportance.low.level,
        reason: "its level should be its evened gain plus its importance",
      );
    });

    test("the same key always gets the same pick", () {
      String pickOf(List<_Hit> cues) =>
          _place(cues, const [], library: _library()).last.sound.name;

      final alone = pickOf([_cue("Launch/swoosh", 1.seconds, _whoosh)]);
      expect(
        pickOf([_cue("Launch/swoosh", 1.seconds, _whoosh)]),
        alone,
        reason: "the pick should be seeded by the cue's key",
      );
      final keys = [for (var index = 0; index < 12; index++) "S/b$index"];
      final picks = {
        for (final key in keys) pickOf([_cue(key, 1.seconds, _whoosh)]),
      };
      expect(
        picks.length,
        greaterThan(1),
        reason: "different keys should spread over the group",
      );
    });

    test("the same sound never plays twice in a row", () {
      final cues = [
        for (var index = 0; index < 40; index++)
          _cue("Loop/spin#${index + 1}/whirl", 1.seconds * index, _whoosh),
      ];
      final names = [
        for (final placed in _place(cues, const [], library: _library()))
          placed.sound.name,
      ];
      for (var index = 1; index < names.length; index++) {
        expect(
          names[index],
          isNot(names[index - 1]),
          reason: "cue $index should not repeat the sound of the cue before",
        );
      }
    });

    test("close repeats of a kind shift pitch within 30 cents", () {
      final placed = _place(
        [
          _cue("S/a", 1.seconds, _whoosh),
          _cue("S/b", 1.seconds + 200.ms, _whoosh),
          _cue("S/c", 3.seconds, _whoosh),
          _cue("S/d", 3.seconds + 100.ms, _pop),
        ],
        const [],
        library: _library(),
      );
      final cents = {for (final clip in placed) clip.key: clip.cents};

      expect(
        cents["S/a"],
        0,
        reason: "the first of a kind should play at its own pitch",
      );
      expect(
        cents["S/b"],
        allOf(isNot(0), inInclusiveRange(-30, 30)),
        reason: "a whoosh 200 ms after another should shift by up to 30 cents",
      );
      expect(
        (cents["S/c"], cents["S/d"]),
        (0, 0),
        reason:
            "a repeat after more than 300 ms, and another kind close by, "
            "should play at their own pitch",
      );
    });

    test("importance sets the level: low -6, normal 0, high +3", () {
      final placed = _place(
        [
          _cue("S/a", 1.seconds, _pop),
          _cue("S/b", 2.seconds, _impact),
          _cue(
            "S/c",
            3.seconds,
            const SoundKind("pop", importance: SoundImportance.low),
          ),
        ],
        const [],
        library: _library(),
      );
      expect(
        [for (final clip in placed) clip.level],
        [0.0, 3.0, -6.0],
        reason: "each level should be the evened gain (0 here) plus importance",
      );
    });

    test("a pick's whole level never lifts its peak above -1 dBFS", () {
      final loud = StudioSound(
        hash: _hashOf("impact_loud"),
        name: "impact_loud",
        format: "wav",
        length: 400.ms,
        loudness: -22.4,
        peak: -0.9,
      );
      final quiet = StudioSound(
        hash: _hashOf("whoosh_spiky"),
        name: "whoosh_spiky",
        format: "wav",
        length: 400.ms,
        loudness: -30,
        peak: -8,
      );
      final library = SoundLibrary(
        {loud.hash: loud, quiet.hash: quiet},
        {
          "impact": [loud.hash],
          "whoosh": [quiet.hash],
        },
      );
      final placed = _place(
        [_cue("S/a", 1.seconds, _impact), _cue("S/b", 2.seconds, _whoosh)],
        const [],
        library: library,
      );
      final levels = {for (final clip in placed) clip.key: clip.level};
      expect(
        levels["S/a"]! + loud.peak!,
        closeTo(StudioSound.peakCeiling, 1e-9),
        reason:
            "a high impact that peaks near full scale should be capped with "
            "its importance, so its peak plays at -1 dBFS",
      );
      expect(
        levels["S/b"],
        closeTo(-18 + 30 + SoundImportance.low.level, 1e-9),
        reason:
            "a low whoosh should be evened with its importance and capped "
            "only when the whole level lifts its peak past -1 dBFS",
      );
    });

    test("a pick row pins, nudges, gains and mutes a pick", () {
      final pinned = _whooshes[2];
      final rows = [
        StudioClip(
          track: ClipTrack.pick,
          key: "S/a",
          sound: PinnedSound(pinned.hash),
          offset: -20.ms,
          gain: -3,
        ),
        StudioClip(
          track: ClipTrack.pick,
          key: "S/b",
          sound: const AutoSound(),
          muted: true,
        ),
        StudioClip(
          track: ClipTrack.pick,
          key: "Loop/spin/whirl",
          sound: const AutoSound(),
          gain: 2,
        ),
      ];
      final placed = _place(
        [
          _cue("S/a", 1.seconds, _whoosh),
          _cue("S/b", 2.seconds, _whoosh),
          _cue("Loop/spin#2/whirl", 5.seconds, _whoosh),
        ],
        rows,
        library: _library(),
      );
      final byKey = {for (final clip in placed) clip.key: clip};

      expect(
        (byKey["S/a"]!.sound, byKey["S/a"]!.start),
        (pinned, 1.seconds - 20.ms),
        reason:
            "a pin should play the library sound it names, nudged by its "
            "offset",
      );
      expect(
        byKey["S/a"]!.gain,
        -3 + pinned.evenedGain + SoundImportance.low.level,
        reason: "the row's gain should add to the evened level and importance",
      );
      expect(
        byKey.containsKey("S/b"),
        isFalse,
        reason: "a muted pick should stay silent",
      );
      expect(
        (
          byKey["Loop/spin#2/whirl"]!.clip.sound,
          byKey["Loop/spin#2/whirl"]!.clip.gain,
        ),
        (const AutoSound(), 2.0),
        reason:
            "a row without a pin on a key without its round should change "
            "every round's automatic pick",
      );
    });

    test("a kind with no group or an empty one stays silent and is named", () {
      final cues = [
        _cue("S/a", 1.seconds, const SoundKind("rise")),
        _cue("S/b", 2.seconds, const SoundKind("tick")),
        _cue("S/c", 3.seconds, _pop),
      ];
      final placed = _place(cues, const [], library: _library());

      expect(
        [for (final clip in placed) clip.key],
        ["S/c"],
        reason: "a kind without sounds should play nothing",
      );
      expect(
        _library().silentKindsOf([for (final cue in cues) cue.kind.name]),
        ["rise", "tick"],
        reason:
            "the kinds without a group or with an empty one should be named",
      );
    });

    test("a sound clip and a pick on one cue each play once", () {
      final tick = _sound("tick");
      final placed = _place(
        [_cue("S/a", 1.seconds, _pop)],
        [
          StudioClip(
            id: "tick",
            track: ClipTrack.sound,
            key: "S/a",
            sound: TalkSound(tick),
          ),
        ],
        library: _library(),
      );
      expect(
        [for (final clip in placed) clip.clip.track],
        unorderedEquals([ClipTrack.sound, ClipTrack.pick]),
        reason:
            "the sound clip should play once, on the beat, and the pick once",
      );
    });
  });

  group("landing", () {
    final swell = _sound("swell_a", hit: 220.ms);
    final library = SoundLibrary(
      {swell.hash: swell},
      {
        for (final kind in ["whoosh", "draw"]) kind: [swell.hash],
      },
    );
    const draw = SoundKind("draw", landing: SoundLanding.start);

    test("a pick starts early so its hit falls on its cue", () {
      final placed = _place(
        [_cue("S/move", 1.seconds, _whoosh)],
        const [],
        library: library,
      ).single;
      expect(
        (placed.start, placed.lead, placed.lands),
        (800.ms, 200.ms, 1.seconds),
        reason: "it plays from 20 ms and hits at 220 ms, so 200 ms before it",
      );
    });

    test("a kind that lands by its start starts on its cue", () {
      final placed = _place(
        [_cue("S/line", 1.seconds, draw)],
        const [],
        library: library,
      ).single;
      expect(
        (placed.start, placed.lands),
        (1.seconds, 1.seconds),
        reason: "a sound that goes along with a line starts with the line",
      );
    });

    test("a sound without a hit starts on its cue", () {
      final placed = _place(
        [_cue("S/move", 1.seconds, _whoosh)],
        const [],
        library: _library(),
      ).single;
      expect(
        placed.start,
        1.seconds,
        reason: "a sound measured before hits were should not move",
      );
    });

    test("a cut and an offset keep the hit where the presenter put it", () {
      PlacedClip placed({Duration? cutIn, Duration offset = Duration.zero}) =>
          _place(
            [_cue("S/move", 1.seconds, _whoosh)],
            [
              StudioClip(
                track: ClipTrack.pick,
                key: "S/move",
                sound: const AutoSound(),
                offset: offset,
                cutIn: cutIn,
              ),
            ],
            library: library,
          ).single;
      expect(
        placed(cutIn: 120.ms).start,
        900.ms,
        reason: "100 ms cut off the start leaves 100 ms before the hit",
      );
      expect(
        placed(cutIn: 250.ms).start,
        1.seconds,
        reason: "what is left after the hit should start on the cue",
      );
      expect(
        (placed(offset: 50.ms).start, placed(offset: 50.ms).lands),
        (850.ms, 1050.ms),
        reason: "an offset moves the moment the sound lands on",
      );
    });

    test("a pick with a shifted pitch still hits on its cue", () {
      final placed = _place(
        [_cue("S/a", 1.seconds, _whoosh), _cue("S/b", 1200.ms, _whoosh)],
        const [],
        library: library,
      ).last;
      expect(placed.cents, isNot(0), reason: "a close repeat should shift");
      expect(
        placed.lead.inMicroseconds,
        closeTo(200000 / placed.speed, 1),
        reason: "a shifted sound reaches its hit sooner or later",
      );
    });

    test("a clip of the talk starts where its row puts it", () {
      final placed = _place(
        [_cue("S/move", 1.seconds, _whoosh)],
        [
          StudioClip(
            id: "own",
            track: ClipTrack.sound,
            key: "S/move",
            sound: TalkSound(swell),
          ),
        ],
      ).single;
      expect(
        placed.start,
        1.seconds,
        reason: "only a pick should be moved to its hit",
      );
    });

    test("a hit outside its sound is refused", () {
      expect(
        () => _sound("late", hit: 500.ms),
        throwsFormatException,
        reason: "a sound of 400 ms cannot hit at 500 ms",
      );
    });
  });

  group("the pick track", () {
    test("a pick row's sound is auto or a pinned hash, keyed by its key", () {
      final auto = StudioClip(
        track: ClipTrack.pick,
        key: "S/a",
        sound: const AutoSound(),
      );
      final row = auto.toRow();

      expect(
        (auto.id, auto.sound, auto.show(ClipField.sound)),
        ("S/a", const AutoSound(), StudioTable.auto),
        reason: "a pick row without a pin should be keyed by its key and auto",
      );
      expect(
        StudioClip.ofRow(row, const {}),
        auto,
        reason: "an automatic pick row should read back as auto",
      );
      expect(
        () => StudioClip.ofRow({...row, "track": "sound", "id": "x"}, const {}),
        throwsFormatException,
        reason: "only the pick track may leave its sound to the library",
      );
    });

    test("every track can be muted, and an older row is not muted", () {
      final tick = _sound("tick");
      final clip = StudioClip(
        id: "tick",
        track: ClipTrack.sound,
        key: "S/a",
        sound: TalkSound(tick),
      );
      final row = clip.toRow()..remove(ClipField.muted.columnName);

      expect(
        StudioClip.ofRow(row, {tick.hash: tick}).muted,
        isFalse,
        reason: "a row of a file made before the muted column should play",
      );
      expect(
        clip.withText(ClipField.muted, "yes", sounds: const {}).muted,
        isTrue,
        reason: "muted=yes should mute a clip",
      );
      expect(
        placeClips(
          [(key: "S/a", kind: StudioKind.beat, at: Duration.zero)],
          [clip.copyWith(muted: true)],
        ),
        isEmpty,
        reason: "a muted clip should not play",
      );
    });

    test("a pick plays from the library and other clips from the talk", () {
      const folders = AudioFolders(talk: "/f/talks/a", library: "/f/sounds");
      final placed = _place(
        [_cue("S/a", 1.seconds, _pop)],
        const [],
        library: _library(),
      ).single;
      expect(
        folders.pathOf(placed),
        "/f/sounds/audio/${_hashOf("pop_a")}.wav",
        reason: "an automatic pick should be found in the library's audio",
      );
      final tick = _sound("tick");
      final plain = placeClips(
        [(key: "S/a", kind: StudioKind.beat, at: Duration.zero)],
        [
          StudioClip(
            id: "tick",
            track: ClipTrack.sound,
            key: "S/a",
            sound: TalkSound(tick),
          ),
        ],
      ).single;
      expect(
        folders.pathOf(plain),
        "/f/talks/a/${tick.file}",
        reason: "a sound clip should be found in its talk's audio",
      );
    });

    test("a shifted pick plays its rendered file, shorter or longer", () {
      const folders = AudioFolders(talk: "/f/talks/a", library: "/f/sounds");
      final sound = _whooshes.first;
      final plain = PlacedClip(
        StudioClip(
          track: ClipTrack.pick,
          key: "S/a",
          sound: PinnedSound(sound.hash),
        ),
        sound,
        "S/a",
        Duration.zero,
      );
      final up = PlacedClip(plain.clip, sound, "S/a", Duration.zero, cents: 30);
      expect(
        folders.pathOf(up),
        "/f/talks/a/${AudioFolders.pitched}/${sound.hash}_30.wav",
        reason: "a shifted pick should play the shift rendered for its cents",
      );
      expect(
        folders.sourceOf(up),
        folders.pathOf(plain),
        reason: "the shift is rendered from the pick's own audio",
      );
      final speed = pow(2, 30 / 1200);
      expect(
        (up.end - up.start).inMicroseconds,
        closeTo((plain.end - plain.start).inMicroseconds / speed, 1),
        reason: "a pick shifted up should play shorter by its speed",
      );
      final mix = [up].mixFrom(Duration.zero).single;
      expect(
        (mix.seek.inMicroseconds, mix.plays.inMicroseconds),
        (
          (plain.clip.fromIn(sound).inMicroseconds / speed).round(),
          (up.end - up.start).inMicroseconds,
        ),
        reason: "the mix should seek and play in the shifted file's own time",
      );
    });

    test("a pin names the library sound and an unpin removes a plain row", () {
      final layer = StudioLayer(Overrides.none, const [], library: _library());
      final pin = layer.pinning("S/a", "whoosh", _whooshes[1]);
      final pinned = StudioRows.of(layer).apply(pin).rows.layer;
      expect(
        (pinned.clips.single.id, pinned.clips.single.sound),
        ("S/a", PinnedSound(_whooshes[1].hash)),
        reason: "a pin should write a pick row keyed by the cue key",
      );
      expect(
        pin.audio,
        isEmpty,
        reason: "a pin should copy no audio: it names the library's",
      );
      expect(
        () => layer.pinning("S/a", "pop", _whooshes[0]),
        throwsFormatException,
        reason: "a sound of another group should not be pinned",
      );

      final unpinned = StudioRows.of(pinned)
          .apply(pinned.withLibrary(_library()).pinning("S/a", "whoosh", null))
          .rows
          .layer;
      expect(
        unpinned.clips,
        isEmpty,
        reason: "an unpin should remove a row that then changes nothing",
      );

      final muted = StudioLayer(Overrides.none, [
        pinned.clips.single.copyWith(muted: true),
      ], library: _library());
      expect(
        StudioRows.of(muted)
            .apply(muted.pinning("S/a", "whoosh", null))
            .rows
            .layer
            .clips
            .single
            .sound,
        const AutoSound(),
        reason:
            "an unpin should keep a muted row, its sound left to the library",
      );
    });
  });
}
