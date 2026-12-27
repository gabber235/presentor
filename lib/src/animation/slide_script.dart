import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

/// A speaker note and the moment it is said: [at] after the press that
/// started its stage.
@immutable
class ScriptNote {
  /// Creates a note of [text] said [at] into its stage.
  const ScriptNote(this.text, {this.at = Duration.zero, this.secret = false});

  /// What the presenter says.
  final String text;

  /// How long after the press that started the stage the note is said.
  final Duration at;

  /// Whether the note gives an answer away, as a [Secret] on the slide does.
  final bool secret;

  /// This note as it may be read while the secrets are hidden: a [secret]
  /// one says only that there is a note.
  ScriptNote get covered =>
      secret ? ScriptNote("A secret note", at: at, secret: true) : this;

  /// This note said [at] into its stage instead.
  ScriptNote movedTo(Duration at) => ScriptNote(text, at: at, secret: secret);

  @override
  bool operator ==(Object other) =>
      other is ScriptNote &&
      other.text == text &&
      other.at == at &&
      other.secret == secret;

  @override
  int get hashCode => Object.hash(text, at, secret);

  @override
  String toString() => "ScriptNote($text, $at)";
}

/// A beat a play of a slide reached ([Beat]): its key and when it played.
@immutable
class ScriptBeat {
  /// Creates the record of the beat [key], which started [start] into its
  /// stage, after a [wait], and lasted [length], with [marks] at their times in it, hitting
  /// the sound kinds of [sounds].
  const ScriptBeat({
    required this.key,
    required this.start,
    required this.length,
    this.wait = Duration.zero,
    this.marks = const {},
    this.sounds = const {},
    this.speed = 1,
    this.cut = false,
  });

  /// The key of the beat, such as `Launch/liftoff/climb`, by which a
  /// [Overrides] retimes it.
  final String key;

  /// How long after the press that started its stage the beat started.
  final Duration start;

  /// How long the beat lasted: its length in code, or in the [Overrides].
  final Duration length;

  /// How long the beat waited before its [start]: its wait in code, or
  /// in the [Overrides].
  final Duration wait;

  /// When each mark of the beat lies, from the beat's start, by the mark's
  /// key, such as `Launch/liftoff/climb@arrive`.
  final Map<String, Duration> marks;

  /// The sound kinds the beat hits ([Beat.sounds]), by the key of the cue
  /// each plays at: the beat's own key, a mark's or its end's
  /// ([ScriptKey.end]).
  final Map<String, SoundKind> sounds;

  /// How many times as fast as written the beat played, at the speed of its
  /// stage ([StudioSetting.speed]). Its other times are as the talk plays
  /// them, so a length in the [Overrides] is [length] times this.
  final double speed;

  /// Whether a cancellation prevented the end cue.
  final bool cut;

  /// The cues the beat sends ([StudioCue]): its start, each of its marks
  /// and its end ([ScriptKey.end]), each with the time it comes from the
  /// beat's start, in that order. The one list of what a beat cues, for
  /// the animator's live cues and the timeline's.
  List<StudioCue> get cues => [
    (key: key, kind: StudioKind.beat, at: Duration.zero),
    for (final MapEntry(key: mark, value: at) in marks.entries)
      (key: mark, kind: StudioKind.mark, at: at),
    if (!cut) (key: ScriptKey.end(key), kind: StudioKind.mark, at: length),
  ];

  /// How long after the press that started its stage the beat ended.
  Duration get end => start + length;

  @override
  bool operator ==(Object other) =>
      other is ScriptBeat &&
      other.key == key &&
      other.start == start &&
      other.length == length &&
      other.wait == wait &&
      other.speed == speed &&
      other.cut == cut &&
      mapEquals(other.sounds, sounds) &&
      mapEquals(other.marks, marks);

  @override
  int get hashCode => Object.hash(
    key,
    start,
    length,
    wait,
    speed,
    cut,
    Object.hashAllUnordered(sounds.entries.map((e) => (e.key, e.value))),
    Object.hashAllUnordered(marks.entries.map((e) => (e.key, e.value))),
  );

