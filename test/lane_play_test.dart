import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";

final _height = Signal.constant(0.0, debugLabel: "height");
final _intensity = Signal.constant(0.0, debugLabel: "intensity");

final _fire = SoundBed.loop(const SoundTrack("fire"));
final _carol = SoundBed.loop(const SoundTrack("carol"));
final _stems = SoundBed.stems([
  const SoundTrack("carol"),
  SoundTrack("fire", level: _intensity),
]);

class _Scene extends Slide {
  const _Scene(this.id, this.generator);

  @override
  final String id;

  final Iterable<Script> Function(AnimationRef ref) generator;

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) => generator(ref);
}

/// Four stages of two seconds over two slides: silence with a fire, a carol,
/// silence again, and stems of which one rises.
final List<Slide> _slides = [
  _Scene("One", (ref) sync* {
    yield ref.stage("arrive", (ref) sync* {
      ref.set(SoundLane.ambience, _fire);
      yield ref.beat("move", 1.seconds, (time) => _height(1, time));
    });
    yield ref.stage("sing", (ref) sync* {
      ref.set(SoundLane.music, _carol);
      yield ref.beat("move", 1.seconds, (time) => _height(0, time));
    });
  }),
  _Scene("Two", (ref) sync* {
    yield ref.stage("hush", (ref) sync* {
      ref.set(SoundLane.music, null);
      yield ref.beat("move", 1.seconds, (time) => _height(1, time));
    });
    yield ref.stage("rise", (ref) sync* {
      ref.set(SoundLane.music, _stems);
      yield ref.beat("move", 1.seconds, (time) => _intensity(1, time));
    });
  }),
];

const _keys = ["One/arrive", "One/sing", "Two/hush", "Two/rise"];

Overrides _holds([Map<String, Duration> other = const {}]) => Overrides({
  for (final key in _keys) StudioSetting.hold.on(key): other[key] ?? 2.seconds,
});

StudioSound _sound(String name, [Duration? length]) => StudioSound(
  hash: name.codeUnits
      .map((unit) => unit.toRadixString(16))
      .join()
      .padRight(64, "0"),
  name: name,
  format: "wav",
  length: length ?? 1.minutes,
);

PlacedClip _placed(
  String name,
  ClipTrack track, {
  required Duration at,
  Duration? length,
  Duration? until,
  bool loop = false,
}) => PlacedClip(
  StudioClip(
    id: track == ClipTrack.voice ? null : name,
    key: "Slide/$name",
    track: track,
    sound: TalkSound(_sound(name, length)),
    loop: loop,
  ),
  _sound(name, length),
  "Slide/$name",
  at,
  until: until,
  playEnd: 40.seconds,
);

TalkBeds _beds(
  Iterable<LaneMoment> moments, {
  Set<String> absent = const {},
  List<PlacedClip> voices = const [],
}) => TalkBeds(
  moments,
  SoundBook(
    StudioLayer.none.withLibrary(
      SoundLibrary({
        for (final name in ["fire", "carol"]) _sound(name).hash: _sound(name),
      }, const {}),
    ),
  ),
  playable: (source) => !absent.contains(source.sound.name),
  voices: voices,
);

List<String> _heardAt(TalkBeds beds, Duration at) => [
  for (final mix in beds.mixFrom(
    at,
    until: at + 1.ms,
    parts: LiveSoundPart.values.toSet(),
  ))
    "${mix.placed.sound.name} ${mix.startsAt.toStringAsFixed(2)}",
];

List<(String, Duration, Duration?)> _shape(List<PlacedClip> clips) => [
  for (final placed in clips) (placed.clip.id, placed.start, placed.fadeAt),
];

