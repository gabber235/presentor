import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

final _sound = StudioSound(
  hash: "a" * 64,
  name: "voice",
  format: "wav",
  length: 2.seconds,
);

PlacedClip _placed({
  Duration at = Duration.zero,
  Duration offset = Duration.zero,
  Duration? cutIn,
  double gain = 0,
  Duration? until,
  Duration fadeIn = Duration.zero,
  Duration fadeOut = Duration.zero,
  ClipTrack track = ClipTrack.voice,
}) => PlacedClip(
  StudioClip(
    id: track == ClipTrack.voice ? null : "clip",
    track: track,
    key: "Slide/stage",
    sound: TalkSound(_sound),
    offset: offset,
    cutIn: cutIn,
    gain: gain,
    fadeIn: fadeIn,
    fadeOut: fadeOut,
  ),
  _sound,
  "Slide/stage",
  at,
  until: until,
);

void main() {
  test("a clip mixed from its start plays its whole cut, delayed", () {
    final mix = [
      _placed(at: 1.seconds, cutIn: 200.ms, gain: -6),
    ].mixFrom(Duration.zero);

    expect(mix, hasLength(1), reason: "the one clip should be in the mix");
    final clip = mix.single;
    expect(clip.delay, 1.seconds, reason: "it starts when it is placed");
    expect(clip.seek, 200.ms, reason: "it plays from its cut in");
    expect(clip.plays, 1800.ms, reason: "it plays to the end of its sound");
    expect(clip.gain, -6, reason: "it plays at its gain");
    expect(
      clip.volume,
      closeTo(0.501, 0.001),
      reason: "-6 dB is about half the amplitude",
    );
    expect(clip.fades, isEmpty, reason: "nothing takes over from a voice");
    expect(
      clip.delayIn(48000),
      48000,
      reason: "a second of delay is 48000 samples at 48 kHz",
    );
  });

  test("a clip already sounding at the start plays on from there", () {
    final clip = [_placed(at: 1.seconds)].mixFrom(1500.ms).single;

    expect(clip.delay, Duration.zero, reason: "it starts at once");
    expect(clip.seek, 500.ms, reason: "it starts as far in as it got");
    expect(clip.plays, 1500.ms, reason: "it plays what is left of it");
    expect(clip.cutBefore, 500.ms, reason: "the part before the start is cut");
  });

  test("a clip past the end of the mix is cut there", () {
    final clip = [
      _placed(at: 1.seconds),
    ].mixFrom(Duration.zero, until: 2500.ms).single;

    expect(clip.plays, 1500.ms, reason: "it stops where the mix ends");
    expect(clip.cutAfter, 500.ms, reason: "the half second after it is cut");
  });

  test("a clip that ended before the start is left out", () {
    expect(
      [_placed(at: Duration.zero)].mixFrom(3.seconds),
      isEmpty,
      reason: "a clip that already ended plays nothing",
    );
  });

  test("music a later piece took over fades out after its start", () {
    final clip = [
      _placed(at: Duration.zero, until: 1.seconds, track: ClipTrack.music),
    ].mixFrom(400.ms).single;

    expect(
      clip.fades,
      [ClipFade(after: 600.ms, from: 1, to: 0, length: ClipTrack.handover)],
      reason:
          "it fades from full volume where the next piece starts, 600 ms "
          "after it starts in the mix, over the whole handover",
    );
    expect(
      clip.plays,
      600.ms + ClipTrack.handover,
      reason: "it plays until it faded out",
    );
  });

  test("a mix that starts at the handover fades at once from full volume", () {
    final clip = [
      _placed(at: Duration.zero, until: 1.seconds, track: ClipTrack.music),
    ].mixFrom(1.seconds).single;

    expect(clip.fades, [
      ClipFade(
        after: Duration.zero,
        from: 1,
        to: 0,
        length: ClipTrack.handover,
      ),
    ], reason: "it fades over the whole handover, from its start");
  });

  test("a mix that starts inside a handover fades from where it is", () {
    final into = ClipTrack.handover ~/ 3;
    final clip = [
      _placed(at: Duration.zero, until: 1.seconds, track: ClipTrack.music),
    ].mixFrom(1.seconds + into).single;
    final fade = clip.fades.single;
    final resumed = [
      clip.placed,
    ].mixFrom(Duration.zero).single.resumeAfter(1.seconds + into);
    expect(resumed.fades, [
      fade,
    ], reason: "A late voice resumes partway through its handover");
    expect(
      resumed.seek,
      clip.seek,
      reason: "Resuming uses the source time at the new playhead",
    );
    expect(
      resumed.plays,
      clip.plays,
      reason: "Resuming never extends the original sound",
    );

    expect(
      fade.after,
      Duration.zero,
      reason: "it is fading already, so it fades at once",
    );
    expect(
      fade.from,
      closeTo(2 / 3, 1e-9),
      reason: "a third into the handover it is at two thirds of its volume",
    );
    expect(
      fade.length,
      ClipTrack.handover - into,
      reason: "it fades over what is left of the handover",
    );
    expect(
      clip.plays,
      fade.length,
      reason: "it plays until the fade ends, not cut at partial volume",
    );
  });

  group("a clip with fades of its own", () {
    test("rises from silence and falls back to it", () {
      final clip = [
        _placed(fadeIn: 400.ms, fadeOut: 500.ms),
      ].mixFrom(Duration.zero).single;

      expect(clip.fades, [
        ClipFade(after: Duration.zero, from: 0, to: 1, length: 400.ms),
        ClipFade(after: 1500.ms, from: 1, to: 0, length: 500.ms),
      ], reason: "it fades in at its start and out up to its end");
      expect(clip.startsAt, 0, reason: "it starts silent");
      expect(
        [
          for (final at in [0.ms, 100.ms, 400.ms, 1000.ms, 1750.ms, 2000.ms])
            clip.placed.levelAt(at),
        ],
        [0, 0.25, 1, 1, 0.5, 0],
        reason: "each fade is straight, with its own volume between them",
      );
    });

    test("goes on from as loud as it is when a mix starts inside a fade", () {
      final clip = [
        _placed(fadeIn: 400.ms, fadeOut: 500.ms),
      ].mixFrom(100.ms, until: 1200.ms).single;

      expect(clip.startsAt, 0.25, reason: "a quarter into its fade in");
      expect(clip.fades, [
        ClipFade(after: Duration.zero, from: 0.25, to: 1, length: 300.ms),
      ], reason: "only what is left of the fade it is in is in the mix");
    });

    test("never fades for longer than it plays", () {
      final placed = _placed(fadeIn: 1500.ms, fadeOut: 1500.ms);

      expect(
        [placed.fadeIn, placed.fadeOut],
        [1500.ms, 500.ms],
        reason: "the fade out takes what the fade in leaves of two seconds",
      );
      expect(
        () => _placed(fadeIn: -1.ms),
        throwsFormatException,
        reason: "a fade cannot be shorter than nothing",
      );
    });

    test("a later piece takes over from as loud as it is there", () {
      expect(
        _placed(fadeIn: 1.seconds, until: 500.ms, track: ClipTrack.music).fades,
        [
          ClipFade(after: Duration.zero, from: 0, to: 0.5, length: 500.ms),
          ClipFade(after: 500.ms, from: 0.5, to: 0, length: ClipTrack.handover),
        ],
        reason: "the fade in stops halfway and fades out from there",
      );
      expect(
        _placed(fadeOut: 400.ms, until: 1800.ms, track: ClipTrack.music).fades,
        [
          ClipFade(after: 1600.ms, from: 1, to: 0.5, length: 200.ms),
          ClipFade(after: 1800.ms, from: 0.5, to: 0, length: 200.ms),
        ],
        reason: "its own fade out is silent first, so it keeps its pace",
      );
    });
  });

  test("a scrub plays what sounds at the playhead for a moment", () {
    final clips = [_placed(at: Duration.zero), _placed(at: 3.seconds)];

    final scrub = clips.scrubAt(1950.ms);
    expect(scrub, hasLength(1), reason: "only the clip under the playhead");
    expect(scrub.single.delay, Duration.zero, reason: "a scrub starts at once");
    expect(scrub.single.seek, 1950.ms, reason: "from the playhead in it");
    expect(
      scrub.single.plays,
      50.ms,
      reason: "a scrub near the end of the clip stops where the clip ends",
    );
    expect(
      clips.scrubAt(500.ms).single.plays,
      ClipMix.scrubLength,
      reason: "a scrub sounds for its length",
    );
  });
}
