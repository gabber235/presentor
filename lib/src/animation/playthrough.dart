import "dart:math";

import "package:flutter/foundation.dart";
import "package:flutter/scheduler.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/animation/animator.dart";
import "package:presentor/src/animation/forecast.dart";
import "package:presentor/src/core/signal.dart";

/// A deck played through once from its first slide, the same way on every
/// run: the one script of the deck, with each slide as a chapter of it.
///
/// Every chapter plays on the world the chapter before it left behind, a
/// frame at a time, as if the presenter pressed next on every stage as
/// its [pacing] says. So a chapter starts from what the audience saw last, and
/// anything that keeps time, such as a loop next to the script, is where it
/// would have been. Random choices are seeded per chapter.
///
/// Whoever shows a deck at a position, such as a [Presentor] after a jump, a
/// thumbnail or a test, starts from [worldAt] the chapter and plays on from
/// there, so they all show the same world. Chapters are played when first
/// asked for and kept.
///
/// The slides are not built, and nothing needs them to be: no signal is
/// measured from the layout. Where an actor stands needs no layout: its
/// [Place] names a slot or a rect, and only the [World] that draws it works
/// out where that is, from the sizes of the frame it lays out. A world
/// holds signals only: what a
/// script keeps running next to it, such as a loop, ends with its chapter.
class Playthrough {
  /// The play of [slides], in which every knob, stage, beat and mark that
  /// [overrides] names has the value it gives, and the presenter presses
  /// next on every stage as [pacing] says, by default as soon as a stage
  /// without a hold came to rest. The first chapter starts from the world
  /// [start], by default one in which nothing has happened yet.
  ///
  /// Throws an [ArgumentError] when two of [slides] have the same
  /// [Slide.id], since their stages, beats and marks would share their
  /// keys, and when a slide's id cannot be part of a key
  /// ([ScriptKey.check]).
  Playthrough(
    this.slides, {
    Overrides overrides = Overrides.none,
    Map<Signal, SignalData> start = const {},
    this.pacing = const StagePacing.afterRest(),
  }) : _signals = Signals(overrides: overrides),
       _start = start,
       _forecast = null {
    _checkIds(slides);
  }

  Playthrough._after(Playthrough before, Overrides overrides, int changed)
    : slides = before.slides,
      pacing = before.pacing,
      _signals = Signals(overrides: overrides),
      _start = before._start,
      _forecast = [
        for (var chapter = 0; chapter < before.slides.length; chapter++)
          forecastSteps(
            before.expectedSteps(chapter),
            before: before.overrides,
            after: overrides,
            pacing: before.pacing,
          ),
      ] {
    _keep(before, min(changed, before._steps.length));
  }

  Playthrough._trying(Playthrough before, Overrides overrides, int chapter)
    : slides = before.slides,
      pacing = before.pacing,
      _signals = Signals(overrides: overrides),
      _start = before._start,
      _forecast = null {
    final changed = before._firstChanged(overrides);
    _keep(before, min(changed, before._steps.length));
    if (changed < chapter) _rejoins = (before: before, chapter: chapter);
  }

  Playthrough._opening(Playthrough before, int chapters)
    : slides = before.slides.sublist(0, chapters),
      pacing = before.pacing,
      _signals = Signals(overrides: before.overrides),
      _start = before._start,
      _forecast = null {
    _keep(before, chapters);
  }

  /// The play of [slides] with [overrides] and [pacing] that everything
  /// showing them on their own shares, such as thumbnails, handout pages and
  /// test takes, so the deck is played through once rather than once per
  /// view.
  ///
  /// It starts from a world in which nothing has happened yet and presses
  /// next as [pacing] says, by default as soon as each stage without a
  /// hold came to rest. The same list of slides with equal overrides and
  /// pacing gives the same play; it lasts as long as the list does, or
  /// until [forgetShared].
  factory Playthrough.shared(
    List<Slide> slides, {
    Overrides overrides = Overrides.none,
    StagePacing pacing = const StagePacing.afterRest(),
  }) => (_shared[slides] ??= {}).putIfAbsent((
    overrides,
    pacing,
  ), () => Playthrough(slides, overrides: overrides, pacing: pacing));

  void _keep(Playthrough before, int kept) {
    _pagesOf = before.pages;
    if (kept == 0) return;
    _open();
    _worlds.addAll(before._worlds.sublist(1, kept + 1));
    _steps.addAll(before._steps.take(kept));
    _rests.addAll(before._rests.take(kept));
    _lanes.addAll(before._lanes.take(kept));
  }

