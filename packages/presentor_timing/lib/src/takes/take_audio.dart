import "package:presentor_timing/src/clip_mix.dart";
import "package:presentor_timing/src/placed_clip.dart";
import "package:presentor_timing/src/sound_kind.dart";
import "package:presentor_timing/src/studio_clip.dart";
import "package:presentor_timing/src/studio_sound.dart";
import "package:presentor_timing/src/takes/take.dart";
import "package:presentor_timing/src/takes/take_json.dart";
import "package:presentor_timing/src/takes/take_resolved.dart";

/// A resolved device playback request, saved without executable code.
class TakeAudio {
  /// Describes the request [mix] that the output accepted.
  const TakeAudio(this.mix);

  /// The resolved source and envelope.
  final ClipMix mix;

  /// Stores the exact source, pitch, trim, gain and envelope of [mix].
  Map<String, Object?> toJson({required String part}) => {
    "part": part,
    "clip": mix.placed.clip.toRow(),
    "sound": mix.placed.sound.toRow(),
    "key": mix.placed.key,
    "cents": mix.placed.cents,
    "level": mix.placed.level,
    "atUs": mix.placed.at.inMicroseconds,
    if (mix.placed.kind case final kind?)
      "kind": {
        "name": kind.name,
        "importance": kind.importance.name,
        "landing": kind.landing.name,
        "ending": kind.ending.name,
      },
    "beatEndUs": ?mix.placed.beatEnd?.inMicroseconds,
    "playEndUs": ?mix.placed.playEnd?.inMicroseconds,
    "delayUs": mix.delay.inMicroseconds,
    "seekUs": mix.seek.inMicroseconds,
    "playsUs": mix.plays.inMicroseconds,
    "startsAt": mix.startsAt,
    "fades": [for (final fade in mix.fades) _fade(fade)],
  };

  static const _parts = {"voice", "effects", "music"};

  static Map<String, Object?> _fade(ClipFade fade) => {
    "afterUs": fade.after.inMicroseconds,
    "lengthUs": fade.length.inMicroseconds,
    "from": fade.from,
    "to": fade.to,
  };

  /// Reads a stored request and reports malformed or incompatible fields.
  static ClipMix decode(Map<String, Object?> value) {
    final json = TakeJson(value);
    final sound = StudioSound.ofRow(json.object("sound").json);
    final original = StudioClip.ofRow(json.object("clip").json, {
      sound.hash: sound,
    });
    final part = json.read<String>("part");
    if (!_parts.contains(part)) {
      throw FormatException("Unknown recorded audio channel $part");
    }
    final clip = original.copyWith(
      key: "Take/audio",
      id: original.track.onePerKey ? "Take/audio" : "recorded",
      loop: false,
      until: () => null,
    );
    final kind = value["kind"] == null ? null : json.object("kind");
    final placed = PlacedClip(
      clip,
      sound,
      json.read("key"),
      Duration(microseconds: json.maybe<int>("atUs") ?? 0),
      kind: kind == null
          ? null
          : SoundKind(
              kind.read("name"),
              importance: kind.choice("importance", SoundImportance.values),
              landing: kind.choice("landing", SoundLanding.values),
              ending: kind.choice("ending", SoundEnding.values),
            ),
      cents: json.read("cents"),
      level: json.read<num>("level").toDouble(),
      beatEnd: value["beatEndUs"] == null ? null : json.time("beatEndUs"),
      playEnd: value["playEndUs"] == null ? null : json.time("playEndUs"),
    );
    return ClipMix.levelled(
      placed,
      delay: json.time("delayUs"),
      seek: json.time("seekUs"),
      plays: json.time("playsUs"),
      startsAt: json.read<num>("startsAt").toDouble(),
      fades: [
        for (final value in json.read<List<Object?>>("fades"))
          if (TakeJson.of(value, "A recorded fade") case final fade)
            ClipFade(
              after: fade.time("afterUs"),
              length: fade.time("lengthUs"),
              from: fade.read<num>("from").toDouble(),
              to: fade.read<num>("to").toDouble(),
            ),
      ],
    );
  }
}

/// Device audio is reproduced from the resolved choices that were heard.
extension TakeRecordedAudio on ResolvedTake {
  /// Whether this performance uses the resolved audio recording format.
  bool get hasRecordedSound =>
      take.manifest.initial["audio"] == 1 ||
      take.records.whereType<TakeOutcome>().any(
        (event) => event.operation.startsWith("audio."),
      );

