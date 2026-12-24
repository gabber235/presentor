import "dart:async";
import "dart:math" as math;

import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/live_beds.dart";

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

  /// Holds it where it is, silent after [fade], or before its start when it
  /// still waits for that. It keeps what it says of [started] and [ended].
  void pause({Duration fade});

  /// Goes on from where [pause] held it, with what was left of its wait. Does
  /// nothing to one that is not held.
  void resume();

  /// Stops it, over [fade] when it sounds already.
  void stop({Duration fade});
}

/// Plays the sound of a talk while it is presented, at the pace of the
/// presenter.
///
/// Only what plays with a stage, a beat or a mark does, since a fixed time of
/// the film means nothing here. Pressing on plays the effects and the voice
/// of the new stage and drops what the stage before had not started, as does
/// pressing while a stage still moves, which ends its movement. Jumping plays
/// none again. The music is the piece that belongs to where the talk is: it
/// plays on through the stages, and fades out as the next one starts or where
/// it is to stop.
///
/// Going back parks the sound with the live visit ([Presentor.parked]): a
/// review is silent, and returning goes on with every sound, wait and piece of
/// music from where it was. Leaving the visit for good, by a jump or by
/// playing a stage again, drops its effects and its voice.
///
/// What the talk puts on its lanes ([SoundLane]) plays next to that, when the
/// output can play it ([LiveBedOutput]); a bed on the music lane stands in for
/// the pieces of the studio for as long as it is there ([LiveBeds]).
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
  LiveBeds? _beds;
  Presentor? _presentor;
  _LivePlan? _plan;
  Timer? _ahead;
  Timer? _landing;
  final _turns = <Timer>[];
  final _voices =
      <
        ({
          LiveSoundPart part,
          LiveVoice voice,
          (ScriptPlayer, ScriptCueReached)? owner,
        })
      >[];
  VoidCallback? _stopScripts;
  bool _hasScriptEffects = false;
  ({PlacedClip piece, LiveVoice voice})? _music;
  PresentationPosition? _at;
  String? _entered;
  final _planned = <String>{};
  StudioCue? _stage;

  /// When [_stage] started, on the clock of [Presentor.visitTime].
  Duration _stageAt = Duration.zero;
  _Parked? _parked;
  bool _hurried = false;
  bool _disposed = false;

  bool _plays(LiveSoundPart part) => setting.value.plays(part);

  @override
  VoidCallback follow(Presentor presentor) {
    _leave();
    _presentor = presentor;
    _stopScripts = presentor.addScriptListener(_script);
    _at = presentor.parked.value ?? presentor.position.value;
    void moved() => _moved(presentor.position.value);
    presentor
      ..addCueListener(_cued)
      ..hurries.addListener(_hurry)
      ..parked.addListener(_parkedChanged)
      ..position.addListener(moved);
    if (presentor.parked.value case final live?) _park(presentor, live);
    _begin();
    return () {
      presentor
        ..removeCueListener(_cued)
        ..hurries.removeListener(_hurry)
        ..parked.removeListener(_parkedChanged)
        ..position.removeListener(moved);
      if (_presentor == presentor) _leave();
    };
  }

  void _leave() {
    _stopScripts?.call();
    _stopScripts = null;
    _hasScriptEffects = false;
    _ahead?.cancel();
    _landing?.cancel();
    _presentor = null;
    _parked = null;
    _plan = null;
    _entered = null;
    _stage = null;
    _silence();
    _beds?.leave();
  }

  void _silence() {
    _beds?.hear((_) => false);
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
    if (_parked case final parked?) {
      parked.joins = true;
      return;
    }
    final (plan, cue, presentor) = (_plan, _stage, _presentor);
    if (plan == null || presentor == null) return;
    final stage = cue == null ? null : plan.stageOf(cue.key);
    final at = _at;
    if (stage == null || at == null || plan.stageAt(at) != stage) {
      return _land();
    }
    _enter(plan, stage, presentor.visitTime - _stageAt, joins: true);
  }

  void _replan() {
    final presentor = _presentor;
    if (presentor == null) return;
    final plan = _plan = _LivePlan(presentor.playthrough, _layer);
    _offer(plan);
    _prepare();
    _followBeds(plan, presentor);
  }

  void _followBeds(_LivePlan plan, Presentor presentor) {
    final output = _output ??= open();
    if (output is! LiveBedOutput) return;
    final beds = _beds ??= LiveBeds(
      output: output as LiveBedOutput,
      voices: () => [
        for (final (:part, :voice, owner: _) in _voices)
          if (part == LiveSoundPart.voice && !voice.ended) voice.started,
      ],
      onHeld: _musicHeld,
    );
    if (_parked != null) beds.park();
    beds
      ..hear(_plays)
      ..follow(presentor.signals, SoundBook(_layer))
      ..prepare(plan.beds.map((held) => held.bed));
  }

  /// Hands the music over to the lanes, or takes it back.
  void _musicHeld() {
    if (!(_beds?.holdsMusic ?? false)) return _land();
    final music = _music;
    _music = null;
    music?.voice.stop(fade: music.piece.clip.handover);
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
    if (_hasScriptEffects) found.add(LiveSoundPart.effects);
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
    _beds?.hear(_plays);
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

  void _parkedChanged() {
    final presentor = _presentor;
    if (presentor == null) return;
    if (presentor.parked.value case final live?) {
      if (_parked != null) _abandonAndLand();
      return _park(presentor, live);
    }
    final parked = _parked;
    if (parked == null) return;
    parked.isLeft = true;
    scheduleMicrotask(() {
      if (identical(_parked, parked)) _abandonAndLand();
    });
  }

  /// Holds everything where it is while the presenter reviews something
  /// earlier than [live].
  void _park(Presentor presentor, PresentationPosition live) {
    _parked = _Parked(
      live,
      elapsed: presentor.elapsed,
      visitTime: presentor.visitTime,
      rested: !presentor.awake.value,
      turns: _turns.any((turn) => turn.isActive),
      landing: _landing?.isActive ?? false,
    );
    _landing?.cancel();
    _cancelTurns();
    for (final (part: _, :voice, owner: _) in _voices) {
      voice.pause(fade: leave);
    }
    _music?.voice.pause(fade: leave);
    _beds?.park();
  }

  /// Goes on with the visit that was [parked] from where it was.
  void _takeUp(_Parked parked, Presentor presentor) {
    _parked = null;
    for (final (part: _, :voice, owner: _) in _voices) {
      voice.resume();
    }
    final settles = parked.joins || parked.lands;
    if (!settles) _music?.voice.resume();
    _beds?.resume();
    if (parked.joins) return _join();
    if (parked.lands) return _land();
    if (parked.landing) _landing = Timer(_settles, _land);
    final (plan, entered) = (_plan, _entered);
    if (!parked.turns || plan == null || entered == null) return;
    if (plan.stageOf(entered) case final stage?) {
      _turnMusic(plan, stage, presentor.visitTime - _stageAt);
    }
  }

  /// Drops the effects and the voice of the visit that was parked. Its music
  /// stays held until the next [_switchTo], which comes with the cue of a
  /// stage that is played again, or else soon after.
  void _abandon() {
    _parked = null;
    _entered = null;
    _stage = null;
    _at = _presentor?.position.value;
    _stopEffects(all: true);
    _beds?.abandon();
    _landing = Timer(_settles, _land);
  }

  void _abandonAndLand() {
    _abandon();
    _landing?.cancel();
    _land(again: true);
  }

  /// Hears that the presentation shows [position]. A press tells the cue of
  /// its stage too, so a step forward waits for that; anything else is a
  /// jump, but for the steps of a review and the return from it.
  void _moved(PresentationPosition position) {
    if ((_parked, _presentor) case (final parked?, final presentor?)) {
      if (!parked.isLeft) return;
      if (parked.isTakenUpBy(presentor)) return _takeUp(parked, presentor);
      _abandon();
    }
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
    if (_parked case final parked?) {
      parked.lands = true;
      return;
    }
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
    final presentor = _presentor;
    if (presentor == null) return;
    if (_parked case final parked?) {
      if (!parked.isLeft) return;
      _abandon();
    }
    final ago = presentor.elapsed - cue.at;
    if (cue.kind == StudioKind.stage) {
      _stage = cue;
      _stageAt = presentor.visitTime - ago;
    }
    final plan = _plan;
    if (plan == null || !setting.value.on) return;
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
    if (_parked != null) return;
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
    _turnMusic(plan, stage, ago);
  }

  /// Has the music change where it does in what is left of [stage], [ago]
  /// after its start.
  void _turnMusic(_LivePlan plan, _LiveStage stage, Duration ago) {
    for (final turn in plan.turnsIn(stage)) {
      if (turn - stage.start < ago) continue;
      _turns.add(
        Timer(turn - stage.start - ago, () => _switchTo(plan.musicAt(turn))),
      );
    }
  }

  void _script(ScriptPlayer player, ScriptEvent event) {
    if (event.isReplay) return;
    if (event is ScriptEnded && event.status != ScriptStatus.finished) {
      _voices.removeWhere((playing) {
        final owner = playing.owner;
        if (owner == null ||
            owner.$1 != player ||
            !owner.$2.isWithin(event.id)) {
          return false;
        }
        playing.voice.stop(fade: leave);
        return true;
      });
      return;
    }
    if (event is! ScriptCueReached || _parked != null) return;
    final track = event.payload;
    if (track is! SoundTrack) return;
    if (!_hasScriptEffects) {
      _hasScriptEffects = true;
      _offer(_plan);
    }
    if (!_plays(LiveSoundPart.effects)) return;
    final level = track.levelIn(player.signals.read);
    if (level == 0) return;
    final source = SoundBook(_layer).sourceOf(track);
    if (source == null) {
      debugPrint("Presentor: no unique playable sound named ${track.name}");
      return;
    }
    final clip = source.placedAt(Duration.zero);
    _hit(
      PlacedClip(
        clip.clip,
        clip.sound,
        clip.key,
        clip.at,
        level: 20 * math.log(level) / math.ln10,
      ),
      Duration.zero,
      owner: (player, event),
    );
  }

  void _hit(
    PlacedClip clip,
    Duration delay, {
    (ScriptPlayer, ScriptCueReached)? owner,
  }) {
    final part = owner == null ? clip.clip.track.part : LiveSoundPart.effects;
    if (!_plays(part) || clip.played + delay <= Duration.zero) return;
    final output = _output ??= open();
    _voices
      ..removeWhere((playing) => playing.voice.ended)
      ..add((
        part: part,
        voice: output.start(clip, delay: delay),
        owner: owner,
      ));
    if (part == LiveSoundPart.voice) _beds?.look();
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
    final held = _beds?.holdsMusic ?? false;
    final next = _plays(LiveSoundPart.music) && !held ? piece : null;
    final now = _music;
    if (next?.clip.id == now?.piece.clip.id &&
        !(again && next != null && now!.voice.ended)) {
      now?.voice.resume();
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
    _beds?.dispose();
    offers.dispose();
    await _output?.dispose();
  }
}

/// The live visit while the presenter reviews something earlier, and what is
/// to happen to its sound once they return.
class _Parked {
  _Parked(
    this.position, {
    required this.elapsed,
    required this.visitTime,
    required this.rested,
    required this.turns,
    required this.landing,
  });

  final PresentationPosition position;

  /// The clocks of the presentor as it was parked.
  final Duration elapsed;
  final Duration visitTime;

  /// Whether the presentation rested then, so its clocks were behind.
  final bool rested;

  /// Whether the music was still to change in the stage.
  final bool turns;

  /// Whether it still waited for the cue of the stage.
  final bool landing;

  /// Whether the talk is to be joined on return, since its sound was planned
  /// or turned on during the review.
  bool joins = false;

  /// Whether the music is to be looked up again on return.
  bool lands = false;

  /// Whether the presentor let go of the visit, to return to it or for good.
  bool isLeft = false;

  /// Whether [presentor], which let go of the visit and moved, returned to
  /// it. A jump to the same place leaves the visit's clock running on through
  /// the review, where a return sets it back. When that clock cannot tell,
  /// since no time was counted or some of it was rest, it is a return.
  bool isTakenUpBy(Presentor presentor) {
    if (presentor.position.value != position) return false;
    final reviewed = presentor.elapsed - elapsed;
    if (rested || reviewed == Duration.zero) return true;
    return presentor.visitTime - visitTime < reviewed;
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
      {
        for (final stage in timeline.stages)
          for (final lane in SoundLane.all)
            if (play
                    .worldAtEndOf(
                      stage.position.slide,
                      stage.position.stage,
                    )[lane]
                    ?.value
                case final SoundBed bed)
              (lane: lane, bed: bed),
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
    this.beds,
    this._byKey,
    this.music,
    this._times,
  );

  final List<_LiveStage> stages;
  final Map<PresentationPosition, int> _positions;

  /// What the lanes hold at the end of the stages.
  final Set<({SoundLane lane, SoundBed bed})> beds;
  final Map<String, List<PlacedClip>> _byKey;
  final Map<String, Duration> _times;

  /// The pieces of music, in the order they start.
  final List<PlacedClip> music;

  Set<LiveSoundPart> get parts => {
    if (music.isNotEmpty) LiveSoundPart.music,
    for (final (:lane, bed: _) in beds) lane.part,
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

  Duration? _stops(PlacedClip piece) =>
      piece.clip.stopAfter(piece.start, _times);

  /// The piece that belongs to the moment [at]: the last to start by then,
  /// unless it was to stop before.
  PlacedClip? musicAt(Duration at) {
    final piece = music.where((piece) => piece.start <= at).lastOrNull;
    if (piece == null) return null;
    final stops = _stops(piece);
    return stops != null && stops <= at ? null : piece;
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
