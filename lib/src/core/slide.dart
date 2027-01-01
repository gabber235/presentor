import "package:flutter/widgets.dart";
import "package:presentor/script.dart";
import "package:presentor/src/animation/animator.dart";
import "package:presentor/src/knobs/studio_control.dart";
import "package:presentor/src/world/turn.dart";
import "package:presentor_timing/presentor_timing.dart";

/// How advancing back to a parked stage affects the performance.
/// Explicitly returning to live always resumes the saved moment.
enum ReviewAdvance {
  /// Continue from the instant the presenter left.
  resume,

  /// Start the stage again with fresh cues.
  replay,
}

/// A chapter of a deck's script: what its [script] says and moves, step
/// by step, in the one world of the deck.
///
/// What a slide shows is actors. Its script lets them enter, moves them and
/// lets them leave, and they stay on stage into the next slide until a
/// script makes them leave. Every slide has a page, an actor that fills the
/// world with the slide's background and what the slide draws in [build].
/// Turning to that page is the slide's first move, declared by [turn]; the
/// [script] plays once the page has turned in.
abstract class Slide {
  /// Creates a slide. Every slide names its [id].
  const Slide();

  /// What this slide draws on its own page, or null for an empty page under
  /// the actors on stage.
  Widget? build(BuildContext context) => null;

  /// The script of this slide: yields what to say, move and wait for, stage by stage.
  Iterable<Script> script(AnimationRef ref);

  /// How this slide's page turns in over the page before it, and what plays
  /// beside it, before [script] starts: at once, by default.
  ///
  /// ```dart
  /// @override
  /// Turn turn(AnimationRef ref) => const Turn.slide();
  /// ```
  Turn turn(AnimationRef ref) => const Turn.cut();

  /// Whether the deck footer, with the deck title and the slide number,
  /// is drawn over the bottom margin of this slide. Slides that fill the
  /// whole canvas, such as a title slide, turn it off.
  bool get hasFooter => true;

  /// A short name for this slide, for lists of slides such as the slide
  /// strip of the presenter view, or `null` when it has none.
  String? get label => null;

  /// The name every key of this slide's stages, beats and marks starts
  /// with, such as `Launch` in `Launch/liftoff/climb` ([Overrides]), and
  /// the name of its golden images and rehearsal times.
  ///
  /// Every slide declares it, and the analyzer reports a slide class that
  /// does not. A slide class shown once names it in a getter, such as
  /// `@override String get id => "Launch";`, and a template takes it as
  /// an argument, such as `BulletPointSlide(id: "goals", ...)`. It is never
  /// derived from the class name, which a rename or a web release build
  /// changes.
  ///
  /// Every slide of a deck needs an id of its own, which [ScriptKey.check]
  /// accepts, or its [Playthrough] throws an [ArgumentError]. Play one
  /// slide twice under another id with [withId].
  String get id;

  /// The heading this slide shows in the deck's heading row
  /// ([SlideFrame.titled]), or null for a slide without one.
  ///
  /// The deck has one running heading ([RunningHeading]): as the page turns
  /// to this slide it retypes into this heading, types it in once the page
  /// is there when no heading showed, or erases and leaves when this is null.
  String? get heading => null;

  /// Whether this slide keeps moving on purpose while it waits for the
  /// presenter, such as a loop that plays on between clicks. A slide that
  /// does not rests once its step has played, so a waiting presentation
  /// draws nothing; the launcher's cost tests hold every other slide to
  /// that.
  bool get movesWhileWaiting => false;

  /// Overrides [Deck.reviewAdvance] for this slide, for example to replay
  /// a recording in a deck that otherwise resumes.
  ReviewAdvance? get reviewAdvance => null;

  /// What the presenter can change of this slide in Studio, in the order
  /// Studio shows it: how it looks and moves, and the data of this moment
  /// of the talk, such as who got points here. A [Knob] brings its own
  /// control, and a [StudioPanel] is one of the talk's own.
  ///
  /// ```dart
  /// @override
  /// List<StudioControl> get controls => [_label, _pour, _sunPanel];
  /// ```
  ///
  /// A knob several slides read can be listed by each of them, and one of
  /// the whole talk belongs in [Deck.controls].
  List<StudioControl> get controls => const [];

  /// Metadata a presentation extension associates with this slide.
  Object? information(Object key) => null;

  /// This slide under [id]: it draws, turns and plays as this slide does,
  /// but the keys of its stages, beats and marks start with [id].
  ///
  /// Use it to play one slide twice in a deck, or to join decks whose
  /// slides share ids, such as two decks that each open with the same
  /// title slide.
  ///
  /// Throws an [ArgumentError] when [id] cannot be part of a key
  /// ([ScriptKey.check]).
  Slide withId(String id) =>
      _SlideWithId(this, ScriptKey.check(id, "slide id"));
}

/// A slide that draws, turns and plays as [_slide] does, for slides made
/// from another one, such as by [Slide.withId].
abstract class _SlideOf extends Slide {
  _SlideOf(this._slide);

  final Slide _slide;

  @override
  String get id => _slide.id;

  @override
  Widget? build(BuildContext context) => _slide.build(context);

  @override
  Iterable<Script> script(AnimationRef ref) => _slide.script(ref);

  @override
  Turn turn(AnimationRef ref) => _slide.turn(ref);

  @override
  bool get hasFooter => _slide.hasFooter;

  @override
  String? get label => _slide.label;

  @override
  String? get heading => _slide.heading;

  @override
  bool get movesWhileWaiting => _slide.movesWhileWaiting;

  @override
  ReviewAdvance? get reviewAdvance => _slide.reviewAdvance;

  @override
  List<StudioControl> get controls => _slide.controls;

  @override
  Object? information(Object key) => _slide.information(key);
}

/// A slide that plays [_slide] under another [id]. Made by [Slide.withId].
class _SlideWithId extends _SlideOf {
  _SlideWithId(super._slide, this.id);

  @override
  final String id;

  @override
  Slide withId(String id) => _slide.withId(id);
}
