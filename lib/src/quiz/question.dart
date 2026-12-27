import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

const _questionKey = #presentorQuizQuestion;

/// A question worth [points] for every accepted answer.
@immutable
class Question {
  /// Creates a scored question with an optional landing script.
  const Question({this.points = 1, this.accepting, this.landing = nothing})
    : assert(points > 0, "a question must be worth at least one point");

  /// The value of an accepted answer.
  final int points;

  /// Whether this question currently accepts awards and corrections.
  final ScriptCondition? accepting;

  /// Plays as an accepted award's celebration lands.
  final Script landing;
}

/// Associates a question with a slide through the metadata mechanism.
mixin QuestionSlide on Slide {
  /// The question asked by this slide.
  Question? get question;

  @override
  Object? information(Object key) =>
      key == _questionKey ? question : super.information(key);
}

/// Quiz metadata on a slide.
extension QuizSlideInformation on Slide {
  /// The question associated with this slide, if any.
  Question? get question => information(_questionKey) as Question?;

  /// This slide with [question] attached.
  Slide withQuestion(Question question) => _QuestionSlide(this, question);
}

class _QuestionSlide extends Slide with QuestionSlide {
  const _QuestionSlide(this.slide, this.question);

  final Slide slide;

  @override
  final Question question;

  @override
  Object? information(Object key) =>
      key == _questionKey ? question : slide.information(key);

  @override
  String get id => slide.id;

  @override
  Widget? build(BuildContext context) => slide.build(context);

  @override
  Iterable<Script> script(AnimationRef ref) => slide.script(ref);

  @override
  Turn turn(AnimationRef ref) => slide.turn(ref);

  @override
  bool get hasFooter => slide.hasFooter;

  @override
  String? get label => slide.label;

  @override
  String? get heading => slide.heading;

  @override
  bool get movesWhileWaiting => slide.movesWhileWaiting;

  @override
  ReviewAdvance? get reviewAdvance => slide.reviewAdvance;
}
