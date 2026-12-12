import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// How an element arrives on a slide: from how far below, from how much
/// smaller, on which spring, for how long and how far apart from the next
/// one of its group.
///
/// A slide says what an element is ([item], [card], [pop], [block] or
/// [frame]) and the entrance says how that moves. How much it moves also
/// follows from the element itself, worked out when it is laid out:
///
/// - **Size.** Bigger things move less, like a heavier weight. An element
///   grows in from [reach] pixels short on every side of a [pop], so a
///   chip starts at about 60% of its size and a 1400 pixel block at 97%.
///   Its spring swings past the end by [lively] at 100 pixels and less the
///   larger it is (with the square root of its longest side), so a chip
///   swings about 12% past, a card 7% and a large block 4%.
/// - **Focus.** What the viewer should look at may move more than what
///   only frames it. The presets for content in focus ([item], [card],
///   [pop]) travel further than the calm ones for a container or a large
///   block ([frame], [block]).
///
/// Nothing measured is stored: a script only moves the symbolic [Arrival]
/// of every element, from 0 to 1 in time, and the element applies the
/// spring and the travel for the size it has in each frame.
///
/// Opacity never springs: an element fades in over [fade] (or its whole
/// entrance when that is shorter) and never past full opacity.
///
/// ```dart
/// yield* ref(cards.enter(Entrance.card));
/// yield* ref(heading.enter(Entrance.block));
/// ```
@immutable
class Entrance {
  /// An entrance of [duration] that comes [rise] pixels from below and
  /// [reach] pixels short on every side, with a group [apart] in time.
  const Entrance({
    required this.duration,
    this.rise = 0,
    this.reach = 0,
    this.spread = 0,
    this.anchor = 0,
    this.pull = 0,
    this.apart = Duration.zero,
  });

  /// An item of a list (a bullet, a row): it rises 32 pixels from below,
  /// and in a group the items start spread 40% further apart from the
  /// first one, so the further an item stands the further it travels and,
  /// with [pull], the more it swings.
  static const item = Entrance(
    duration: Duration(milliseconds: 750),
    rise: 32,
    spread: 0.4,
    pull: 0.03,
    apart: Duration(milliseconds: 90),
  );

  /// A card that is itself the content, in a row of cards: in a group the
  /// cards fan out from the middle of the group while they grow in. Cards
  /// may cross each other on the way.
  static const card = Entrance(
    duration: Duration(milliseconds: 700),
    reach: 68,
    spread: -1,
    anchor: 0.5,
    apart: Duration(milliseconds: 50),
  );

  /// A small element in focus (a chip, an icon, an inline bullet) that
  /// grows in where it stands. On a large element the same pop is calm,
  /// since it starts barely smaller and swings less.
  static const pop = Entrance(
    duration: Duration(milliseconds: 450),
    reach: 68,
    apart: Duration(milliseconds: 70),
  );

  /// A large block in focus (a heading block, a large card): it rises 56
  /// pixels and settles softly.
  static const block = Entrance(
    duration: Duration(milliseconds: 750),
    rise: 56,
    reach: 22,
  );

  /// A container whose content is the focus (a panel that holds a list or
  /// chips): it rises a little and lands softly, so it frames the content
  /// that arrives in it after it.
  static const frame = Entrance(
    duration: Duration(milliseconds: 600),
    rise: 36,
    reach: 26,
    apart: Duration(milliseconds: 100),
  );

  /// How long an element takes to fade in, when its entrance is longer.
  static const fade = Duration(milliseconds: 280);

  /// How far the spring of an element of 100 pixels swings past the end,
  /// as a share of the move.
  static const lively = 0.17;

  /// The longest side below which an element moves as one of this size, so
  /// a tiny icon does not shoot in from nothing.
  static const smallest = 100.0;

  /// The most any element swings past the end, however long its group.
  static const wildest = 0.5;

