import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A slide template that shows a timeline: every one of the [milestones]
/// is a dot on a line, with when it happened, large and in a colour of its
/// own, and what happened.
///
/// On a wide page the line runs across, with the moments above it and the
/// words below; with many milestones or on a narrow page it runs down. The
/// line grows to each milestone as it comes in, following [reveal].
///
/// ```dart
/// MilestonesSlide(
///   id: "history",
///   title: "How the planet grew",
///   milestones: [
///     ("2019", "The first tile"),
///     ("2022", "A whole coast"),
///     ("2026", "Every sea"),
///   ],
/// );
/// ```
class MilestonesSlide extends Slide {
  /// Creates a timeline of [milestones] below [title].
  MilestonesSlide({
    required this.id,
    required this.title,
    required this.milestones,
    this.reveal = Reveal.staggered,
  });

  @override
  final String id;

  /// The heading of the slide.
  final String title;

  /// Every moment in order, as (when, what), such as
  /// `("2026", "Every sea")`.
  final List<(String when, String what)> milestones;

  /// How the parts enter: together, one after another, or one per click.
  final Reveal reveal;

  @override
  String get label => title;

  @override
  String get heading => title;

  /// The most milestones that stand side by side.
  static const _mostAcross = 6;

  /// The narrowest room a milestone needs to stand beside the others.
  static const _narrowest = 260.0;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final spacing = tokens.spacing;
    final paper = Theme.of(context).colorScheme.surface;
    final count = milestones.length;
    return SlideFrame.titled(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final room = constraints.biggest;
          final across =
              count <= _mostAcross && room.width / count >= _narrowest;
          final base = DefaultTextStyle.of(context).style;
          final dot = spacing.xl;
          final gap = spacing.md;
          final step = across
              ? Size(room.width / count, room.height)
              : Size(room.width, room.height / count);
          final moments = across
              ? Size(step.width - gap, room.height * 0.4 - dot / 2 - gap)
              : Size(room.width * 0.26, step.height - gap);
          final words = across
              ? Size(step.width - gap, room.height * 0.6 - dot / 2 - gap)
              : Size(
                  room.width - moments.width - dot - gap * 2,
                  moments.height,
                );
          final when = base
              .merge(tokens.heading)
              .fitting(
                [for (final (moment, _) in milestones) moment],
                moments,
                largest: 2.4,
              );
          final what = base
              .merge(tokens.body)
              .fitting(
                [for (final (_, text) in milestones) text],
                words,
                largest: 1.5,
              );
          return Flex(
            direction: across ? Axis.horizontal : Axis.vertical,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, (moment, text)) in milestones.indexed)
                Expanded(
                  child: _Milestone(
                    across: across,
                    properties: _stops[index],
                    color: tokens.shape(index),
                    moment: Text(
                      moment,
                      textAlign: across ? TextAlign.left : TextAlign.right,
                      style: when.copyWith(
                        color: tokens.readable(tokens.shape(index), on: paper),
                      ),
                    ),
                    words: Text(text, style: what),
                    moments: moments,
                    dot: dot,
                    gap: gap,
                    last: index == count - 1,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield* reveal.play(ref, [(Entrance.item, _stops)]);
  }

  late final _stops = TransitionProperties.hiddenList(
    milestones.length,
    label: "$id milestone",
  );
}

/// One stop of a [MilestonesSlide]: its stretch of the line, which grows
/// as the stop comes in, the dot, the moment and the words.
class _Milestone extends StatelessWidget {
  const _Milestone({
    required this.across,
    required this.properties,
    required this.color,
    required this.moment,
    required this.words,
    required this.moments,
    required this.dot,
    required this.gap,
    required this.last,
  });

  final bool across;
  final TransitionProperties properties;
  final Color color;
  final Widget moment;
  final Widget words;

  /// The room of the moment: above the line, or before it.
  final Size moments;
  final double dot;
  final double gap;
  final bool last;

  /// How thick the line is.
  static const _line = 6.0;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final before = (across ? moments.height : moments.width) + gap;
    final line = ConsumerBuilder(
      builder: (context, ref) {
        final grown = ref.watch(properties.opacity).clamp(0.0, 1.0);
        return Align(
          alignment: across ? Alignment.centerLeft : Alignment.topCenter,
          widthFactor: across ? grown : null,
          heightFactor: across ? null : grown,
          child: Container(
            decoration: BoxDecoration(
              color: tokens.ink.withValues(alpha: 0.14),
              borderRadius: BorderRadius.horizontal(
                right: last ? const Radius.circular(_line) : Radius.zero,
              ),
            ),
          ),
        );
      },
    );
    final mark = Container(
      width: dot,
      height: dot,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
    return Stack(
      children: [
        Positioned(
          left: across ? 0 : before + (dot - _line) / 2,
          top: across ? before + (dot - _line) / 2 : 0,
          width: across ? null : _line,
          height: across ? _line : null,
          right: across ? 0 : null,
          bottom: across ? null : 0,
          child: line,
        ),
        Positioned.fill(
          child: Transition(
            properties: properties,
            child: Flex(
              direction: across ? Axis.vertical : Axis.horizontal,
              crossAxisAlignment: across
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: across ? null : moments.width,
                  height: across ? moments.height : null,
                  child: Align(
                    alignment: across
                        ? Alignment.bottomLeft
                        : Alignment.centerRight,
                    child: moment,
                  ),
                ),
                SizedBox.square(dimension: gap),
                mark,
                SizedBox.square(dimension: gap),
                Expanded(
                  child: Align(
                    alignment: across
                        ? Alignment.topLeft
                        : Alignment.centerLeft,
                    child: Padding(
                      padding: EdgeInsets.only(right: across ? gap : 0),
                      child: words,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
