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
    expect(clip.fade, isNull, reason: "nothing takes over from a voice");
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
      clip.fade,
      ClipFade(after: 600.ms, from: 1, length: ClipTrack.handover),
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

    expect(
      clip.fade,
      ClipFade(after: Duration.zero, from: 1, length: ClipTrack.handover),
      reason: "it fades over the whole handover, from its start",
    );
  });

  test("a mix that starts inside a handover fades from where it is", () {
    final into = ClipTrack.handover ~/ 3;
    final clip = [
      _placed(at: Duration.zero, until: 1.seconds, track: ClipTrack.music),
    ].mixFrom(1.seconds + into).single;
    final fade = clip.fade!;
    final resumed = [
      clip.placed,
    ].mixFrom(Duration.zero).single.resumeAfter(1.seconds + into);
    expect(
      resumed.fade,
      fade,
      reason: "A late voice resumes partway through its handover",
    );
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
