import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

StudioSound _sound(
  int id, {
  double? loudness,
  double peak = -30,
  Duration? length,
}) => StudioSound(
  hash: id.toRadixString(16).padLeft(64, "0"),
  name: "sound$id",
  format: "wav",
  length: length ?? 5.seconds,
  loudness: loudness,
  peak: loudness == null ? null : peak,
);

StudioClip _clip(
  String id,
  ClipTrack track,
  StudioSound sound, {
  Duration offset = Duration.zero,
  double gain = 0,
  bool muted = false,
}) => StudioClip(
  id: id,
  track: track,
  key: StudioClip.fixed,
  sound: TalkSound(sound),
  offset: offset,
  gain: gain,
  muted: muted,
);

StudioClip _voice(double loudness, {double gain = 0, bool muted = false}) =>
    _clip(
      "voice",
      ClipTrack.narration,
      _sound(1, loudness: loudness, length: 60.seconds),
      gain: gain,
      muted: muted,
    );

PlacedClip _placed(List<StudioClip> clips, String id) =>
    placeClips([], clips).singleWhere((clip) => clip.clip.id == id);

void main() {
  double effect(double loudness, {double voice = -20, Duration? length}) =>
      _placed([
        _voice(voice),
        _clip(
          "fx",
          ClipTrack.sound,
          _sound(2, loudness: loudness, length: length),
        ),
      ], "fx").gain;

  test("a sound is levelled from its own loudness", () {
    expect(
      effect(-10) - effect(-25),
      closeTo(-15, 1e-9),
      reason: "a recording 15 dB louder should be turned down 15 dB more",
    );
    expect(
      -10 + effect(-10),
      closeTo(-20 - SoundBalance.longUnder, 1e-9),
      reason: "a long effect should land its distance under the voice",
    );
  });

  test("a sound follows the loudness of the voice", () {
    expect(
      effect(-10, voice: -14) - effect(-10),
      closeTo(6, 1e-9),
      reason:
          "the same effect should play 6 dB louder under a voice as much "
          "louder",
    );
  });

  test("a brief effect may be louder than a lasting one", () {
    expect(
      [
        for (final length in [100.ms, 500.ms, 1.seconds, 3.seconds, 9.seconds])
          (-20 - (-10 + effect(-10, length: length))).toStringAsFixed(1),
      ],
      ["7.0", "7.0", "8.2", "10.0", "10.0"],
      reason: "the distance under the voice should grow with the length",
    );
  });

  test("music is turned down less than an effect as loud", () {
    final music = _placed([
      _voice(-20),
      _clip("bed", ClipTrack.music, _sound(3, loudness: -10)),
    ], "bed").gain;
    expect(
      -10 + music,
      closeTo(-20 - SoundBalance.musicUnder, 1e-9),
      reason: "music should land its distance under the voice",
    );
    expect(
      music,
      greaterThan(effect(-10)),
      reason: "music should keep more of its loudness than an effect",
    );
  });

  test("the voice plays as recorded and its own gain moves only itself", () {
    final fx = _clip("fx", ClipTrack.sound, _sound(2, loudness: -10));
    final louder = [_voice(-20, gain: 5), fx];
    expect(
      _placed(louder, "voice").gain,
      5,
      reason: "a voice should play at its own gain only",
    );
    expect(
      [
        _placed(louder, "fx").gain,
        _placed([_voice(-20, muted: true), fx], "fx").gain,
      ],
      everyElement(closeTo(effect(-10), 1e-9)),
      reason: "turning the voice up or muting it should not move an effect",
    );
  });

  test("a clip's gain is an adjustment over its level", () {
    final placed = _placed([
      _voice(-20),
      _clip("fx", ClipTrack.sound, _sound(2, loudness: -10), gain: 4),
    ], "fx");
    expect(
      placed.gain,
      closeTo(effect(-10) + 4, 1e-9),
      reason: "4 dB of gain should play 4 dB over the automatic level",
    );
  });

  test("raising a quiet sound never lifts its peak over the ceiling", () {
    final spiky = _sound(2, loudness: -45, peak: -4);
    final placed = _placed([
      _voice(-20),
      _clip("fx", ClipTrack.sound, spiky),
    ], "fx");
    expect(
      placed.gain,
      closeTo(3, 1e-9),
      reason: "a peak at -4 dBFS leaves 3 dB of room",
    );
  });

  test("effects that sound as one share their room", () {
    StudioClip fx(String id, {Duration offset = Duration.zero, Duration? of}) =>
        _clip(
          id,
          ClipTrack.sound,
          _sound(id.codeUnitAt(0), loudness: -10, length: of),
          offset: offset,
        );
    final both = [_voice(-20), fx("a"), fx("b")];
    expect(
      _placed(both, "a").gain,
      closeTo(effect(-10) - 3.01, 0.01),
      reason: "two equal effects at once should each lose 3 dB",
    );
    final apart = [_voice(-20), fx("a"), fx("b", offset: 5.seconds)];
    expect(
      _placed(apart, "a").gain,
      closeTo(effect(-10), 1e-9),
      reason: "effects that follow each other should keep their level",
    );
    final click = [_voice(-20), fx("a"), fx("b", of: 100.ms)];
    expect(
      _placed(click, "b").gain,
      closeTo(effect(-10, length: 100.ms), 0.1),
      reason: "a click within a long sweep should stay heard",
    );
  });

  test("a talk without a measured voice evens its sounds", () {
    for (final clips in [
      <StudioClip>[],
      [_clip("voice", ClipTrack.narration, _sound(1))],
    ]) {
      expect(
        _placed([
          ...clips,
          _clip("fx", ClipTrack.sound, _sound(2, loudness: -10)),
        ], "fx").gain,
        closeTo(StudioSound.evenedLoudness + 10, 1e-9),
        reason: "with no voice to play under a sound should be evened",
      );
    }
  });

  test("a sound never measured plays as recorded", () {
    expect(
      _placed([
        _voice(-20),
        _clip("fx", ClipTrack.sound, _sound(2)),
      ], "fx").gain,
      0,
      reason: "there is no loudness to level it from",
    );
  });

  test("a sound measured later is no change of its clip", () {
    final before = StudioLayer(Overrides.none, [
      _clip("fx", ClipTrack.sound, _sound(2)),
    ]);
    final after = StudioLayer(Overrides.none, [
      _clip("fx", ClipTrack.sound, _sound(2, loudness: -10)),
    ]);
    expect(
      before.changeTo(after).isEmpty,
      isTrue,
      reason: "the studio should not tell of a clip nobody changed",
    );
  });
}