  /// This play with [overrides] in place of its own. It keeps the chapters
  /// before the first one they change, which play the same, and has only the
  /// rest to play. Until those are played, [expectedSteps] says what their
  /// stages will most likely come to.
  Playthrough withOverrides(Overrides overrides) {
    if (overrides == this.overrides) return this;
    return Playthrough._after(this, overrides, _firstChanged(overrides));
  }

  /// The first chapter whose script reads the knob called [name], also
  /// through another signal, or none of those played so far.
  int? _firstReading(String name) {
    for (final (chapter, world) in _worlds.skip(1).indexed) {
      for (final signal in world.keys) {
        if (signal.identity case Knob(name: final read) when read == name) {
          return chapter;
        }
      }
    }
    return null;
  }

  /// The first chapter that [overrides] could change. A beat of an actor's
  /// behaviour can be in any chapter, and a knob changes the chapters from
  /// the first whose script reads it: one that only widgets read changes
  /// none.
  int _firstChanged(Overrides overrides) {
    final chapters = {
      for (final (index, slide) in slides.indexed) slide.id: index,
    };
    var first = slides.length;
    for (final cell in {
      ...this.overrides.cells.keys,
      ...overrides.cells.keys,
    }) {
      if (this.overrides.cells[cell] == overrides.cells[cell]) continue;
      if (cell.setting == StudioSetting.knob) {
        first = min(first, _firstReading(cell.key) ?? first);
        continue;
      }
      if (cell.key.startsWith("@")) return 0;
      final id = cell.key.split(RegExp("[/@#]")).first;
      first = min(first, chapters[id] ?? first);
    }
    return first;
  }

  static Expando<Map<(Overrides, StagePacing), Playthrough>> _shared =
      Expando();

  static void _checkIds(List<Slide> slides) {
    final first = <String, int>{};
    for (final (index, slide) in slides.indexed) {
      ScriptKey.check(slide.id, "slide id");
      final earlier = first.putIfAbsent(slide.id, () => index);
      if (earlier == index) continue;
      throw ArgumentError(
        "Slides ${earlier + 1} and ${index + 1} of the deck have the same "
            'id, "${slide.id}", so their stages, beats and marks would share '
            "their keys. Give one of them an id of its own, with the id it "
            'is made with or slide.withId("...").',
        "slides",
      );
    }
  }

  /// Forgets every [Playthrough.shared] play, for when the slides changed
  /// in place, as after a hot reload.
  static void forgetShared() => _shared = Expando();

  /// Whether the hot reload being applied has forgotten the shared plays.
  static bool _forgotInThisReload = false;

  /// Forgets every [Playthrough.shared] play once in the hot reload being
  /// applied, however many of those who show a deck are told about it, so
  /// every deck is played again once.
  ///
  /// Call it from `State.reassemble`, before showing the deck again.
  static void forgetSharedInReload() {
    if (_forgotInThisReload) return;
    _forgotInThisReload = true;
    forgetShared();
    SchedulerBinding.instance.addPostFrameCallback(
      (_) => _forgotInThisReload = false,
    );
  }

  /// The pages of the play this one was made from ([withOverrides]), which
  /// the worlds it keeps have on stage.
  List<SlidePage>? _pagesOf;

  final Map<Signal, SignalData> _start;

  /// When the presenter presses next on each stage ([Animator.pacing]),
  /// by default as soon as a stage without a hold came to rest.
  ///
  /// Every [Presentor] of this play lands where a presenter who presses
  /// next then would be, so a look at a waiting stage at its press shows
  /// the world the next stage starts from, with every clock and loop where
  /// it was, and [ScriptStep.length] says when each press comes.
  final StagePacing pacing;

  /// The chapters, in the order they play.
  final List<Slide> slides;

  final Signals _signals;

  /// The knobs and the times of the stages, beats and marks the deck plays
  /// with, by key.
  Overrides get overrides => _signals.overrides;

  /// The page of every slide, an actor that the slide's chapter turns in as
  /// its first move.
  late final List<SlidePage> pages =
      _pagesOf ??
      [for (final (index, slide) in slides.indexed) SlidePage(slide, index)];

  /// The frame of the talk chapter [chapter] starts on: where next was
  /// pressed on the last stage of the chapter before it
  /// ([ScriptStep.endFrame]), counted in whole frames.
  int startFrameOf(int chapter) {
    _playTo(chapter);
    var frame = 0;
    for (final steps in _steps.take(chapter)) {
      if (steps.isNotEmpty) frame += steps.last.endFrame;
    }
    return frame;
  }

  late final Presentor _presentor = Presentor(
    signals: _signals,
    slides: slides,
    playthrough: this,
  );

  /// The world at the start of each chapter played so far, and after the
  /// last of them.
  final _worlds = <Map<Signal, SignalData>>[];
  final _steps = <List<ScriptStep>>[];

