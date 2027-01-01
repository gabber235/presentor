import "dart:async";
import "dart:math" as math;

import "package:collection/collection.dart";
import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";
import "package:presentor/takes.dart";
import "package:presentor_launcher/src/studio/live_beds.dart";
import "package:presentor_launcher/src/studio/live_sound_output.dart";
import "package:presentor_launcher/src/studio/recorded_sound_output.dart";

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
/// Music follows the stage in view, even on the way back. Going back parks
/// the live voice and effects with the visit ([Presentor.parked]). Playing
/// forward in review sounds the movements again. Returning resumes the live
/// sounds and waits. A jump or restart discards them.
///
/// What the talk puts on its lanes ([SoundLane]) plays next to that; a bed on
/// the music lane stands in for the pieces of the studio for as long as it is
/// there ([LiveBeds]).
///
/// While the talk waits for what it cannot show yet ([Presentor.held]) the
/// music plays on, the voice pauses, and nothing starts.
class LiveSoundPlayer implements LiveSound {
  /// Plays the clips of [layer], and what [library] picks for the kinds of
  /// the talk, over an output [open] gives, which it opens once sound is
  /// turned on.
  LiveSoundPlayer({
    required this.layer,
    required this.open,
    required this.setting,
    this.liveEffects = const {},
    this.library,
    this.recorder,
  }) {
    _choice = setting.value;
    setting.addListener(_chosen);
    layer.addListener(_edited);
    library?.addListener(_edited);
    _offer(null);
  }

  /// The talk's studio layer, followed live.
  final ValueListenable<StudioLayer> layer;

  /// The effects input during the show can start ([Deck.liveEffects]), made
  /// ready beside those the scripts cue.
  final Set<SoundTrack> liveEffects;

  /// The performance receiving actual resolved audio while recording.
  final TakeRecorder? Function()? recorder;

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
  late LiveSoundChoice _choice;

  LiveSoundOutput _ensureOutput() {
    if (_output case final output?) return output;
    final opened = open();
    final capture = recorder;
    final privateSources = <String>{};
    final output = _output = capture == null
        ? opened
        : recordSoundOutput(
            opened,
            capture,
            isSecret: (mix, part) {
              final signals = _presentor?.signals;
              if (signals == null) return false;
              final book = SoundBook(_layer);
              final beds = [
                if (_plan case final plan?)
                  for (final held in plan.beds) held.bed,
                for (final lane in SoundLane.all) ?signals.read(lane),
              ];
              for (final bed in beds.where((bed) => bed.secret)) {
                for (final track in bed.tracks) {
                  final hash = book.sourceOf(track)?.sound.hash;
                  if (hash != null) privateSources.add(hash);
                }
              }
              return privateSources.contains(mix.placed.sound.hash);
            },
          );
    for (final part in LiveSoundPart.values) {
      output.setVolume(part, _choice.volumeOf(part) / 100);
    }
    return output;
  }

  LiveBeds? _beds;
  Presentor? _presentor;
  _LivePlan? _plan;
  Timer? _ahead;
  Timer? _landing;
  final _turns = <Timer>[];
  final _voices = <_PlayingClip>[];
  VoidCallback? _stopListening;
  bool _hasScriptEffects = false;
  PresentationPosition? _at;
  String? _entered;
  final _planned = <String>{};
  StudioCue? _stage;

  /// When [_stage] started, on the clock of [Presentor.visitTime].
  Duration _stageAt = Duration.zero;
  _Parked? _parked;
  _Held? _held;
  bool _hurried = false;
  bool _disposed = false;
  bool _secretsHidden = true;

  @override
  void secretsHidden(bool hidden) {
    _secretsHidden = hidden;
    _beds?.secretsHidden(hidden);
  }

  bool _plays(LiveSoundPart part) => setting.value.plays(part);

