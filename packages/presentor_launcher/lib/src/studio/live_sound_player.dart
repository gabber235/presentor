import "dart:async";

import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

/// Plays placed clips one by one, as a presenter gets to them.
abstract interface class LiveSoundOutput {
  /// Makes the audio of [clips] ready, so each plays at once when it is
  /// asked for.
  Future<void> prepare(Iterable<PlacedClip> clips);

  /// Plays [clip] after [delay], or from as far into it as a negative delay
  /// says; with [loop] again and again until it is stopped.
  LiveVoice start(PlacedClip clip, {required Duration delay, bool loop});

  /// Lets go of every sound.
  Future<void> dispose();
}

/// One clip a [LiveSoundOutput] plays.
abstract interface class LiveVoice {
  /// Whether it sounds already.
  bool get started;

  /// Whether it played to its end or was stopped.
  bool get ended;

  /// Stops it, over [fade] when it sounds already.
  void stop({Duration fade});
}

/// Plays the sound of a talk while it is presented, at the pace of the
/// presenter.
///
/// Only what plays with a stage, a beat or a mark does, since a fixed time of
/// the film means nothing here. Pressing on plays the effects and the voice
/// of the new stage and drops what the stage before had not started, as does
/// pressing while a stage still moves, which ends its movement. Going
/// back or jumping plays none again. The music is the piece that belongs to
/// where the talk is: it plays on through the stages, and fades out as the
/// next one starts or where it is to stop.
class LiveSoundPlayer implements LiveSound {
  /// Plays the clips of [layer], and what [library] picks for the kinds of
  /// the talk, over an output [open] gives, which it opens once sound is
  /// turned on.
  LiveSoundPlayer({
    required this.layer,
    required this.open,
    required this.setting,
    this.library,
  }) {
    setting.addListener(_chosen);
    layer.addListener(_edited);
    library?.addListener(_edited);
    _offer(null);
  }

  /// The talk's studio layer, followed live.
  final ValueListenable<StudioLayer> layer;

  /// The sound library of the talks folder, followed live, or null without
  /// one.
  final ValueListenable<SoundLibrary>? library;

  /// Opens the output.
  final LiveSoundOutput Function() open;

  @override
  final LiveSoundSetting setting;

  @override
  final ValueNotifier<Set<LiveSoundPart>> offers = ValueNotifier(const {});

  /// How long a voice or an effect takes to go when the presenter moves
  /// away from it.
  static final leave = 250.ms;

  /// How long after a move without a cue the talk is taken to have jumped.
  static final _settles = 80.ms;

  LiveSoundOutput? _output;
  Presentor? _presentor;
  _LivePlan? _plan;
  Timer? _ahead;
  Timer? _landing;
  final _turns = <Timer>[];
  final _voices = <({LiveSoundPart part, LiveVoice voice})>[];
  ({PlacedClip piece, LiveVoice voice})? _music;
  PresentationPosition? _at;
  String? _entered;
  final _planned = <String>{};
  StudioCue? _stage;
  bool _hurried = false;
  bool _disposed = false;

  bool _plays(LiveSoundPart part) => setting.value.plays(part);

  @override
  VoidCallback follow(Presentor presentor) {
    _leave();
    _presentor = presentor;
    _at = presentor.position.value;
    void moved() => _moved(presentor.position.value);
    presentor
      ..addCueListener(_cued)
      ..hurries.addListener(_hurry)
      ..position.addListener(moved);
    _begin();
    return () {
      presentor
        ..removeCueListener(_cued)
        ..hurries.removeListener(_hurry)
        ..position.removeListener(moved);
      if (_presentor == presentor) _leave();
    };
  }

  void _leave() {
    _ahead?.cancel();
    _landing?.cancel();
    _presentor = null;
    _plan = null;
    _entered = null;
    _stage = null;
    _silence();
  }

  void _silence() {
    _stopEffects(all: true);
    _switchTo(null, over: leave);
  }

  StudioLayer get _layer => switch (library) {
    final library? => layer.value.withLibrary(library.value),
    null => layer.value,
  };

