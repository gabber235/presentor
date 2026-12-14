import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

StudioClip _voice(
  String key, {
  Duration offset = Duration.zero,
  Duration trimIn = Duration.zero,
  Duration? trimOut,
}) => StudioClip(
  id: "voice_${key.split("/").last}",
  track: ClipTrack.voice,
  file: "audio/${key.split("/").last}.wav",
  key: key,
  offset: offset,
  trimIn: trimIn,
  trimOut: trimOut,
  length: 4.seconds,
);

void main() {
  test("a stage without a hold holds until its voice clip ends", () {
    final clips = [
      _voice(
        "Launch/intro",
        offset: 300.ms,
        trimIn: 500.ms,
        trimOut: 3.seconds,
      ),
      _voice("Launch/orbit"),
    ];

    final played = Overrides.none.withVoiceHolds(clips);

    expect(
      played.valueOf<Duration>(StudioSetting.hold, "Launch/intro"),
      2800.ms,
      reason: "the hold should be the offset plus the trimmed length",
    );
    expect(
      played.valueOf<Duration>(StudioSetting.hold, "Launch/orbit"),
      4.seconds,
      reason: "an untrimmed clip holds for its whole length",
    );
  });

  test("a hold wins over the clip", () {
    final settings = Overrides({
      StudioSetting.hold.on("Launch/intro"): 1.seconds,
    });

    final played = settings.withVoiceHolds([_voice("Launch/intro")]);

    expect(
      played.valueOf<Duration>(StudioSetting.hold, "Launch/intro"),
      1.seconds,
      reason: "an explicit hold should win over the voice clip",
    );
  });

  test("only voice clips hold their stage, never below zero", () {
    final sound = StudioClip(
      id: "tick",
      track: ClipTrack.sound,
      file: "audio/tick.wav",
      key: "Launch/intro",
      length: 9.seconds,
    );
    final early = _voice("Launch/orbit", offset: -5.seconds);

    final played = Overrides.none.withVoiceHolds([sound, early]);

    expect(
      played.valueOf<Duration>(StudioSetting.hold, "Launch/intro"),
      isNull,
      reason: "a sound clip should never hold a stage",
    );
    expect(
      played.valueOf<Duration>(StudioSetting.hold, "Launch/orbit"),
      Duration.zero,
      reason: "a clip that ends before its stage starts holds it for nothing",
    );
  });

  test("a clip checks its key and its trim", () {
    expect(
      () => _voice("Launch/intro/rise@top"),
      throwsFormatException,
      reason: "a clip is tied to a stage or a beat, never a mark",
    );
    expect(
      () => _voice("Launch/intro", trimIn: 3.seconds, trimOut: 2.seconds),
      throwsFormatException,
      reason: "a trim must keep some of the clip",
    );
  });
}