  /// The spring of a small change of size, such as a spotlight bringing an
  /// element forward.
  static const bump = Spring(overshoot: 0.12);

  /// How long the element takes to arrive: the time until its spring looks
  /// at rest (see [Spring]).
  final Duration duration;

  /// How far below its place the element starts, in pixels.
  final double rise;

  /// How many pixels short on every side the element starts: an element
  /// with a longest side of `s` starts at a scale of `s / (s + 2 * reach)`.
  final double reach;

  /// Where the elements of a group start, as a share of their distance
  /// from the [anchor] of the group along their layout: 0 at their place,
  /// 0.4 spread 40% further out, -1 all at the anchor.
  ///
  /// Only a place that knows the group ([ListSpot]) spreads it; a lone
  /// [Transition] arrives at its place.
  final double spread;

  /// The point of a group that [spread] counts from: 0 at the first
  /// element of the group, 0.5 halfway between the first and the last.
  final double anchor;

  /// How much more every next element of a group swings past the end.
  final double pull;

  /// The time between the starts of two elements of a group.
  final Duration apart;

  /// This entrance taking [duration] instead.
  Entrance over(Duration duration) => Entrance(
    duration: duration,
    rise: rise,
    reach: reach,
    spread: spread,
    anchor: anchor,
    pull: pull,
    apart: apart,
  );

  /// How long after its start a group of [count] elements looks there:
  /// once its last element has played [Spring.there] of its duration. An
  /// empty group is there at once.
  Duration arrival(int count) {
    if (count == 0) return Duration.zero;
    return apart * (count - 1) + duration * Spring.there;
  }

  /// The spring element [index] of a group moves on, with a longest side of
  /// [size].
  Spring springFor(Size size, int index) => Spring(
    overshoot: math.min(
      lively * math.sqrt(smallest / _extent(size)) + pull * index,
      wildest,
    ),
  );

  /// The scale an element of [size] starts at.
  double startScale(Size size) {
    final extent = _extent(size);
    return extent / (extent + 2 * reach);
  }

  static double _extent(Size size) => math.max(size.longestSide, smallest);

  @override
  bool operator ==(Object other) =>
      other is Entrance &&
      other.duration == duration &&
      other.rise == rise &&
      other.reach == reach &&
      other.spread == spread &&
      other.anchor == anchor &&
      other.pull == pull &&
      other.apart == apart;

  @override
  int get hashCode =>
      Object.hash(duration, rise, reach, spread, anchor, pull, apart);

  @override
  String toString() =>
      "Entrance(${duration.inMilliseconds} ms, rise: $rise, reach: $reach, "
      "spread: $spread, anchor: $anchor, pull: $pull, "
      "apart: ${apart.inMilliseconds} ms)";
}

/// Where an element is on its way in: how far its [entrance] has played,
/// as a share of time, and its place in its group.
///
/// This is symbolic: it holds no pixels. [Transition] and the [World] turn
/// it into a transform for the size the element has in each frame,
/// so a jump, a step back or a still shows what playing to it shows.
@immutable
class Arrival {
  /// Element [index] of a group whose first and last elements stand in
  /// slots [first] and [last] of their layout, [progress] of the way
  /// through [entrance] in time.
  const Arrival(
    this.entrance, {
    required this.progress,
    this.index = 0,
    this.first = 0,
    this.last = 0,
  });

  /// An element at its place.
  static const rest = Arrival(_still, progress: 1);

  static const _still = Entrance(duration: Duration.zero);

  /// How the element arrives.
  final Entrance entrance;

  /// The share of [Entrance.duration] that has played, from 0 to 1. It
  /// grows evenly with time; the spring is applied at layout.
  final double progress;

  /// The element's position in its group, which [Entrance.pull] counts.
  final int index;

  /// The layout slot of the first element of the group.
  final int first;

  /// The layout slot of the last element of the group.
  final int last;

