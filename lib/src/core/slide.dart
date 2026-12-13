import "package:flutter/widgets.dart";
import "package:presentor/src/animation/animator.dart";
import "package:presentor/src/world/turn.dart";

/// A chapter of a deck's script: what its [animation] says and moves, step
/// by step, in the one world of the deck.
///
/// What a slide shows is actors. Its script lets them enter, moves them and
/// lets them leave, and they stay on stage into the next slide until a
/// script makes them leave. Every slide has a page, an actor that fills the
/// world with the slide's background and what the slide draws in [build].
/// Turning to that page is the slide's first move, declared by [turn]; the
/// [animation] plays once the page has turned in.
abstract class Slide {
  /// Creates a slide, named [id] in the keys of its stages, beats and
  /// marks, or by its class name without one.
  const Slide({String? id}) : _id = id;

  final String? _id;

  /// What this slide draws on its own page, or null for an empty page under
  /// the actors on stage.
  Widget? build(BuildContext context) => null;

  /// The script of this slide: yields what to say, move and wait for, stage by stage.
  Iterable<Performer> animation(AnimationRef ref);

  /// How this slide's page turns in over the page before it, and what plays
  /// beside it, before [animation] starts: at once, by default.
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
  /// with, such as `Launch` in `Launch/liftoff/climb` ([Overrides]).
  ///
  /// It is the id the slide was made with, or else the name of the slide's
  /// class, so renaming the class changes every key of the slide and drops
  /// the times recorded for them, and so does a build that obfuscates class
  /// names. Give the slide an id, or override this getter, to keep the keys
  /// through a rename.
  ///
  /// Every slide of a deck needs an id of its own: a deck with two slides
  /// of one class, such as two [BulletPointSlide]s, gives at least one of
  /// them an id (`BulletPointSlide(id: "goals", ...)`), or its [Playthrough]
  /// throws an [ArgumentError].
  String get id => _id ?? "$runtimeType";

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

  /// This slide under [id]: it draws, turns and plays as this slide does,
  /// but the keys of its stages, beats and marks start with [id].
  ///
  /// Use it to play one slide twice in a deck, or to join decks whose
  /// slides share ids, such as two decks that each open with the same
  /// title slide.
  ///
  /// Throws an [ArgumentError] when [id] cannot be part of a key
  /// ([Animator.checkName]).
  Slide withId(String id) =>
      _SlideWithId(this, Animator.checkName(id, "slide id"));
}

/// A slide that plays [_slide] under another [id]. Made by [Slide.withId].
class _SlideWithId extends Slide {
  _SlideWithId(this._slide, String id) : super(id: id);

  final Slide _slide;

  @override
  Widget? build(BuildContext context) => _slide.build(context);

  @override
  Iterable<Performer> animation(AnimationRef ref) => _slide.animation(ref);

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
  Slide withId(String id) => _slide.withId(id);
}