void main() {
  test("private voice beds need explicit permission in a rendered mix", () {
    final voice = SoundBed.once(
      const SoundTrack("voice"),
      secret: true,
      fade: Duration.zero,
    );
    final moments = [
      LaneMoment(Duration.zero, beds: {SoundLane.voice: voice}),
      LaneMoment(3.seconds),
    ];
    final book = SoundBook(
      StudioLayer.none.withLibrary(
        SoundLibrary({_sound("voice").hash: _sound("voice")}, const {}),
      ),
    );
    final locked = TalkBeds(moments, book, playable: (_) => true);
    expect(
      locked.mixFrom(
        Duration.zero,
        until: 5.seconds,
        parts: {LiveSoundPart.voice},
      ),
      isEmpty,
      reason: "The default film and Studio mix must keep private speech silent",
    );
    final revealed = TalkBeds(
      moments,
      book,
      playable: (_) => true,
      includeSecrets: true,
    );
    final heard = revealed.mixFrom(
      Duration.zero,
      until: 2.seconds,
      parts: {LiveSoundPart.voice},
    );
    expect(
      heard,
      hasLength(1),
      reason: "Explicitly revealed speech joins the voice output",
    );
    expect(
      heard.single.placed.sound.name,
      "voice",
      reason: "The mix should contain its authorized recording",
    );
  });
  test("a play keeps what its lanes hold on the clock of the talk", () {
    final play = Playthrough(_slides, overrides: _holds());
    final moments = play.laneMoments;
    expect(moments.take(4), [
      LaneMoment(Duration.zero, beds: {SoundLane.ambience: _fire}),
      LaneMoment(
        2.seconds,
        beds: {SoundLane.ambience: _fire, SoundLane.music: _carol},
      ),
      LaneMoment(4.seconds, beds: {SoundLane.ambience: _fire}),
      LaneMoment(
        6.seconds,
        beds: {SoundLane.ambience: _fire, SoundLane.music: _stems},
        levels: {_intensity: 0},
      ),
    ], reason: "every lane should change at the press of its stage");
    expect(
      moments.last.levelOf(_intensity),
      1,
      reason: "the level should be followed to where it goes",
    );
    expect(
      moments.last.at,
      greaterThan(6500.ms),
      reason: "the level should be noted as it moves",
    );
  });

  test("a talk without beds keeps nothing", () {
    final play = Playthrough([
      _Scene("Still", (ref) sync* {
        yield ref.stage("only", (ref) sync* {
          yield ref.beat("move", 1.seconds, (time) => _height(1, time));
        });
      }),
    ]);
    expect(
      play.laneMoments,
      isEmpty,
      reason: "lanes that stay empty should leave no moments",
    );
    expect(
      play.worldAt(1).keys,
      isNot(contains(SoundLane.music)),
      reason: "looking at the lanes should not change the world",
    );
  });

  test("a play with other times moves the lanes with it", () {
    final before = Playthrough(_slides, overrides: _holds());
    expect(before.laneMoments, isNotEmpty, reason: "the lanes should be set");
    final overrides = _holds({"Two/hush": 5.seconds});
    expect(
      before.withOverrides(overrides).laneMoments,
      Playthrough(_slides, overrides: overrides).laneMoments,
      reason: "keeping the first slide should give the same as playing it",
    );
  });

  test("a jump into the talk hears what playing up to it would", () {
    final beds = _beds(
      Playthrough(_slides, overrides: _holds()).laneMoments,
      voices: [_placed("words", ClipTrack.voice, at: 3500.ms, length: 300.ms)],
    );
    expect(_heardAt(beds, 1.seconds), [
      "fire 1.00",
    ], reason: "only the fire should burn at first");
    expect(_heardAt(beds, 3300.ms), [
      "carol 1.00",
      "fire 1.00",
    ], reason: "the carol should have come in by then");
    expect(_heardAt(beds, 3500.ms), [
      "carol 0.25",
      "fire 1.00",
    ], reason: "the music should be down by the first word");
    expect(_heardAt(beds, 5500.ms), [
      "fire 1.00",
    ], reason: "the carol should have faded out");
    expect(
      beds
          .mixFrom(3.seconds, until: 4.seconds, parts: {LiveSoundPart.music})
          .single
          .seek,
      1.seconds,
      reason: "the carol should be a second in and the fire left out",
    );
  });

  final held = [
    LaneMoment(10.seconds, beds: {SoundLane.music: _carol}),
    LaneMoment(20.seconds),
  ];

  test("a piece fades out under a bed and starts over after it", () {
    final placed = _placed("before", ClipTrack.music, at: 1.seconds);
    final (first, again) = switch (_beds(held).beside([placed])) {
      [final first, final again] => (first, again),
      final other => throw StateError("expected two pieces: $other"),
    };
    expect(
      (first.start, first.fadeAt),
      (1.seconds, 10.seconds),
      reason: "the piece should fade as the bed comes",
    );
    expect(
      (again.start, again.fadeAt, again.rootAt),
      (20.seconds, null, 1.seconds),
      reason: "it should come back as the bed goes, still of its own cue",
    );
    expect(
      [again].mixFrom(20.seconds).single.seek,
      Duration.zero,
      reason: "it should start from its beginning",
    );
  });

  test("what comes back is the piece that belongs there by then", () {
    expect(
      _shape(
        _beds(held).beside([
          _placed("tick", ClipTrack.sound, at: 12.seconds),
          _placed("old", ClipTrack.music, at: 1.seconds, until: 15.seconds),
          _placed("new", ClipTrack.music, at: 15.seconds, until: 30.seconds),
          _placed("later", ClipTrack.music, at: 30.seconds),
        ]),
      ),
      [
        ("tick", 12.seconds, null),
        ("old", 1.seconds, 10.seconds),
        ("new", 20.seconds, 30.seconds),
        ("later", 30.seconds, null),
      ],
      reason: "only the piece that took over under the bed should come back",
    );
  });

  test("a loop that comes back ends with the talk", () {
    final again = _beds(held).beside([
      _placed(
        "loop",
        ClipTrack.music,
        at: 1.seconds,
        length: 3.seconds,
        loop: true,
      ),
    ]).last;
    expect(
      (again.start, again.end),
      (20.seconds, 40.seconds),
      reason:
          "the loop should play from the end of the bed to that of the talk",
    );
  });

  test("beds that follow each other are one stretch without studio music", () {
    final beds = _beds([
      LaneMoment(10.seconds, beds: {SoundLane.music: _carol}),
      LaneMoment(15.seconds, beds: {SoundLane.music: _fire}),
      LaneMoment(20.seconds, beds: {SoundLane.ambience: _fire}),
    ]);
    expect(
      _shape(beds.beside([_placed("score", ClipTrack.music, at: 1.seconds)])),
      [("score", 1.seconds, 10.seconds), ("score", 20.seconds, null)],
      reason: "the piece should wait for the last bed, and not for ambience",
    );
  });

  test("a piece already fading for the next one is not held on by a bed", () {
    final fading = _placed(
      "old",
      ClipTrack.music,
      at: 1.seconds,
      until: 9900.ms,
    );
    expect(
      _beds(held).beside([fading]).single.fadeAt,
      9900.ms,
      reason: "the bed should not make the fade start later",
    );
  });

  test("a bed whose files lack is silent and still holds the lane", () {
    final beds = _beds(held, absent: {"carol"});
    expect(beds.missing.map((track) => track.name), [
      "carol",
    ], reason: "the missing track should be named");
    expect(
      _heardAt(beds, 12.seconds),
      isEmpty,
      reason: "nothing should play for it",
    );
    expect(
      _shape(
        beds.beside([_placed("score", ClipTrack.music, at: 12.seconds)]),
      ).single.$2,
      20.seconds,
      reason: "the studio's piece should wait until the lane is empty",
    );
  });
}