  /// This arrival [progress] of the way through.
  Arrival at(double progress) => Arrival(
    entrance,
    progress: progress,
    index: index,
    first: first,
    last: last,
  );

  /// The share of the move an element of [size] still has to go: 1 at the
  /// start, 0 at its place, and below 0 while it swings past.
  double away(Size size) =>
      1 - entrance.springFor(size, index).transform(progress);

  /// The transform that draws an element of [size] where it is on its way:
  /// [Entrance.rise] below its place and [Entrance.startScale] around its
  /// center at the start, both going [away] on the same spring.
  Matrix4 transformFor(Size size) {
    final away = this.away(size);
    final scale = 1 - (1 - entrance.startScale(size)) * away;
    final center = size.center(Offset.zero);
    return Matrix4.translationValues(
        center.dx,
        center.dy + entrance.rise * away,
        0,
      )
      ..scaleByDouble(scale, scale, 1, 1)
      ..translateByDouble(-center.dx, -center.dy, 0, 1);
  }

  @override
  bool operator ==(Object other) =>
      other is Arrival &&
      other.entrance == entrance &&
      other.progress == progress &&
      other.index == index &&
      other.first == first &&
      other.last == last;

  @override
  int get hashCode => Object.hash(entrance, progress, index, first, last);

  @override
  String toString() =>
      "Arrival(${progress.toStringAsFixed(3)}, index: $index, "
      "slots $first to $last, $entrance)";
}

/// Moves an [Arrival] from [begin] to [end] by its progress alone; the
/// entrance and the place in the group are those of [end].
class ArrivalTween extends Tween<Arrival> {
  /// Creates a tween from [begin] to [end].
  ArrivalTween(Arrival begin, Arrival end) : super(begin: begin, end: end);

  @override
  Arrival lerp(double t) =>
      end!.at(begin!.progress + (end!.progress - begin!.progress) * t);
}

/// A choreographer whose elements look there before it ends, so the next
/// part of an [InTurnExtension.inTurn] can start then.
abstract class ArrivingChoreographer extends Choreographer {
  /// Creates an arriving choreographer.
  const ArrivingChoreographer();

  /// How long after its start every element of it looks there, as the
  /// script stands at [ref] when it starts.
  Duration arrival(AnimationRef ref);
}

/// Lets any choreographer take part in an [InTurnExtension.inTurn].
extension ArrivesAfterExtension on Choreographer {
  /// This choreography, which looks there [after] its start, so it can
  /// take part in an [InTurnExtension.inTurn]: a text that is typed, a
  /// mark that sweeps or a value that moves.
  ///
  /// ```dart
  /// yield* ref([
  ///   [card].enter(Entrance.frame),
  ///   field.type(address, 800.ms).arrivesAfter(600.ms),
  ///   [chip].enter(Entrance.pop),
  /// ].inTurn());
  /// ```
  ArrivingChoreographer arrivesAfter(Duration after) =>
      _ArrivesAfter(this, after);
}

class _ArrivesAfter extends ArrivingChoreographer {
  const _ArrivesAfter(this.choreographer, this.after);

  final Choreographer choreographer;
  final Duration after;

  @override
  Duration arrival(AnimationRef ref) => after;

  @override
  Performer generate(AnimationRef ref) => choreographer.generate(ref);
}

/// Plays [entrance] for [transitions], [Entrance.apart] after each other.
///
/// Every element is set to [toScale] at once (its own transform, apart
/// from the entrance) and fades in to [toOpacity]. [slots] are the places
/// of the elements in their layout, in the same order, which a layout that
/// knows the group uses to spread it ([Entrance.spread]).
class EntranceChoreographer extends ArrivingChoreographer {
  /// Creates an entrance of [transitions] standing in [slots].
  const EntranceChoreographer({
    required this.entrance,
    required this.transitions,
    required this.slots,
    this.toScale = 1,
    this.toOpacity = 1,
  }) : assert(
         transitions.length == slots.length,
         "Every entering transition needs its slot",
       );