  /// Exact starts, silence, pauses and fades, transformed by the same edits
  /// as the picture. Retiming changes cue placement and preserves source rate.
  List<ClipMix> get recordedSound => recordedMix();

  /// Samples recorded audio while retaining the host's disclosure gate, of
  /// only the channels [parts] when given: `voice`, `effects` and `music`,
  /// the one each sound was heard on. A clip's track does not say it, since a
  /// sound of the library is a pick wherever it plays.
  List<ClipMix> recordedMix({bool includeSecrets = true, Set<String>? parts}) {
    final voices = <String, _AudioVoice>{};
    final gains = <String, double>{};
    final events =
        outcomes
            .where((outcome) => outcome.record.operation.startsWith("audio."))
            .toList()
          ..sort(
            (a, b) => a.source == b.source
                ? a.record.order.compareTo(b.record.order)
                : a.source.compareTo(b.source),
          );
    final pieces = <_AudioPiece>[];
    for (final outcome in events) {
      final event = outcome.record;
      final at = outcome.source;
      final json = TakeJson(event.result);
      switch (event.operation) {
        case "audio.start@1":
          if (!includeSecrets && event.result["secret"] == true) continue;
          final part = json.read<String>("part");
          if (parts != null && !parts.contains(part)) continue;
          final mix = TakeAudio.decode(event.result);
          final repeat = event.result["repeatUs"] == null
              ? null
              : json.time("repeatUs");
          if (repeat != null && repeat <= Duration.zero) {
            throw const FormatException(
              "A recorded loop needs a positive period",
            );
          }
          voices[event.id] = _AudioVoice(
            mix,
            part,
            at + mix.delay,
            gain:
                (event.result["channelGain"] as num?)?.toDouble() ??
                gains[part] ??
                1,
            repeat: repeat,
          );
        case "audio.pause@1":
          voices[json.read("voice")]?.pause(
            at,
            event.result["fadeUs"] == null
                ? Duration.zero
                : json.time("fadeUs"),
            pieces,
          );
        case "audio.resume@1":
          voices[json.read("voice")]?.resume(at, pieces);
        case "audio.stop@1":
          final voice = voices.remove(json.read("voice"));
          voice?.stop(at, json.time("fadeUs"), pieces);
        case "audio.level@1":
          voices[json.read("voice")]?.level(
            at,
            json.read<num>("level").toDouble(),
            json.time("overUs"),
          );
        case "audio.gain@1":
          final part = json.read<String>("part");
          final gain = json.read<num>("gain").toDouble();
          gains[part] = gain;
          for (final voice in voices.values.where(
            (voice) => voice.part == part,
          )) {
            voice.channel(at, gain, pieces);
          }
        default:
          throw FormatException(
            "This version cannot replay ${event.operation}",
          );
      }
    }
    for (final voice in voices.values) {
      voice.stop(take.length, Duration.zero, pieces);
    }
    final result = <ClipMix>[];
    for (final piece in pieces) {
      for (final segment in segments) {
        final start = _later(piece.at, segment.from);
        final end = _earlier(piece.at + piece.mix.plays, segment.to);
        if (end <= start) continue;
        final cut = start - piece.at;
        final source = cut == Duration.zero
            ? piece.mix
            : piece.mix.resumeAfter(cut);
        final output = segment.outputAt(start);
        final room = segment.outputAt(end) - output;
        result.add(
          ClipMix.levelled(
            source.placed,
            delay: output,
            seek: source.seek,
            plays: _earlier(source.plays, room),
            startsAt: source.startsAt * piece.gain,
            fades: [
              for (final fade in source.fades)
                if (fade.after < room)
                  ClipFade(
                    after: fade.after,
                    length: fade.length,
                    from: fade.from * piece.gain,
                    to: fade.to * piece.gain,
                  ),
            ],
          ),
        );
      }
    }
    return result..sort((a, b) => a.delay.compareTo(b.delay));
  }
}

Duration _later(Duration a, Duration b) => a > b ? a : b;
Duration _earlier(Duration a, Duration b) => a < b ? a : b;

class _AudioPiece {
  const _AudioPiece(this.at, this.mix, this.gain);
  final Duration at;
  final ClipMix mix;
  final double gain;
}