  @override
  String toString() => "ScriptBeat($key, $start, $length, marks: $marks)";
}

/// The slide's exit: what its script plays after its last stage block,
/// once next is pressed on its last stage, such as the slide leaving.
///
/// Its times are on the clock of the last stage, from the press that
/// started that stage, as every time of the [ScriptStep] it belongs to.
@immutable
class ScriptExit {
  /// Creates the exit that starts [start] into the last stage and plays
  /// for [duration], with the [notes] it says, the [beats] it starts and
  /// the signals it [moves].
  const ScriptExit({
    required this.start,
    required this.duration,
    this.notes = const [],
    this.beats = const [],
    this.moves = const [],
  });

  /// When next is pressed on the last stage and the exit starts, from the
  /// press that started the last stage: the step's [ScriptStep.length].
  final Duration start;

  /// How long the exit plays, from its [start] until the script ends.
  final Duration duration;

  /// When the exit ends, from the press that started the last stage.
  Duration get end => start + duration;

  /// What the exit says, each note at its moment on the last stage's clock.
  final List<ScriptNote> notes;

  /// The beats the exit starts, each at its start on the last stage's
  /// clock.
  final List<ScriptBeat> beats;

  /// The labelled signals the exit moves, as [ScriptStep.moves].
  final List<String> moves;

  @override
  bool operator ==(Object other) =>
      other is ScriptExit &&
      other.start == start &&
      other.duration == duration &&
      listEquals(other.notes, notes) &&
      listEquals(other.beats, beats) &&
      listEquals(other.moves, moves);

  @override
  int get hashCode => Object.hash(
    start,
    duration,
    Object.hashAll(notes),
    Object.hashAll(beats),
    Object.hashAll(moves),
  );

  @override
  String toString() =>
      "ScriptExit($start, $duration, notes: $notes, beats: $beats, "
      "moves: $moves)";
}

/// One stage of a slide as the presenter rehearses it: what to say, and how
/// long the stage animates before it waits for the next press.
///
/// Its press, rest and length are whole frames of the talk
/// ([framesPerSecond]), counted from the frame its chapter starts
/// on ([origin]); they become time only through [FrameCount.frames], so every
/// reader presses next on the frame a presentation and a film press it.
@immutable
class ScriptStep {
  /// Creates the rehearsal view of one stage.
  const ScriptStep({
    required this.notes,
    required this.restFrames,
    this.planned,
    this.moves = const [],
    this.key,
    this.origin = 0,
    this.startFrame = 0,
    int? lengthFrames,
    this.hold,
    this.speed = 1,
    this.beats = const [],
    this.sounds = const [],
    this.exit,
    this.inHandout = true,
  }) : lengthFrames = lengthFrames ?? restFrames;

  /// The speaker notes of this stage, in the order they are said, with
  /// those of the slide's [exit] for the last stage.
  final List<ScriptNote> notes;

  /// How many frames the stage plays from its press until it waits for
  /// input, or until the slide's animation ends for its last stage: when it
  /// comes to rest.
  final int restFrames;

  /// How long the stage plays from its press until it comes to rest:
  /// [restFrames] as time.
  Duration get duration => _between(startFrame, startFrame + restFrames);

  /// The key of the stage, such as `Launch/liftoff`, for a stage made with
  /// [StageExtension.stage], or the slide's id ([Slide.id]) for the one
  /// stage of a slide without a script. It is `null` only for an animation
  /// that plays no slide.
  final String? key;

  /// The frame of the talk the stage's chapter starts on
  /// ([Animator.origin]), which [startFrame] and the lengths count from.
  final int origin;

  /// The frame the press that started this stage came on, from the start of
  /// the slide's animation, as the slide plays by itself.
  final int startFrame;

  /// When the press that started this stage came, from the start of the
  /// slide's animation: [startFrame] as time.
  Duration get start => _between(0, startFrame);

  /// How many frames the stage stays up when the slide plays by itself,
  /// from its press to the next, as the [StagePacing] of its play says
  /// ([Playthrough.pacing]): its [hold] or, without one, what the pacing
  /// gives a stage that came to rest after [restFrames]; never fewer than
  /// its rest. [Autoplay] presses next on it in a presentation it paces.
  final int lengthFrames;