  /// Plays the talk to its end in short steps between the frames, so the
  /// presentation never waits for it, and then plans what plays when. The
  /// stage that is up by then gets what it has still to come.
  void _begin() {
    _ahead?.cancel();
    final presentor = _presentor;
    if (presentor == null || !setting.value.on) return;
    final play = presentor.playthrough;
    if (!play.isPlayed) {
      final spent = Stopwatch()..start();
      if (!play.playAhead(() => spent.elapsed < _slice)) {
        _ahead = Timer(_between, _begin);
        return;
      }
    }
    _replan();
    _join();
  }

  /// How far into a sound it may still start for a stage that was up
  /// before the talk was planned.
  static final _joinable = 150.ms;

  static final _slice = 3.ms;
  static final _between = 6.ms;

  void _join() {
    final (plan, cue, presentor) = (_plan, _stage, _presentor);
    if (plan == null || presentor == null) return;
    final stage = cue == null ? null : plan.stageOf(cue.key);
    final at = _at;
    if (stage == null || at == null || plan.stageAt(at) != stage) {
      return _land();
    }
    _enter(plan, stage, presentor.elapsed - cue!.at, joins: true);
  }

  void _replan() {
    final presentor = _presentor;
    if (presentor == null) return;
    final plan = _plan = _LivePlan(presentor.playthrough, _layer);
    _offer(plan);
    _prepare();
  }

  void _offer(_LivePlan? plan) {
    final clips = {for (final clip in layer.value.clips) clip.id: clip};
    final found =
        plan?.parts ??
        {
          if (_layer.library.sounds.isNotEmpty) LiveSoundPart.effects,
          for (final clip in clips.values)
            if (clip.rootIn(clips) case final root?
                when root.key != StudioClip.fixed)
              clip.track.part,
        };
    if (!setEquals(found, offers.value)) offers.value = found;
  }

  void _prepare() {
    final (plan, at) = (_plan, _at);
    if (plan == null || at == null) return;
    final output = _output ??= open();
    final first = plan.indexAt(at);
    if (first == null) return;
    unawaited(
      output.prepare([
        for (final stage in plan.stages.skip(first).take(4)) ...stage.clips,
        ...plan.music,
      ]),
    );
  }

  void _chosen() {
    if (_presentor == null) return;
    if (!setting.value.on) {
      _ahead?.cancel();
      return _silence();
    }
    if (_plan == null) return _begin();
    if (_music == null && _voices.isEmpty) return _join();
    for (final part in [LiveSoundPart.effects, LiveSoundPart.voice]) {
      if (!_plays(part)) _stopPart(part);
    }
    _land();
  }

  void _edited() {
    if (_plan == null) return _offer(null);
    _replan();
    if (setting.value.on) _land();
  }

  /// Hears that the presentation shows [position]. A press tells the cue of
  /// its stage too, so a step forward waits for that; anything else is a
  /// jump.
  void _moved(PresentationPosition position) {
    final before = _at;
    _at = position;
    _landing?.cancel();
    final plan = _plan;
    if (plan == null || !setting.value.on) return;
    _prepare();
    final stage = plan.stageAt(position);
    if (stage != null && stage.key.isNotEmpty && stage.key == _entered) return;
    final forward = before != null && _follows(before, position);
    if (!forward) {
      _entered = null;
      _stage = null;
      _stopEffects(all: true);
      return _land(again: true);
    }
    _landing = Timer(_settles, _land);
  }

  static bool _follows(PresentationPosition a, PresentationPosition b) =>
      b.slide == a.slide && b.stage == a.stage + 1 ||
      b.slide == a.slide + 1 && b.stage == 0;

  /// Has the music be what plays where the talk is; with [again] a piece
  /// that ended starts over.
  void _land({bool again = false}) {
    _cancelTurns();
    final (plan, at) = (_plan, _at);
    if (plan == null || at == null) return;
    final stage = plan.stageAt(at);
    _switchTo(
      stage == null ? null : plan.musicAt(stage.end - 1.ms),
      again: again,
    );
  }

  void _cued(StudioCue cue) {
    if (cue.kind == StudioKind.stage) _stage = cue;
    final (plan, presentor) = (_plan, _presentor);
    if (plan == null || presentor == null || !setting.value.on) return;
    final ago = presentor.elapsed - cue.at;
    if (cue.kind == StudioKind.stage) {
      final stage = plan.stageOf(cue.key);
      if (stage != null) _enter(plan, stage, ago);
      return;
    }
    if (_hurried || _planned.contains(cue.key)) return;
    for (final clip in plan.clipsOf(cue.key)) {
      _hit(clip, clip.start - clip.rootAt - ago);
    }
  }

