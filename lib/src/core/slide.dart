import "package:flutter/widgets.dart";
import "package:presentor/script.dart";
import "package:presentor/src/animation/animator.dart";
import "package:presentor/src/world/turn.dart";
import "package:presentor_timing/presentor_timing.dart";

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
  /// Creates a slide. Every slide names its [id].
  const Slide();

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

  /// The question this slide asks the players of the deck ([Deck.players]),
  /// or `null` for a slide that takes no answers.
  ///
  /// While a slide with a question is shown, the digit keys mark which
  /// players answered it right, and the deck's scores count its
  /// [Question.points] for each of them ([Scores]). Typing a slide number
  /// to jump to it is off on such a slide. A slide class asks one in a
  /// getter, `@override Question get question => const Question();`, and
  /// any slide, such as a template, asks one with [withQuestion].
  Question? get question => null;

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

  /// This slide asking [question]: it draws, turns and plays as this slide
  /// does, under the same [id], and takes the players' answers ([question]).
  Slide withQuestion(Question question) => _SlideWithQuestion(this, question);
}

/// A question a slide asks the players of a deck, worth [points] to each
/// player who answers it right. See [Slide.question].
@immutable
class Question {
  /// Creates a question worth [points], one by default.
  const Question({this.points = 1, this.accepting})
    : assert(points > 0, "a question must be worth at least one point");

  /// What a right answer adds to a player's total.
  final int points;

  /// When the presenter can mark or correct an answer. While this returns
  /// false the buttons are hidden and digit keys do nothing. By default
  /// the presenter can mark throughout the slide.
  final ScriptCondition? accepting;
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
  Question? get question => _slide.question;
}

/// A slide that plays [_slide] under another [id]. Made by [Slide.withId].
class _SlideWithId extends _SlideOf {
  _SlideWithId(super._slide, this.id);

  @override
  final String id;

  @override
  Slide withId(String id) => _slide.withId(id);
}

/// A slide that plays [_slide] asking [question]. Made by
/// [Slide.withQuestion].
class _SlideWithQuestion extends _SlideOf {
  _SlideWithQuestion(super._slide, this.question);

  @override
  final Question question;
}