  /// What the signals show at the end of each stage of each chapter played
  /// so far.
  final _rests = <List<Map<Signal, SignalData>>>[];

  /// What the lanes hold during each chapter played so far, on its own clock.
  final _lanes = <List<LaneMoment>>[];
  late final _laneRecorder = LaneRecorder(_signals);

  /// The world at the start of chapter [chapter]: every signal as the
  /// chapters before it left it, with the page of the chapter before still
  /// on stage until the chapter turns its own page in. Restore it with
  /// [Signals.patchAll].
  Map<Signal, SignalData> worldAt(int chapter) {
    _playTo(chapter);
    return _worlds[chapter];
  }

  /// One [ScriptStep] per stage of chapter [chapter]: what is said, what
  /// moves, how long it animates and the time planned for it.
  List<ScriptStep> steps(int chapter) {
    _playTo(chapter + 1);
    return _steps[chapter];
  }

  /// The steps this play was forecast to have, by chapter, or null for a
  /// play made on its own.
  final List<List<ScriptStep>>? _forecast;

  /// The [steps] of chapter [chapter] when it has been played, and until
  /// then what they are expected to be for a play made by [withOverrides].
  /// It plays the chapter only when there is nothing to expect.
  List<ScriptStep> expectedSteps(int chapter) {
    final forecast = _forecast;
    if (forecast == null || chapter < _steps.length) return steps(chapter);
    return forecast[chapter];
  }

  /// How many chapters have been played.
  int get played => _steps.length;

  /// Whether every chapter has been played.
  bool get isPlayed => played == slides.length;

  /// The first [chapters] of this play, which have been [played], as a play
  /// that ends there: what is known of a talk while the rest still plays.
  Playthrough opening(int chapters) {
    RangeError.checkValueInInterval(chapters, 0, played, "chapters");
    return Playthrough._opening(this, chapters);
  }

  /// Plays the chapters that have not been played yet for as long as
  /// [goOn] says, which it asks every few frames, and returns whether all
  /// have been played. Call it again to go on where it stopped, so a deck
  /// can be played between the frames of an app that keeps moving.
  bool playAhead(bool Function() goOn) {
    _open();
    while (!isPlayed && goOn()) {
      _playSome(_framesPerSlice);
    }
    return isPlayed;
  }

  /// Whether chapter [chapter] is one that this play and [other] share, as
  /// [withOverrides] keeps it, so it shows the same in both.
  bool shares(int chapter, Playthrough other) =>
      chapter < _steps.length &&
      chapter < other._steps.length &&
      identical(_steps[chapter], other._steps[chapter]);

  /// How many stages chapter [chapter] has.
  int stageCount(int chapter) => steps(chapter).length;

  /// The key of [stage] of chapter [chapter] ([ScriptStep.key]), such as
  /// `Launch/liftoff`: the name a rehearsal keeps the stage's time under,
  /// which stays when slides move or are retitled. A [stage] past the last
  /// gives the last.
  String stageKey(int chapter, int stage) {
    final steps = this.steps(chapter);
    return steps[min(stage, steps.length - 1)].key!;
  }

  /// What the signals show once [stage] of chapter [chapter] came to its
  /// end ([Signals.still]), as [Animator.skipTo] leaves it when next was
  /// pressed on every stage before it as [pacing] says. A [stage] past the
  /// last gives the last. Restore it with [Signals.patchAll] to look at it;
  /// playing on from there takes the animation itself.
  ///
  /// It is kept from playing the deck through, so showing a stage costs no
  /// replay of its chapter.
  Map<Signal, SignalData> worldAtEndOf(int chapter, int stage) {
    _playTo(chapter + 1);
    final rests = _rests[chapter];
    return rests[min(stage, rests.length - 1)];
  }

  /// What the lanes of the talk's sound ([SoundLane]) hold over the whole
  /// talk, on its clock, in order. Each moment holds until the next, and a
  /// talk whose lanes stay empty has none. It plays the chapters that have not
  /// been played yet.
  late final List<LaneMoment> laneMoments = _laneMoments();

  List<LaneMoment> _laneMoments() {
    _playTo(slides.length);
    final moments = <LaneMoment>[];
    var frame = 0;
    for (final (chapter, lanes) in _lanes.indexed) {
      final start = frame.frames;
      while (moments.isNotEmpty && moments.last.at >= start) {
        moments.removeLast();
      }
      for (final moment in lanes) {
        final before = moments.lastOrNull ?? const LaneMoment(Duration.zero);
        final next = moment.movedBy(start);
        if (mapEquals(before.beds, next.beds) &&
            mapEquals(before.levels, next.levels)) {
          continue;
        }
        moments.add(next);
      }
      if (_steps[chapter].isNotEmpty) frame += _steps[chapter].last.endFrame;
    }
    return List.unmodifiable(moments);
  }

