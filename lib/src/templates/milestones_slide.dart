import "dart:math" as math;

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

  /// The most a moment is enlarged: a year reads as the figure of its stop.
  static const _largestMoment = 5.0;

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
          final base = DefaultTextStyle.of(context).style;
          final body = base.merge(tokens.body);
          final gap = spacing.md;
          final wide = _Track.across(room, count, gap: gap);
          final fits = count <= _mostAcross && room.width / count >= _narrowest;
          final track = fits && _readsAcross(wide, body, tokens)
              ? wide
              : _Track.down(room, count, gap: gap);
          final across = track.across;
          final when = base
              .merge(tokens.heading)
              .fitting(
                [for (final (moment, _) in milestones) moment],
                track.moments,
                largest: _largestMoment,
              );
          final what = body.fitting(
            [for (final (_, text) in milestones) text],
            track.words,
            largest: tokens.largestUnderHeading(body),
          );
          final moments = across
              ? Size(
                  track.moments.width,
                  _middle(
                    room.height - track.mark - gap * 2,
                    above: when.tallest([
                      for (final (moment, _) in milestones) moment,
                    ], track.moments.width),
                    below: what.tallest([
                      for (final (_, text) in milestones) text,
                    ], track.words.width),
                  ),
                )
              : track.moments;
          return Flex(
            direction: across ? Axis.horizontal : Axis.vertical,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, (moment, text)) in milestones.indexed)
                Expanded(
                  child: _Milestone(
                    across: across,
                    properties: _stops[index],
                    mark: TileMark(
                      "$title $index",
                      size: track.mark,
                      color: tokens.shape(index),
                    ),
                    moment: Text(
                      moment,
                      textAlign: across ? TextAlign.left : TextAlign.right,
                      style: when.copyWith(
                        color: tokens.readable(tokens.shape(index), on: paper),
                      ),
                    ),
                    words: Text(text, style: what),
                    moments: moments,
                    dot: track.mark,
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

  /// How much of [room] stands above a line that has [above] over it and
  /// [below] under it, so the two together stand in the middle.
  double _middle(double room, {required double above, required double below}) =>
      above + math.max(0, room - above - below) / 2;

  /// Whether the words read well side by side on [track]: at the size
  /// they get there, none takes more than two lines.
  bool _readsAcross(_Track track, TextStyle style, SlideTheme tokens) {
    final fitted = style.fitting(
      [for (final (_, text) in milestones) text],
      track.words,
      largest: tokens.largestUnderHeading(style),
    );
    return milestones.every((milestone) {
      final painter = TextPainter(
        text: TextSpan(text: milestone.$2, style: fitted),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: track.words.width);
      final lines = painter.computeLineMetrics().length;
      painter.dispose();
      return lines <= 2;
    });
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

/// The room of the moments and the words of a [MilestonesSlide] whose
/// line runs across or down.
class _Track {
  /// The line runs across [room], with the moments above it.
  factory _Track.across(Size room, int count, {required double gap}) {
    final mark = math.min(room.width / count * 0.36, room.height * 0.26);
    return _Track._(
      across: true,
      mark: mark,
      moments: Size(
        room.width / count - gap,
        room.height * 0.44 - mark / 2 - gap,
      ),
      words: Size(
        room.width / count - gap,
        room.height * 0.56 - mark / 2 - gap,
      ),
    );
  }

  /// The line runs down [room], with the moments before it.
  factory _Track.down(Size room, int count, {required double gap}) {
    final mark = math.min(room.height / count * 0.62, room.width * 0.08);
    return _Track._(
      across: false,
      mark: mark,
      moments: Size(room.width * 0.26, room.height / count - gap),
      words: Size(
        room.width * 0.74 - mark - gap * 2,
        room.height / count - gap,
      ),
    );
  }

  const _Track._({
    required this.across,
    required this.mark,
    required this.moments,
    required this.words,
  });

  final bool across;

  /// How large the tile of each stop is.
  final double mark;
  final Size moments;
  final Size words;
}

/// One stop of a [MilestonesSlide]: its stretch of the line, which grows
/// as the stop comes in, the dot, the moment and the words.
class _Milestone extends StatelessWidget {
  const _Milestone({
    required this.across,
    required this.properties,
    required this.mark,
    required this.moment,
    required this.words,
    required this.moments,
    required this.dot,
    required this.gap,
    required this.last,
  });

  final bool across;
  final TransitionProperties properties;

  /// The tile that marks the stop on the line.
  final Widget mark;
  final Widget moment;
  final Widget words;

  /// The room of the moment: above the line, or before it.
  final Size moments;
  final double dot;
  final double gap;
  final bool last;

  /// How thick the line is.
  static const _line = 10.0;

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    final before = (across ? moments.height : moments.width) + gap;
    final line = ConsumerBuilder(
      builder: (context, ref) {
        final grown = ref.watch(properties.opacity).clamp(0.0, 1.0);
        return FractionallySizedBox(
          alignment: across ? Alignment.centerLeft : Alignment.topCenter,
          widthFactor: across ? grown : null,
          heightFactor: across ? null : grown,
          child: DecoratedBox(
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
