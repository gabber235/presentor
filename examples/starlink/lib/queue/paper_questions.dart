/// The paper's three questions as scene 4 asks them, and the small cards
/// later scenes keep them on, ticking each off once it has answered it.
///
/// Using the small cards in a scene:
///
/// * `QuestionCards(queue: (drop: 1, check: c), sharing: (drop: d, check: 0))`
///   as a child of a `Stack` laid out on the sky canvas: the small cards in
///   one row at the top left, where scenes 4 and 5 show the big chips. Each
///   sizes itself to its text (about 330 by 70). A question left out takes
///   no room, so only the last ones may be left out.
/// * Animate a `drop` from 0 to 1 linearly: the card drops in from above
///   and lands with scene 4's small overshoot.
/// * Animate a `check` from 0 to 1: a tick draws on its tile mark.
/// * The newest question shown is the one in focus: as a question drops
///   in, the ones before it dim.
library;

import "dart:ui" show lerpDouble;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// The three questions, each with its colour and tile mark from scene 4.
enum PaperQuestion {
  queue("What happens inside the queue?", 4, TileShape.circle),
  sharing("How do flows share it?", 2, TileShape.quarter),
  tcp("What does that mean for TCP?", 0, TileShape.diamond);

  const PaperQuestion(this.text, this.color, this.shape);

  final String text;

  /// The slide shape colour of the question's mark.
  final int color;

  /// A solid shape, since the card's corner would show through a ring.
  final TileShape shape;
}

/// The question row at the top left of the sky canvas, in sky canvas units:
/// scene 4's big chips share out its [width], and the small cards stand in
/// it side by side from its left edge, all at the same top. It sits as far
/// from the top left corner as the corner chart from the top right one, and
/// ends well before that chart.
abstract final class QuestionRow {
  static const left = 36.0;
  static const top = 36.0;
  static const width = 1380.0;
  static const gap = 32.0;

  /// One big chip's width.
  static const chip = (width - 2 * gap) / 3;

  /// The space between two small cards, beyond the tile mark that sticks
  /// out of each card's top right corner.
  static const cardGap = 64.0;
}

/// How far a small question card has dropped in and how far it is ticked
/// off; see [MiniQuestionCard].
typedef QuestionCardState = ({double drop, double check});

/// The paper's questions as small cards in the [QuestionRow], for a
/// `Stack` laid out on the sky canvas.
class QuestionCards extends StatelessWidget {
  const QuestionCards({
    this.queue = _hidden,
    this.sharing = _hidden,
    this.tcp = _hidden,
    super.key,
  });

  static const _hidden = (drop: 0.0, check: 0.0);

  final QuestionCardState queue;
  final QuestionCardState sharing;
  final QuestionCardState tcp;

  List<(PaperQuestion, QuestionCardState)> get _cards => [
    (PaperQuestion.queue, queue),
    (PaperQuestion.sharing, sharing),
    (PaperQuestion.tcp, tcp),
  ];

  /// How far the card at [index] has dimmed: as far as a later question
  /// has dropped in.
  double _dimOf(int index) => _cards
      .skip(index + 1)
      .map((card) => Curves.easeInOut.transform(card.$2.drop.clamp(0.0, 1.0)))
      .fold(0.0, (most, drop) => drop > most ? drop : most);

  @override
  Widget build(BuildContext context) => Positioned(
    left: QuestionRow.left,
    top: QuestionRow.top,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: QuestionRow.cardGap,
      children: [
        for (final (index, (question, card)) in _cards.indexed)
          if (card.drop > 0)
            MiniQuestionCard(
              question,
              drop: card.drop,
              check: card.check,
              dim: _dimOf(index),
            ),
      ],
    ),
  );
}

/// A small theme card with one of the paper's questions and its tile mark
/// on the top right corner, which turns solid and gets a tick once the
/// question is answered.
class MiniQuestionCard extends StatelessWidget {
  const MiniQuestionCard(
    this.question, {
    required this.drop,
    required this.check,
    this.dim = 0,
    super.key,
  });

  final PaperQuestion question;

  /// How far the card has dropped in, linear from 0 to 1.
  final double drop;

  /// How far the question is ticked off, from 0 to 1.
  final double check;

  /// How far the card has dimmed, from 0 (the question in focus) to 1 (out
  /// of focus, behind a newer question).
  final double dim;

  /// How far above its place the card starts its drop.
  static const _fall = 160.0;
  static const _mark = 40.0;

  @override
  Widget build(BuildContext context) {
    if (drop <= 0) return const SizedBox();
    final slide = context.slide;
    final tick = ((check - 0.4) / 0.6).clamp(0.0, 1.0);
    return Opacity(
      opacity: (drop * 3).clamp(0.0, 1.0) * lerpDouble(1, dimmedOpacity, dim)!,
      child: Transform.translate(
        offset: Offset(0, -_fall * (1 - _backOut(drop))),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            SlideCard(
              padding: const EdgeInsets.fromLTRB(20, 16, 36, 16),
              child: Text(
                question.text,
                style: slide.body.copyWith(fontSize: 22),
              ),
            ),
            Positioned(
              right: -14,
              top: -14,
              width: _mark,
              height: _mark,
              child: CustomPaint(
                foregroundPainter: _TickPainter(tick),
                child: Tile(
                  shape: question.shape,
                  turns: 3,
                  color: slide.shape(question.color),
                  size: _mark,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A white tick drawn on over a tile mark, from 0 to 1.
class _TickPainter extends CustomPainter {
  _TickPainter(this.drawn);

  final double drawn;

  @override
  void paint(Canvas canvas, Size size) {
    if (drawn <= 0) return;
    final tick = Path()
      ..moveTo(size.width * 0.24, size.height * 0.54)
      ..lineTo(size.width * 0.42, size.height * 0.72)
      ..lineTo(size.width * 0.76, size.height * 0.36);
    final metric = tick.computeMetrics().single;
    canvas.drawPath(
      metric.extractPath(0, metric.length * Curves.easeOut.transform(drawn)),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.12
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_TickPainter old) => old.drawn != drawn;
}

/// An ease that overshoots a little before it settles, for a drop that
/// lands; the same as scene 4's question cards.
double _backOut(double t) {
  const overshoot = 1.4;
  final u = t.clamp(0.0, 1.0) - 1;
  return 1 + (overshoot + 1) * u * u * u + overshoot * u * u;
}