  /// How long the stage stays up when the slide plays by itself, from its
  /// press to the next: [lengthFrames] as time.
  Duration get length => _between(startFrame, endFrame);

  /// How long the [Overrides] holds this stage, from its press to the next,
  /// or `null` when it gives no hold for its [key]. A hold that is not a
  /// whole number of frames presses next on the nearest frame
  /// ([lengthFrames]).
  final Duration? hold;

  /// How many times as fast as written the stage plays until it rests
  /// ([StudioSetting.speed]).
  final double speed;

  /// The frame the next press comes on, from the start of the slide's
  /// animation, as the slide plays by itself.
  int get endFrame => startFrame + lengthFrames;

  /// When the next press comes, from the start of the slide's animation:
  /// [endFrame] as time.
  Duration get end => _between(0, endFrame);

  /// The time from frame [from] to frame [to] of the chapter, on the talk's
  /// frame grid.
  Duration _between(int from, int to) =>
      (origin + to).frames - (origin + from).frames;

  /// Every beat that started in this stage, in the order they started,
  /// with beats in rounds of named loops and threads beside the script,
  /// and for the last stage those of the slide's [exit].
  final List<ScriptBeat> beats;

  /// The sounds this stage cues by name, such as `cue(SoundTrack("bell"))`,
  /// each once, with those of the slide's [exit] for the last stage.
  final List<SoundTrack> sounds;

  /// The slide's exit, on the last stage of a slide with stage blocks,
  /// or null for any other stage and for a slide without a script.
  final ScriptExit? exit;

  /// Whether a handout gets a page of this stage at rest: true unless the
  /// stage leaves itself out with [AnimationRef.skipInHandout].
  final bool inHandout;

  /// How long the presenter means to spend on this stage, from
  /// [AnimationRef.plan], or `null` without a plan.
  final Duration? planned;

  /// The labelled signals this stage leaves with another value than it
  /// found them, numbers folded into families such as `packet_*_x`: what
  /// moves while the presenter says [notes].
  final List<String> moves;

  @override
  bool operator ==(Object other) =>
      other is ScriptStep &&
      listEquals(other.notes, notes) &&
      other.restFrames == restFrames &&
      other.planned == planned &&
      listEquals(other.moves, moves) &&
      other.key == key &&
      other.origin == origin &&
      other.startFrame == startFrame &&
      other.lengthFrames == lengthFrames &&
      other.hold == hold &&
      other.speed == speed &&
      listEquals(other.beats, beats) &&
      listEquals(other.sounds, sounds) &&
      other.exit == exit &&
      other.inHandout == inHandout;

  @override
  int get hashCode => Object.hash(
    Object.hashAll(notes),
    restFrames,
    planned,
    Object.hashAll(moves),
    key,
    origin,
    startFrame,
    lengthFrames,
    hold,
    speed,
    Object.hashAll(beats),
    Object.hashAll(sounds),
    exit,
    inHandout,
  );

  @override
  String toString() =>
      "ScriptStep($notes, $restFrames frames, planned: $planned, "
      "key: $key, origin: $origin, "
      "start: frame $startFrame, length: $lengthFrames frames, hold: $hold, speed: $speed, "
      "beats: $beats, sounds: $sounds, exit: $exit, "
      "in handout: $inHandout)";
}

/// Reads the script of a slide: the notes its animation writes with
/// [AnimationRef.say], and how long each stage takes.
extension SlideScript on Slide {
  /// One [ScriptStep] per stage of this slide.
  ///
  /// Plays this slide as a deck of its own, as a [Playthrough] does, so it
  /// changes nothing that is shown. For a slide in a deck, ask the play of
  /// the deck instead ([Playthrough.steps]), where the slide starts from
  /// what the slides before it left behind. The slide is not built, so
  /// notes and plans must not depend on measured sizes. Every knob, stage,
  /// beat and mark that [overrides] names has the value it gives.
  List<ScriptStep> scriptSteps({Overrides overrides = Overrides.none}) =>
      Playthrough([this], overrides: overrides).steps(0);
}