  /// Drops the effects still to come of a stage that plays to its end at
  /// once, with the cues it tells on the way there, and has the music be what
  /// plays at that end.
  void _hurry() {
    _dropWaiting();
    _hurried = true;
    scheduleMicrotask(() {
      _hurried = false;
      if (setting.value.on) _land();
    });
  }

  void _dropWaiting() => _voices.removeWhere((playing) {
    if (playing.voice.started) return false;
    playing.voice.stop();
    return true;
  });

  void _enter(
    _LivePlan plan,
    _LiveStage stage,
    Duration ago, {
    bool joins = false,
  }) {
    _landing?.cancel();
    _entered = stage.key;
    _stopEffects(all: false);
    _planned
      ..clear()
      ..addAll(stage.keys);
    for (final clip in stage.clips) {
      final delay = clip.start - stage.start - ago;
      if (joins && delay < -_joinable) continue;
      _hit(clip, delay);
    }
    _cancelTurns();
    _switchTo(plan.musicAt(joins ? stage.start + ago : stage.start));
    for (final turn in plan.turnsIn(stage)) {
      if (turn - stage.start < ago) continue;
      _turns.add(
        Timer(turn - stage.start - ago, () => _switchTo(plan.musicAt(turn))),
      );
    }
  }

  void _hit(PlacedClip clip, Duration delay) {
    final part = clip.clip.track.part;
    if (!_plays(part) || clip.played + delay <= Duration.zero) return;
    _voices
      ..removeWhere((playing) => playing.voice.ended)
      ..add((part: part, voice: _output!.start(clip, delay: delay)));
  }

  /// Drops the effects that did not start yet and lets the others ring out,
  /// or with [all] stops those too. The voice of a stage always stops.
  void _stopEffects({required bool all}) {
    _planned.clear();
    _voices.removeWhere((playing) {
      final stays =
          !all &&
          playing.part == LiveSoundPart.effects &&
          playing.voice.started;
      if (!stays) playing.voice.stop(fade: leave);
      return !stays;
    });
  }

  void _stopPart(LiveSoundPart part) => _voices.removeWhere((playing) {
    if (playing.part != part) return false;
    playing.voice.stop(fade: leave);
    return true;
  });

  void _cancelTurns() {
    for (final turn in _turns) {
      turn.cancel();
    }
    _turns.clear();
  }

  void _switchTo(PlacedClip? piece, {Duration? over, bool again = false}) {
    if (piece == null) _cancelTurns();
    final next = _plays(LiveSoundPart.music) ? piece : null;
    final now = _music;
    if (next?.clip.id == now?.piece.clip.id &&
        !(again && next != null && now!.voice.ended)) {
      return;
    }
    now?.voice.stop(fade: over ?? now.piece.clip.handover);
    _music = next == null
        ? null
        : (
            piece: next,
            voice: _output!.start(
              next,
              delay: Duration.zero,
              loop: next.clip.loop,
            ),
          );
  }

  /// Stops every sound and lets go of the output.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    setting.removeListener(_chosen);
    layer.removeListener(_edited);
    library?.removeListener(_edited);
    _leave();
    offers.dispose();
    await _output?.dispose();
  }
}

extension on ClipTrack {
  LiveSoundPart get part => switch (this) {
    ClipTrack.music => LiveSoundPart.music,
    ClipTrack.voice || ClipTrack.narration => LiveSoundPart.voice,
    ClipTrack.sound || ClipTrack.pick => LiveSoundPart.effects,
  };
}

/// A stage and what plays with it but the music.
class _LiveStage {
  _LiveStage(TimelineStage stage, Iterable<PlacedClip> linked)
    : key = stage.key,
      start = stage.start,
      end = stage.end,
      keys = {
        for (final beat in stage.beats) ...[
          beat.key,
          ScriptKey.end(beat.key),
          for (final mark in beat.marks) mark.key,
        ],
      },
      clips = [
        for (final clip in linked)
          if (clip.key == stage.key ||
              stage.beats.any(
                (beat) => beat.clips.any((placed) => placed.isSame(clip)),
              ))
            clip,
      ];