  @override
  VoidCallback follow(Presentor presentor) {
    _leave();
    _presentor = presentor;
    _stopListening = presentor.listen(_hear);
    _at = presentor.parked.value ?? presentor.position.value;
    void moved() => _moved(presentor.position.value);
    presentor
      ..parked.addListener(_parkedChanged)
      ..position.addListener(moved)
      ..held.addListener(_heldChanged);
    if (presentor.held.value) _heldChanged();
    if (presentor.parked.value case final live?) _park(presentor, live);
    _begin();
    return () {
      presentor
        ..parked.removeListener(_parkedChanged)
        ..position.removeListener(moved)
        ..held.removeListener(_heldChanged);
      if (_presentor == presentor) _leave();
    };
  }

  void _hear(PresentationEvent event) {
    switch (event) {
      case PresentationCue(:final cue):
        _cued(cue);
      case PresentationWithdrawal(:final keys):
        _withdraw(keys);
      case PresentationHurry():
        _hurry();
      case PresentationScriptEvent(:final player, :final event):
        _script(player, event);
    }
  }

  void _withdraw(Set<String> keys) => _voices.removeWhere((playing) {
    if (playing.owner != null ||
        playing.voice.started ||
        !keys.contains(playing.key)) {
      return false;
    }
    playing.voice.stop();
    return true;
  });

  final _nextEffect = <String, int>{};

  void _leave() {
    _nextEffect.clear();
    _stopListening?.call();
    _stopListening = null;
    _hasScriptEffects = false;
    _ahead?.cancel();
    _landing?.cancel();
    _presentor = null;
    _held = null;
    _beds?.isHeld = false;
    _discardParked();
    _plan = null;
    _entered = null;
    _stage = null;
    _silence();
    _beds?.leave();
  }

  void _silence() {
    _beds
      ?..fill(null, over: leave)
      ..hear((_) => false);
    _stopMatching((_) => true);
    _planned.clear();
    _cancelTurns();
  }

  StudioLayer get _layer => switch (library) {
    final library? => layer.value.withLibrary(library.value),
    null => layer.value,
  };

  /// Plays the talk to its end in short steps between the frames, so the
  /// presentation never waits for it, and plans what plays when: first of the
  /// slide that is up and the next, as soon as those are played, and in the
  /// end of all of it. A stage that was up before it was planned gets what it
  /// has still to come.
  void _begin() {
    _ahead?.cancel();
    final presentor = _presentor;
    if (presentor == null || !setting.value.on) return;
    final play = presentor.playthrough;
    if (!play.isPlayed) {
      final spent = Stopwatch()..start();
      if (!play.playAhead(() => spent.elapsed < _slice)) {
        _ahead = Timer(_between, _begin);
      }
    }
    final planned = _plan?.slides ?? 0;
    final wanted = presentor.position.value.slide + 1;
    if (play.played == planned) return;
    if (!play.isPlayed && (play.played < wanted || planned > wanted)) return;
    final isNews = _plan?.stageAt(presentor.position.value) == null;
    _replan();
    if (isNews) _join();
  }

  /// How far into a sound it may still start for a stage that was up
  /// before the talk was planned.
  static final _joinable = 150.ms;

  static final _slice = 3.ms;
  static final _between = 6.ms;