  /// How the elements arrive.
  final Entrance entrance;

  /// The elements that enter, in the order they start.
  final List<TransitionProperties> transitions;

  /// The place of each element in its layout, in the same order as [transitions].
  final List<int> slots;

  /// The scale every element is set to at once.
  final double toScale;

  /// The opacity every element fades in to.
  final double toOpacity;

  @override
  Duration arrival(AnimationRef ref) => entrance.arrival(transitions.length);

  @override
  Performer generate(AnimationRef ref) {
    if (transitions.isEmpty) return const EmptyPerformer();
    final fade = entrance.duration < Entrance.fade
        ? entrance.duration
        : Entrance.fade;
    final first = slots.reduce(math.min);
    final last = slots.reduce(math.max);
    final start = [
      for (var index = 0; index < transitions.length; index++)
        Arrival(entrance, progress: 0, index: index, first: first, last: last),
    ];
    return SimultaneousPerformerFactory(
      animatorTime: ref.animator.animatorTime,
      performers: [
        for (final (index, transition) in transitions.indexed) ...[
          transition.arrival.set(start[index]).generate(ref),
          transition.transform.scale(toScale, Duration.zero).generate(ref),
        ],
        ref.stagger([
          for (final (index, transition) in transitions.indexed)
            [
              transition.opacity(
                toOpacity,
                fade,
                from: 0,
                curve: Curves.easeOut,
              ),
              transition.arrival(
                start[index].at(1),
                entrance.duration,
                from: start[index],
                curve: Curves.linear,
                builder: ArrivalTween.new,
              ),
            ].all(),
        ], stagger: entrance.apart),
      ],
    );
  }
}

/// Lets a list of elements enter together with one [Entrance].
extension EnterExtension on List<TransitionProperties> {
  /// Plays [entrance] for these transitions, in this order.
  ///
  /// ```dart
  /// yield* ref(chips.enter(Entrance.pop));
  /// ```
  EntranceChoreographer enter(Entrance entrance) => EntranceChoreographer(
    entrance: entrance,
    transitions: this,
    slots: [for (var slot = 0; slot < length; slot++) slot],
  );
}

/// Plays groups of elements one after another, each as the one before arrives.
extension InTurnExtension on Iterable<ArrivingChoreographer> {
  /// Plays these groups one after another, each once the one before looks
  /// there ([ArrivingChoreographer.arrival]), so the motion leads the eye
  /// from one group to the next with little overlap and no written waits.
  ///
  /// The script continues once the last group has ended.
  ///
  /// ```dart
  /// yield* ref([
  ///   title.enter(Entrance.block),
  ///   panels.enter(Entrance.frame),
  ///   chips.enter(Entrance.pop),
  /// ].inTurn());
  /// ```
  InTurnChoreographer inTurn() => InTurnChoreographer(parts: toList());
}

/// See [InTurnExtension.inTurn].
///
/// It looks there once its last part does, so a whole turn can be one part
/// of another.
class InTurnChoreographer extends ArrivingChoreographer {
  /// Creates a turn of [parts].
  const InTurnChoreographer({required this.parts});

  /// The groups, in the order they play.
  final List<ArrivingChoreographer> parts;

  @override
  Duration arrival(AnimationRef ref) =>
      parts.fold(Duration.zero, (total, part) => total + part.arrival(ref));

  @override
  Performer generate(AnimationRef ref) {
    if (parts.isEmpty) return const EmptyPerformer();
    final [first, ...rest] = parts;
    final beat = first.arrival(ref);
    return SimultaneousPerformerFactory(
      animatorTime: ref.animator.animatorTime,
      performers: [
        first.generate(ref),
        if (rest.isNotEmpty)
          InTurnChoreographer(parts: rest).delayed(beat).generate(ref),
      ],
    );
  }
}
