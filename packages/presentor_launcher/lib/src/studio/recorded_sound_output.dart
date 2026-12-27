import "package:presentor/presentor.dart";
import "package:presentor/takes.dart";
import "package:presentor_launcher/src/studio/live_beds.dart";
import "package:presentor_launcher/src/studio/live_sound_player.dart";

/// Adds a take observer to the actual output, after source selection.
LiveSoundOutput recordSoundOutput(
  LiveSoundOutput output,
  TakeRecorder? Function() recorder, {
  bool Function(ClipMix mix, LiveSoundPart part)? isSecret,
}) => output is LiveBedOutput
    ? _RecordedBeds(output, output as LiveBedOutput, recorder, isSecret)
    : _RecordedOutput(output, recorder, isSecret);

class _RecordedOutput implements LiveSoundOutput {
  _RecordedOutput(this.output, this.recorder, this.isSecret);
  final LiveSoundOutput output;
  final TakeRecorder? Function() recorder;
  final bool Function(ClipMix mix, LiveSoundPart part)? isSecret;
  final gains = <LiveSoundPart, double>{};

  String? _accept(String operation, Map<String, Object?> result) {
    final take = recorder();
    if (take == null || !take.isRecording) return null;
    return take.accept(operation: operation, result: result);
  }

  String? begin(ClipMix mix, LiveSoundPart part, {Duration? repeat}) {
    final take = recorder();
    if (take == null || !take.isRecording) return null;
    take.pinSound(mix.placed);
    return _accept("audio.start@1", {
      ...TakeAudio(mix).toJson(part: part.name),
      "channelGain": gains[part] ?? 1,
      "repeatUs": ?repeat?.inMicroseconds,
      "secret": isSecret?.call(mix, part) ?? false,
    });
  }

  void control(
    String operation,
    String? voice, [
    Map<String, Object?> fields = const {},
  ]) {
    if (voice == null) return;
    _accept(operation, {"voice": voice, ...fields});
  }

  @override
  void setVolume(LiveSoundPart part, double gain) {
    gains[part] = gain;
    output.setVolume(part, gain);
    _accept("audio.gain@1", {"part": part.name, "gain": gain});
  }

  @override
  Future<void> prepare(Iterable<PlacedClip> clips) => output.prepare(clips);

  @override
  LiveVoice start(
    PlacedClip clip, {
    required LiveSoundPart part,
    required Duration delay,
    bool loop = false,
  }) {
    final actual = loop
        ? clip.withClip(clip.clip.copyWith(fadeOut: Duration.zero))
        : clip;
    final mix = [actual].mixFrom(actual.start).firstOrNull;
    final voice = output.start(clip, part: part, delay: delay, loop: loop);
    final heard = mix == null || delay.isNegative && -delay >= mix.plays
        ? null
        : delay.isNegative
        ? mix.resumeAfter(-delay)
        : mix;
    final source = heard == null
        ? null
        : ClipMix.levelled(
            heard.placed,
            delay: delay.isNegative ? Duration.zero : delay,
            seek: heard.seek,
            plays: heard.plays,
            startsAt: heard.startsAt,
            fades: heard.fades,
          );
    return _RecordedVoice(
      this,
      voice,
      source == null
          ? null
          : begin(source, part, repeat: loop ? clip.end - clip.start : null),
    );
  }

  @override
  Future<void> dispose() => output.dispose();
}

class _RecordedVoice implements LiveVoice {
  _RecordedVoice(this.output, this.voice, this.id);
  final _RecordedOutput output;
  final LiveVoice voice;
  final String? id;

  @override
  bool get started => voice.started;
  @override
  bool get ended => voice.ended;
  @override
  void pause({Duration fade = Duration.zero}) {
    output.control("audio.pause@1", id);
    voice.pause(fade: fade);
  }

  @override
  void resume() {
    output.control("audio.resume@1", id);
    voice.resume();
  }

  @override
  void stop({Duration fade = Duration.zero}) {
    output.control("audio.stop@1", id, {"fadeUs": fade.inMicroseconds});
    voice.stop(fade: fade);
  }
}

class _RecordedBeds extends _RecordedOutput implements LiveBedOutput {
  _RecordedBeds(super.output, this.beds, super.recorder, super.isSecret);
  final LiveBedOutput beds;
  @override
  Duration get now => beds.now;
  @override
  bool has(PlacedClip clip) => beds.has(clip);
  @override
  Future<bool> load(PlacedClip clip) => beds.load(clip);
  @override
  LiveBedVoice playBed(
    ClipMix mix, {
    required LiveSoundPart part,
    required Duration at,
  }) {
    final heard = ClipMix.levelled(
      mix.placed,
      delay: at - now,
      seek: mix.seek,
      plays: mix.plays,
      startsAt: mix.startsAt,
      fades: mix.fades,
    );
    return _RecordedBedVoice(
      this,
      beds.playBed(mix, part: part, at: at),
      begin(heard, part),
      part,
    );
  }
}

class _RecordedBedVoice implements LiveBedVoice {
  _RecordedBedVoice(this.output, this.voice, this.id, this.part);
  final _RecordedOutput output;
  final LiveBedVoice voice;
  final String? id;
  final LiveSoundPart part;
  @override
  void fadeTo(double level, {required Duration over}) {
    output.control("audio.level@1", id, {
      "level": level,
      "overUs": over.inMicroseconds,
    });
    voice.fadeTo(level, over: over);
  }

  @override
  void stop({Duration fade = Duration.zero}) {
    output.control("audio.stop@1", id, {"fadeUs": fade.inMicroseconds});
    voice.stop(fade: fade);
  }
}
