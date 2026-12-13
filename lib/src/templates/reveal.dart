import "dart:math" as math;

import "package:presentor/presentor.dart";

/// Elements of a slide template that arrive on the same [Entrance]: what
/// they are, and which elements they are, in reading order.
typedef RevealGroup = (Entrance entrance, List<TransitionProperties> elements);

/// How a slide template brings in its elements.
enum Reveal {
  /// Every group arrives at the same time.
  together,

  /// Every group arrives once the one before looks there, without input;
  /// the elements of a group arrive [Entrance.apart] after each other.
  staggered,

  /// The first element arrives with the slide and every next one waits for
  /// a click.
  perClick;

  /// Plays [groups] in order according to this reveal, after the deck's
  /// title when the slide has a heading: what arrives with the slide
  /// follows once the title reads, and the title settles once that has
  /// landed ([RunningHeading.play]).
  ///
  /// ```dart
  /// yield* Reveal.staggered.play(ref, [
  ///   (Entrance.item, bullets),
  /// ]);
  /// ```
  ///
  /// It plays as stage blocks ([StageExtension.stage]) of the slide's
  /// script: one stage named [name], or with [Reveal.perClick] one stage per
  /// element, named [name] and its number from 1, such as `reveal_2`.
  Iterable<Performer> play(
    AnimationRef ref,
    List<RevealGroup> groups, {
    String name = "reveal",
  }) sync* {
    final steps = switch (this) {
      Reveal.together => [
        _Together([
          for (final (entrance, elements) in groups) elements.enter(entrance),
        ]),
      ],
      Reveal.staggered => [
        [
          for (final (entrance, elements) in groups) elements.enter(entrance),
        ].inTurn(),
      ],
      Reveal.perClick => [
        for (final (entrance, elements) in groups)
          for (final element in elements) [element].enter(entrance),
      ],
    };
    final stages = switch (steps) {
      [] => [runningHeading.play()],
      [final first, ...final rest] => [runningHeading.play(first), ...rest],
    };
    for (final (index, stage) in stages.indexed) {
      final stageName = this == Reveal.perClick ? "${name}_${index + 1}" : name;
      yield* ref.stage(stageName, (ref) => ref(stage));
    }
  }
}

/// Groups that all start at once and look there once the last of them
/// does.
class _Together extends ArrivingChoreographer {
  const _Together(this.parts);

  final List<ArrivingChoreographer> parts;

  @override
  Duration arrival(AnimationRef ref) => parts.fold(
    Duration.zero,
    (latest, part) => Duration(
      microseconds: math.max(
        latest.inMicroseconds,
        part.arrival(ref).inMicroseconds,
      ),
    ),
  );

  @override
  Performer generate(AnimationRef ref) => parts.all().generate(ref);
}
