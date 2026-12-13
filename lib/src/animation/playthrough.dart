import "dart:collection";
import "dart:math";

import "package:collection/collection.dart";
import "package:flutter/scheduler.dart";
import "package:presentor/presentor.dart";

/// A deck played through once from its first slide, the same way on every
/// run: the one script of the deck, with each slide as a chapter of it.
///
/// Every chapter plays on the world the chapter before it left behind, a
/// frame at a time, as if the presenter pressed next [hold] after every
/// stage came to rest. So a chapter starts from what the audience saw last, and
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
  /// The play of [slides], in which every [Knob] named in [knobs] has that
  /// value, every stage, beat and mark keyed in [timing] has that time, and
  /// the presenter presses next [hold] after every stage without a hold of
  /// its own came to rest. The first chapter starts from the world [start],
  /// by default one in which nothing has happened yet.
  ///
  /// Throws an [ArgumentError] when two of [slides] have the same
  /// [Slide.id], such as two slides of one class without an id of their
  /// own, since their stages, beats and marks would share their keys, and
  /// when a slide's id cannot be part of a key ([Animator.checkName]).
  Playthrough(
    this.slides, {
    Map<String, Object?> knobs = const {},
    Timing timing = Timing.none,
    Map<Signal, SignalData> start = const {},
    this.hold = Duration.zero,
  }) : _signals = Signals(knobs: knobs, timing: timing),
       _start = start {
    _checkIds(slides);
  }

  /// The play of [slides] with [knobs] and [timing] that everything
  /// showing them on their own shares, such as thumbnails, handout pages and
  /// test takes, so the deck is played through once rather than once per
  /// view.
  ///
  /// It starts from a world in which nothing has happened yet and presses
  /// next as soon as each stage without a hold came to rest. The same list
  /// of slides with equal knobs and timing gives the same play; it lasts as
  /// long as the list does, or until [forgetShared].
  factory Playthrough.shared(
    List<Slide> slides, {
    Map<String, Object?> knobs = const {},
    Timing timing = Timing.none,
  }) => (_shared[slides] ??= _bySettings()).putIfAbsent((
    knobs: knobs,
    timing: timing,
  ), () => Playthrough(slides, knobs: Map.unmodifiable(knobs), timing: timing));

  static Expando<Map<_Settings, Playthrough>> _shared = Expando();

  static void _checkIds(List<Slide> slides) {
    final first = <String, int>{};
    for (final (index, slide) in slides.indexed) {
      Animator.checkName(slide.id, "slide id");
      final earlier = first.putIfAbsent(slide.id, () => index);
      if (earlier == index) continue;
      final type = slide.runtimeType;
      final which = slides[earlier].runtimeType == type
          ? "are both $type"
          : "have the same id";
      throw ArgumentError(
        "Slides ${earlier + 1} and ${index + 1} of the deck $which, "
            'with the id "${slide.id}", so their stages, beats and marks would '
            "share their keys. Give one of them an id of its own, such as "
            '$type(id: "..."), an override of Slide.id, or slide.withId("...").',
        "slides",
      );
    }
  }

  static Map<_Settings, Playthrough> _bySettings() => LinkedHashMap(
    equals: (a, b) =>
        a.timing == b.timing &&
        const MapEquality<String, Object?>().equals(a.knobs, b.knobs),
    hashCode: (settings) => Object.hash(
      const MapEquality<String, Object?>().hash(settings.knobs),
      settings.timing,
    ),
  );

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

  final Map<Signal, SignalData> _start;

  /// How long the presenter talks past the moment each stage came to rest
  /// before pressing next ([Animator.hold]), by default not at all.
  ///
  /// Every [Presentor] of this play lands where a presenter who waits that
  /// long would be, so a look at a waiting stage [hold] after it came to
  /// rest shows the world the next stage starts from, with every clock and
  /// loop where it was, and a stage that waits for the world takes as long
  /// as it does after that wait.
  final Duration hold;

  /// The chapters, in the order they play.
  final List<Slide> slides;

  final Signals _signals;

  /// The values of the [Knob]s the deck plays with, by knob name.
  Map<String, Object?> get knobs => _signals.knobs;

  /// The times of the stages, beats and marks the deck plays with.
  Timing get timing => _signals.timing;

  /// The page of every slide, an actor that the slide's chapter turns in as
  /// its first move.
  late final List<SlidePage> pages = [
    for (final (index, slide) in slides.indexed) SlidePage(slide, index),
  ];

  /// The animation of chapter [chapter]: its slide's script, which turns
  /// its page in first.
  Animator animatorFor(
    int chapter, {
    Map<Signal, SignalData> Function()? start,
  }) => Animator(
    pages[chapter].script,
    page: pages[chapter],
    start: start,
    hold: hold,
  );

  late final Presentor _presentor = Presentor(
    signals: _signals,
    slides: slides,
    playthrough: this,
  );

  /// The world at the start of each chapter played so far, and after the
  /// last of them.
  final _worlds = <Map<Signal, SignalData>>[];
  final _steps = <List<ScriptStep>>[];

  /// The world at the end of each stage of each chapter played so far.
  final _rests = <List<Map<Signal, SignalData>>>[];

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

  /// How many stages chapter [chapter] has.
  int stageCount(int chapter) => steps(chapter).length;

  /// The world once [stage] of chapter [chapter] came to its end, as
  /// [Animator.skipTo] leaves it when next was pressed [hold] after every
  /// stage before it came to rest. A [stage] past the last gives the last.
  /// Restore it with [Signals.patchAll].
  ///
  /// It is kept from playing the deck through, so showing a stage costs no
  /// replay of its chapter.
  Map<Signal, SignalData> worldAtEndOf(int chapter, int stage) {
    _playTo(chapter + 1);
    final rests = _rests[chapter];
    return rests[min(stage, rests.length - 1)];
  }

  /// The generator that makes the random choices of chapter [chapter], for
  /// whoever plays the chapter again from its start.
  static Random randomFor(int chapter) => Random(chapter);

  /// Plays every chapter before [chapter] that has not been played yet.
  void _playTo(int chapter) {
    RangeError.checkValueInInterval(chapter, 0, slides.length, "chapter");
    if (_worlds.isEmpty) {
      _signals.patchAll(_start);
      _worlds.add(_signals.clone());
      // The presentor the chapters play with starts on these signals, so it
      // is made here, where they hold the world it starts from.
      _presentor;
    }
    while (_worlds.length <= chapter) {
      final index = _worlds.length - 1;
      _signals.patchAll(_worlds[index]);
      final animator = animatorFor(index);
      final ref = AnimationRef(
        signals: _signals,
        presentor: _presentor,
        animator: animator,
      );
      final rests = <Map<Signal, SignalData>>[];
      _steps.add(
        withRandom(
          randomFor(index),
          () => animator.playThrough(
            ref,
            onRest: () => rests.add(_signals.clone()),
          ),
        ),
      );
      _rests.add(rests);
      _worlds.add(_signals.clone());
    }
  }
}

/// What a shared play is played with.
typedef _Settings = ({Map<String, Object?> knobs, Timing timing});