  /// The generator that makes the random choices of chapter [chapter], for
  /// whoever plays the chapter again from its start.
  static Random randomFor(int chapter) => Random(chapter);

  /// How many frames [playAhead] plays before it looks up.
  static const _framesPerSlice = 16;

  /// The chapter being played, between two slices of it.
  ({Iterator<void> frames, Random random})? _underway;

  /// Plays every chapter before [chapter] that has not been played yet.
  void _playTo(int chapter) {
    RangeError.checkValueInInterval(chapter, 0, slides.length, "chapter");
    _open();
    while (_worlds.length <= chapter) {
      _playSome(null);
    }
  }

  void _open() {
    if (_worlds.isNotEmpty) return;
    _signals.patchAll(_start);
    _worlds.add(_signals.clone());
    // The presentor the chapters play with starts on these signals, so it
    // is made here, where they hold the world it starts from.
    _presentor;
  }

  /// Plays the next chapter on by [frames], or to its end without them.
  void _playSome(int? frames) {
    final (frames: steps, :random) = _underway ??= _beginNext();
    var ended = false;
    try {
      withRandom(random, () {
        for (var frame = 0; frames == null || frame < frames; frame++) {
          if (steps.moveNext()) continue;
          ended = true;
          return;
        }
      });
    } on Object {
      _underway = null;
      rethrow;
    }
    if (ended) _underway = null;
  }

  /// The play whose chapters up to one this play takes over after the first
  /// chapter of its own ([PlaythroughEngine.trying]).
  ({Playthrough before, int chapter})? _rejoins;

  /// Takes the chapters between the one just played and the one that is tried
  /// from the play before, with what the played one left another way, wherever
  /// the chapters between left it alone.
  void _rejoin() {
    final rejoins = _rejoins;
    if (rejoins == null) return;
    _rejoins = null;
    final (:before, :chapter) = rejoins;
    final from = _steps.length;
    final was = before._worlds[from];
    final left = {
      for (final MapEntry(key: signal, value: data) in _worlds[from].entries)
        if (was[signal]?.value != data.value) signal: data,
    };
    for (var next = from; next < chapter; next++) {
      final world = before._worlds[next + 1];
      _steps.add(before._steps[next]);
      _rests.add(before._rests[next]);
      _lanes.add(before._lanes[next]);
      _worlds.add({
        ...world,
        for (final MapEntry(key: signal, value: data) in left.entries)
          if (world[signal]?.value == was[signal]?.value) signal: data,
      });
    }
    final start = Signals(overrides: before.overrides)
      ..patchAll(_worlds[chapter])
      ..giveKnobs(overrides);
    _worlds[chapter] = start.clone();
  }

  ({Iterator<void> frames, Random random}) _beginNext() {
    final index = _worlds.length - 1;
    _signals.patchAll(_worlds[index]);
    final animator = animatorFor(index);
    final rests = <Map<Signal, SignalData>>[];
    _laneRecorder.begin(_worlds[index], () => animator.talkTime);
    final frames = animator.playingThrough(
      animator.refIn(_presentor),
      onRest: () => rests.add(_signals.still()),
      onEnd: (steps) {
        _steps.add(steps);
        _rests.add(rests);
        _lanes.add(_laneRecorder.end());
        _worlds.add(_signals.clone());
        _rejoin();
      },
    );
    return (frames: frames.iterator, random: randomFor(index));
  }
}

/// The engine behind a play, for tools and tests that play a chapter by hand.
extension PlaythroughEngine on Playthrough {
  /// The play of [overrides] as chapter [chapter] shows them, for a slide that
  /// follows while a value is dragged: it plays the first chapter they change
  /// again and then goes on at [chapter], with what that left another way.
  /// What a chapter between the two makes of it shows only in the whole play
  /// ([withOverrides]). A play they do not change up to [chapter], such as when
  /// only widgets read the value, is at once there.
  Playthrough trying(Overrides overrides, {required int chapter}) {
    _playTo(chapter);
    return Playthrough._trying(this, overrides, chapter);
  }

  /// The animation of chapter [chapter]: its slide's script, which turns
  /// its page in first, on the frames of the talk from [startFrameOf].
  Animator animatorFor(
    int chapter, {
    Map<Signal, SignalData> Function()? start,
  }) => Animator(
    pages[chapter].script,
    page: pages[chapter],
    start: start,
    pacing: pacing,
    origin: () => startFrameOf(chapter),
  );
}