  void _join() {
    if (_parked case final parked?) {
      parked.joins = true;
      return _musicAtPosition();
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
    final play = presentor.playthrough;
    final plan = _plan = _LivePlan(play.opening(play.played), _layer);
    _offer(plan);
    if (_effectsOf(plan).toList() case final clips when clips.isNotEmpty) {
      unawaited(_ensureOutput().prepare(clips));
    }
    _prepare();
    _followBeds(plan, presentor);
  }

  Iterable<PlacedClip> _effectsOf(_LivePlan? plan) {
    final book = SoundBook(_layer);
    return {...liveEffects, ...?plan?.scriptSounds}.expand(book.effectsOf);
  }

  void _followBeds(_LivePlan plan, Presentor presentor) {
    (_beds ??= LiveBeds(
        output: _ensureOutput(),
        voices: () => [
          for (final (:part, :voice, owner: _, key: _) in _voices)
            if (part == LiveSoundPart.voice &&
                setting.value.volumeOf(part) > 0 &&
                !voice.ended)
              voice.started,
        ],
        voiceAudible: () => setting.value.volumeOf(LiveSoundPart.voice) > 0,
      ))
      ..isHeld = _held != null
      ..secretsHidden(_secretsHidden)
      ..hear(_plays)
      ..follow(presentor.signals, SoundBook(_layer))
      ..prepare(plan.beds.map((held) => held.bed));
  }

  void _offer(_LivePlan? plan) {
    final clips = {for (final clip in layer.value.clips) clip.id: clip};
    final found =
        (plan == null || plan.slides < _presentor!.slides.length
            ? null
            : plan.parts) ??
        {
          if (_layer.library.sounds.isNotEmpty) LiveSoundPart.effects,
          for (final clip in clips.values)
            if (clip.rootIn(clips) case final root?
                when root.key != StudioClip.fixed)
              clip.track.part,
        };
    if (_hasScriptEffects || _effectsOf(plan).isNotEmpty) {
      found.add(LiveSoundPart.effects);
    }
    if (!setEquals(found, offers.value)) offers.value = found;
  }

  void _prepare() {
    final (plan, at) = (_plan, _at);
    if (plan == null || at == null) return;
    final output = _ensureOutput();
    final first = plan.indexAt(at);
    if (first == null) return;
    unawaited(
      output.prepare([
        for (final stage in plan.stages.skip(first).take(4)) ...stage.clips,
        for (final piece in plan.music) piece.placed,
      ]),
    );
  }

  void _chosen() {
    final previous = _choice;
    _choice = setting.value;
    for (final part in LiveSoundPart.values) {
      if (_choice.volumeOf(part) == previous.volumeOf(part)) continue;
      _output?.setVolume(part, _choice.volumeOf(part) / 100);
    }
    if (previous.on == _choice.on && setEquals(previous.parts, _choice.parts)) {
      _beds?.look();
      return;
    }
    if (_presentor == null) return;
    if (!setting.value.on) {
      _ahead?.cancel();
      return _silence();
    }
    if (_plan == null) return _begin();
    _beds?.hear(_plays);
    if (!previous.on) {
      _join();
      return _begin();
    }
    for (final part in [LiveSoundPart.effects, LiveSoundPart.voice]) {
      if (_plays(part)) continue;
      _stopMatching((playing) => playing.part == part);
    }
  }

  void _edited() {
    if (_plan == null) return _offer(null);
    _replan();
    if (setting.value.on) _catchUpMusic();
  }

  /// Has the music be what plays at this moment of the stage that is up, with
  /// the changes that are still to come in it; outside a stage it entered,
  /// what plays at the end of the stage it is on.
  void _catchUpMusic() {
    final (plan, entered, presentor) = (_plan, _entered, _presentor);
    if (plan == null || entered == null || presentor == null) return _land();
    if (_parked != null) return _land();
    final stage = plan.stageOf(entered);
    if (stage == null || plan.stageAt(presentor.position.value) != stage) {
      return _land();
    }
    _playMusicFrom(plan, stage, presentor.visitTime - _stageAt);
  }

  void _playMusicFrom(_LivePlan plan, _LiveStage stage, Duration ago) {
    _cancelTurns();
    final now = stage.start + ago;
    _beds?.fill(plan.musicAt(stage, now < stage.last ? now : stage.last));
    _turnMusic(plan, stage, ago);
  }

  void _heldChanged() {
    final presentor = _presentor;
    if (presentor == null) return;
    if (!presentor.held.value) return scheduleMicrotask(_goOn);
    if (_held != null) return;
    final paused = [
      for (final playing in _voices)
        if (playing.part == LiveSoundPart.voice || !playing.voice.started)
          playing,
    ];
    for (final playing in paused) {
      playing.voice.pause(fade: leave);
    }
    _held = _Held(paused, turns: _turns.any((turn) => turn.isActive));
    _cancelTurns();
    _beds?.isHeld = true;
  }

  /// Goes on after the talk stood still, once the cues of what starts now have
  /// been told.
  void _goOn() {
    final (held, presentor) = (_held, _presentor);
    if (held == null || presentor == null || presentor.held.value) return;
    _held = null;
    for (final playing in held.voices) {
      if (_voices.contains(playing)) playing.voice.resume();
    }
    _beds?.isHeld = false;
    final (plan, entered) = (_plan, _entered);
    if (!held.turns || _turns.isNotEmpty || plan == null) return;
    if (_parked != null || entered == null) return;
    if (plan.stageOf(entered) case final stage?) {
      _turnMusic(plan, stage, presentor.visitTime - _stageAt);
    }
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

  /// Holds the live speech and effects while the presenter reviews something
  /// earlier than [live].
  void _park(Presentor presentor, PresentationPosition live) {
    _parked = _Parked(
      live,
      elapsed: presentor.elapsed,
      visitTime: presentor.visitTime,
      rested: !presentor.awake.value,
      turns: (_held?.turns ?? false) || _turns.any((turn) => turn.isActive),
      landing: _landing?.isActive ?? false,
      music: _beds?.piece,
      cursor: presentor.position.value,
      voices: List.of(_voices),
      planned: Set.of(_planned),
    );
    _landing?.cancel();
    _cancelTurns();
    for (final (part: _, :voice, owner: _, key: _) in _voices) {
      voice.pause(fade: leave);
    }
    _voices.clear();
    _planned.clear();
    _beds?.look();
  }

  /// Goes on with the visit that was [parked] from where it was.
  void _takeUp(_Parked parked, Presentor presentor) {
    _stopEffects(all: true);
    _parked = null;
    _voices.addAll(parked.voices);
    _planned.addAll(parked.planned);
    for (final (part: _, :voice, owner: _, key: _) in _voices) {
      voice.resume();
    }
    _beds?.look();
    if (parked.joins) return _join();
    if (parked.lands) return _catchUpMusic();
    _beds?.fill(parked.music);
    if (parked.landing) _landing = Timer(_settles, _land);
    final (plan, entered) = (_plan, _entered);
    if (!parked.turns || plan == null || entered == null) return;
    if (plan.stageOf(entered) case final stage?) {
      _turnMusic(plan, stage, presentor.visitTime - _stageAt);
    }
  }

  void _stopMatching(bool Function(_PlayingClip) matches) {
    for (final voices in [_voices, ?_parked?.voices]) {
      voices.removeWhere((playing) {
        if (!matches(playing)) return false;
        playing.voice.stop(fade: leave);
        return true;
      });
    }
  }

  void _discardParked() {
    final parked = _parked;
    if (parked == null) return;
    for (final playing in parked.voices) {
      playing.voice.stop(fade: leave);
    }
    _parked = null;
  }

  void _abandon() {
    _discardParked();
    _entered = null;
    _stage = null;
    _at = _presentor?.position.value;
    _stopEffects(all: true);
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
      if (!parked.isLeft) {
        if (!_follows(parked.cursor, position)) _stopEffects(all: true);
        parked.cursor = position;
        return _musicAtPosition();
      }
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

  void _land({bool again = false}) {
    if (_parked case final parked?) parked.lands = true;
    _musicAtPosition(again: again);
  }

  void _musicAtPosition({bool again = true}) {
    _cancelTurns();
    final (plan, at) = (_plan, _presentor?.position.value);
    if (plan == null || at == null || !setting.value.on) return;
    final stage = plan.stageAt(at);
    if (stage == null && at.slide >= plan.slides) return;
    _beds?.fill(
      stage == null ? null : plan.musicAt(stage, stage.last),
      again: again,
    );
  }

  void _cued(StudioCue cue) {
    final presentor = _presentor;
    if (presentor == null) return;
    if (_parked?.isLeft ?? false) _abandon();
    final ago = presentor.elapsed - cue.at;
    if (cue.kind == StudioKind.stage && _parked == null) {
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
    _dropWaiting();
    _hurried = true;
    scheduleMicrotask(() {
      _hurried = false;
      if (!setting.value.on) return;
      if (_parked != null) return _musicAtPosition();
      if (_entered case final entered?) _stageAt -= _lengthOf(entered);
      _land();
    });
  }

  Duration _lengthOf(String stage) => switch (_plan?.stageOf(stage)) {
    final stage? => stage.end - stage.start,
    null => Duration.zero,
  };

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
    if (_parked == null) _entered = stage.key;
    _stopEffects(all: false);
    _planned
      ..clear()
      ..addAll(stage.keys);
    for (final clip in stage.clips) {
      final delay = clip.start - stage.start - ago;
      if (joins && delay < -_joinable) continue;
      _hit(clip, delay);
    }
    if (_parked != null) return;
    _playMusicFrom(plan, stage, ago);
  }

  /// Has the music change where it does in what is left of [stage], [ago]
  /// after its start.
  void _turnMusic(_LivePlan plan, _LiveStage stage, Duration ago) {
    for (final turn in plan.turnsIn(stage)) {
      if (turn - stage.start < ago) continue;
      _turns.add(
        Timer(
          turn - stage.start - ago,
          () => _beds?.fill(plan.musicAt(stage, turn)),
        ),
      );
    }
  }

  void _script(ScriptPlayer player, ScriptEvent event) {
    if (event.isReplay) return;
    if (event is ScriptEnded && event.status != ScriptStatus.finished) {
      _stopMatching((playing) {
        final owner = playing.owner;
        return owner != null &&
            owner.$1 == player &&
            owner.$2.isWithin(event.id);
      });
      return;
    }
    if (event is! ScriptCueReached) return;
    if (_parked != null && player == _presentor?.scripts) return;
    final track = event.payload;
    if (track is! SoundTrack) return;
    if (!_hasScriptEffects) {
      _hasScriptEffects = true;
      _offer(_plan);
    }
    if (!_plays(LiveSoundPart.effects)) return;
    final level = track.levelIn(player.signals.read);
    if (level == 0) return;
    final versions = SoundBook(_layer).effectsOf(track);
    if (versions.isEmpty) {
      debugPrint("Presentor: no unique playable sound named ${track.name}");
      return;
    }
    final index = _nextEffect[track.name] ?? 0;
    final clip = versions[index % versions.length];
    _nextEffect[track.name] = index + 1;
    _hit(
      clip.atLevel(20 * math.log(level) / math.ln10),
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
    if (_parked != null && part != LiveSoundPart.effects) return;
    if (!_plays(part) || clip.played + delay <= Duration.zero) return;
    final output = _ensureOutput();
    final playing = (
      part: part,
      voice: output.start(clip, part: part, delay: delay),
      owner: owner,
      key: clip.key,
    );
    _voices
      ..removeWhere((playing) => playing.voice.ended)
      ..add(playing);
    if (owner == null && (_presentor?.held.value ?? false)) {
      playing.voice.pause();
      _held?.voices.add(playing);
    }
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

  void _cancelTurns() {
    for (final turn in _turns) {
      turn.cancel();
    }
    _turns.clear();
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

typedef _PlayingClip = ({
  String key,
  LiveSoundPart part,
  LiveVoice voice,
  (ScriptPlayer, ScriptCueReached)? owner,
});

/// What goes on once the talk does after it stood still ([Presentor.held]).
class _Held {
  _Held(this.voices, {required this.turns});

  /// What was paused.
  final List<_PlayingClip> voices;

  /// Whether the music was still to change in the stage.
  final bool turns;
}

/// The live visit while the presenter reviews something earlier, and what is
/// to happen to its sound once they return.
class _Parked {
  _Parked(
    this.position, {
    required this.cursor,
    required this.elapsed,
    required this.visitTime,
    required this.rested,
    required this.turns,
    required this.landing,
    required this.music,
    required this.voices,
    required this.planned,
  });

  PresentationPosition cursor;
  final PlacedClip? music;
  final List<_PlayingClip> voices;
  final Set<String> planned;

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
  _LiveStage(TimelineStage stage, Iterable<PlacedClip> linked, this.index)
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

  /// Where it stands among the stages of the talk.
  final int index;
  final String key;
  final Duration start;
  final Duration end;

  /// The last moment that is its own: its start when it does not move.
  Duration get last => end - start > 1.ms ? end - 1.ms : start;
  final Set<String> keys;
  final List<PlacedClip> clips;
}

/// A moment of a talk: [at] on its clock, while [stage] is up. Stages that do
/// not move share one time, and only the stage tells them apart.
class _LiveMoment {
  const _LiveMoment(this.at, this.stage);

  /// The moment [at] of something that plays with [key], one of [stages] or a
  /// beat of it. What starts before its own stage does so in the stage that
  /// is up then.
  factory _LiveMoment.of(String key, Duration at, List<_LiveStage> stages) {
    final own = stages.lastWhereOrNull(
      (stage) => stage.key == key || stage.keys.contains(key),
    );
    final up = stages
        .take(own == null ? stages.length : own.index + 1)
        .lastWhereOrNull((stage) => stage.start <= at);
    return _LiveMoment(at, up?.index ?? 0);
  }

  final Duration at;
  final int stage;

  /// Whether the talk has come this far, [now] on its clock while [up] is up.
  bool isReachedAt(_LiveStage up, Duration now) =>
      at < now || at == now && stage <= up.index;
}

/// A piece of music, with the moments it starts and is to stop.
class _LiveMusic {
  _LiveMusic(this.placed, List<_LiveStage> stages, Map<String, Duration> times)
    : starts = _LiveMoment.of(placed.key, placed.start, stages),
      stops = switch (placed.clip.stopAfter(
        placed.start,
        times,
        key: placed.key,
      )) {
        MapEntry(:final key, value: final at) => _LiveMoment.of(
          key,
          at,
          stages,
        ),
        null => null,
      };

  final PlacedClip placed;
  final _LiveMoment starts;
  final _LiveMoment? stops;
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
      for (final (index, stage) in timeline.stages.indexed)
        _LiveStage(stage, effects, index),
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
      play.slides.length,
      stages,
      {
        for (final (index, stage) in timeline.stages.indexed)
          stage.position: index,
      },
      {
        for (final moment in play.laneMoments)
          for (final entry in moment.beds.entries)
            (lane: entry.key, bed: entry.value),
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
          if (clip.clip.track == ClipTrack.music)
            _LiveMusic(clip, stages, times),
      ],
      {
        for (var chapter = 0; chapter < play.slides.length; chapter++)
          for (final step in play.steps(chapter)) ...step.sounds,
      },
    );
  }

  _LivePlan._(
    this.slides,
    this.stages,
    this._positions,
    this.beds,
    this._byKey,
    this.music,
    this.scriptSounds,
  );

  /// How many slides of the talk it knows, from the first on.
  final int slides;
  final List<_LiveStage> stages;
  final Map<PresentationPosition, int> _positions;

  /// What the lanes hold at the end of the stages.
  final Set<({SoundLane lane, SoundBed bed})> beds;
  final Map<String, List<PlacedClip>> _byKey;

  /// The pieces of music, in the order they start.
  final List<_LiveMusic> music;

  /// The sounds the scripts cue by name.
  final Set<SoundTrack> scriptSounds;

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

  /// The piece that belongs to the moment [at] while [stage] is up: the last
  /// to start by then, unless it was to stop before.
  PlacedClip? musicAt(_LiveStage stage, Duration at) {
    final piece = music
        .where((piece) => piece.starts.isReachedAt(stage, at))
        .lastOrNull;
    if (piece == null) return null;
    final isOver = piece.stops?.isReachedAt(stage, at) ?? false;
    return isOver ? null : piece.placed;
  }

  /// When the music changes while [stage] is up, after its start.
  List<Duration> turnsIn(_LiveStage stage) => [
    for (final piece in music) ...[piece.starts.at, ?piece.stops?.at],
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