  final String key;
  final Duration start;
  final Duration end;
  final Set<String> keys;
  final List<PlacedClip> clips;
}

/// Where everything of a talk plays when it is presented: [play] is the
/// talk as it moves live, without the holds and waits of its film.
class _LivePlan {
  factory _LivePlan(Playthrough play, StudioLayer layer) {
    final timeline = StudioTimeline.of(play, studio: layer);
    final linked = [
      for (final clip in timeline.clips)
        if (clip.key != StudioClip.fixed) clip.alone,
    ];
    final effects = [
      for (final clip in linked)
        if (clip.clip.track != ClipTrack.music) clip,
    ];
    final byKey = <String, List<PlacedClip>>{};
    for (final clip in effects) {
      (byKey[ScriptKey.withoutRounds(clip.key)] ??= []).add(clip);
    }
    final stages = [
      for (final stage in timeline.stages) _LiveStage(stage, effects),
    ];
    final times = <String, Duration>{
      for (final stage in timeline.stages) ...{
        stage.key: stage.start,
        for (final beat in stage.beats) ...{
          beat.key: beat.start,
          ScriptKey.end(beat.key): beat.end,
          for (final mark in beat.marks) mark.key: beat.start + mark.at,
        },
      },
    };
    return _LivePlan._(
      stages,
      {
        for (final (index, stage) in timeline.stages.indexed)
          stage.position: index,
      },
      byKey,
      [
        for (final clip in linked)
          if (clip.clip.track == ClipTrack.music) clip,
      ]..sort((a, b) => a.start.compareTo(b.start)),
      times,
    );
  }

  _LivePlan._(
    this.stages,
    this._positions,
    this._byKey,
    this.music,
    this._times,
  );

  final List<_LiveStage> stages;
  final Map<PresentationPosition, int> _positions;
  final Map<String, List<PlacedClip>> _byKey;
  final Map<String, Duration> _times;

  /// The pieces of music, in the order they start.
  final List<PlacedClip> music;

  Set<LiveSoundPart> get parts => {
    if (music.isNotEmpty) LiveSoundPart.music,
    for (final clips in _byKey.values)
      for (final clip in clips) clip.clip.track.part,
  };

  int? indexAt(PresentationPosition position) => _positions[position];

  _LiveStage? stageAt(PresentationPosition position) =>
      switch (indexAt(position)) {
        final index? => stages[index],
        null => null,
      };

  _LiveStage? stageOf(String key) =>
      stages.where((stage) => stage.key == key).firstOrNull;

  /// What plays at [key], for a round of a loop the plan does not reach
  /// what its last round before it plays.
  List<PlacedClip> clipsOf(String key) {
    final all = _byKey[ScriptKey.withoutRounds(key)] ?? const [];
    if (all.isEmpty) return all;
    final own = all.where((clip) => clip.key == key).toList();
    if (own.isNotEmpty || ScriptKey.roundOf(key) == null) return own;
    final last = all.last.key;
    return all.where((clip) => clip.key == last).toList();
  }

  Duration? _stops(PlacedClip piece) => switch (piece.clip.until) {
    null => null,
    final key => _times[key],
  };

  /// The piece that belongs to the moment [at]: the last to start by then,
  /// unless it was to stop before.
  PlacedClip? musicAt(Duration at) {
    final piece = music.where((piece) => piece.start <= at).lastOrNull;
    if (piece == null) return null;
    final stops = _stops(piece);
    return stops != null && stops > piece.start && stops <= at ? null : piece;
  }

  /// When the music changes while [stage] is up, after its start.
  List<Duration> turnsIn(_LiveStage stage) => [
    for (final piece in music) ...[piece.start, ?_stops(piece)],
  ].where((at) => at > stage.start && at < stage.end).toSet().toList()..sort();
}

extension on PlacedClip {
  bool isSame(PlacedClip other) => clip.id == other.clip.id && key == other.key;

  /// This clip with no later piece to make room for and one round of its
  /// loop, since both follow the presenter.
  PlacedClip get alone => PlacedClip(
    clip,
    sound,
    key,
    at,
    rootAt: rootAt,
    kind: kind,
    level: level,
    cents: cents,
    beatEnd: beatEnd,
  );
}