class _AudioVoice {
  _AudioVoice(
    this.mix,
    this.part,
    this.at, {
    required this.gain,
    this.repeat,
    this.played = Duration.zero,
    List<ClipFade>? fades,
  }) : _fades = List.of(fades ?? mix.fades);

  final ClipMix mix;
  final String part;
  final Duration? repeat;
  final List<ClipFade> _fades;
  Duration at;
  Duration played;
  bool paused = false;
  ({_AudioVoice voice, Duration end})? _tail;
  Duration pending = Duration.zero;
  double gain;

  Duration _into(Duration time) => time <= at
      ? Duration.zero
      : repeat == null
      ? _earlier(time - at, mix.plays - played)
      : time - at;

  void _emit(Duration time, List<_AudioPiece> pieces) {
    if (paused || time <= at || repeat == null && played >= mix.plays) return;
    final length = _into(time);
    final full = ClipMix.levelled(
      mix.placed,
      delay: Duration.zero,
      seek: mix.seek,
      plays: repeat == null ? mix.plays : length + played,
      startsAt: mix.startsAt,
      fades: _fades,
    );
    var consumed = Duration.zero;
    while (consumed < length) {
      final elapsed = played + consumed;
      final phase = repeat == null
          ? elapsed
          : Duration(
              microseconds: elapsed.inMicroseconds % repeat!.inMicroseconds,
            );
      final room = repeat == null
          ? length - consumed
          : _earlier(length - consumed, repeat! - phase);
      final current = elapsed == Duration.zero
          ? full
          : full.resumeAfter(elapsed);
      final audible = _earlier(room, mix.plays - phase);
      if (audible > Duration.zero) {
        pieces.add(
          _AudioPiece(
            at + consumed,
            ClipMix.levelled(
              current.placed,
              delay: Duration.zero,
              seek: mix.seek + phase,
              plays: audible,
              startsAt: current.startsAt,
              fades: current.fades,
            ),
            gain,
          ),
        );
      }
      consumed += room;
    }
    played += length;
    at = time;
  }

  /// Pauses at [time], where it goes on from later, while what is heard
  /// still fades out over [fade].
  void pause(Duration time, Duration fade, List<_AudioPiece> pieces) {
    if (paused) return;
    pending = time < at ? at - time : Duration.zero;
    _emit(time, pieces);
    if (time >= at && fade > Duration.zero) {
      _tail = (
        voice: _AudioVoice(
          mix,
          part,
          time,
          gain: gain,
          repeat: repeat,
          played: played,
          fades: _fades,
        )..level(time, 0, fade),
        end: time + fade,
      );
    }
    paused = true;
  }

  void _endTail(Duration time, List<_AudioPiece> pieces) {
    final tail = _tail;
    if (tail == null) return;
    _tail = null;
    tail.voice._emit(_earlier(time, tail.end), pieces);
  }

  void resume(Duration time, List<_AudioPiece> pieces) {
    if (!paused) return;
    _endTail(time, pieces);
    at = time + pending;
    pending = Duration.zero;
    paused = false;
  }

  void stop(Duration time, Duration fade, List<_AudioPiece> pieces) {
    _endTail(time, pieces);
    if (paused || time < at) return;
    if (fade > Duration.zero) level(time, 0, fade);
    _emit(time + fade, pieces);
  }

  void channel(Duration time, double next, List<_AudioPiece> pieces) {
    _emit(time, pieces);
    gain = next;
    _tail?.voice.channel(_earlier(time, _tail!.end), next, pieces);
  }

  void level(Duration time, double target, Duration over) {
    final into = played + _into(time);
    final source = ClipMix.levelled(
      mix.placed,
      delay: Duration.zero,
      seek: mix.seek,
      plays: mix.plays,
      startsAt: mix.startsAt,
      fades: _fades,
    );
    final from = source.levelAt(into);
    final kept = [
      for (final fade in _fades)
        if (fade.after < into)
          if (fade.end <= into)
            fade
          else
            ClipFade(
              after: fade.after,
              from: fade.from,
              to: from,
              length: into - fade.after,
            ),
    ];
    _fades
      ..clear()
      ..addAll(kept)
      ..add(ClipFade(after: into, from: from, to: target, length: over));
  }
}
