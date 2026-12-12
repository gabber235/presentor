/// The paper's three questions as big chips across the top of scenes 4
/// and 5, and their way out in scene 6: the first lights up and shrinks in
/// place into its small open card in the [QuestionRow], the other two
/// leave until scenes 11 and 12 bring them back.
///
/// Scene 4 drops the chips in, scene 5 keeps them, scene 6 moves them on.
/// Scenes 4 and 5 build a [QuestionChips] on the sky canvas; from scene 6
/// on they are the stage's `questionRow`, an actor that stays.
library;

import "dart:ui" show lerpDouble;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:starlink/queue/paper_questions.dart";
import "package:starlink/queue/sky_stage.dart";
import "package:starlink/sky/tile_planet.dart";

/// How far each question has dropped in, linear from 0 to 1.
final questionDrops = [
  for (final question in PaperQuestion.values)
    Signal.constant(0.0, debugLabel: "question_drop_${question.name}"),
];

/// How far the chips have moved from the middle of the slide, where each
/// question comes in as it is asked, up into the question row, from 0 to
/// 1; the widget eases it.
final questionSettle = Signal.constant(0.0, debugLabel: "question_settle");

/// How strongly the first question is lit, from 0 to 1.
final questionLight = Signal.constant(0.0, debugLabel: "question_light");

/// How far the second and third questions have left, from 0 to 1.
final questionLeave = Signal.constant(0.0, debugLabel: "question_leave");

/// How far the first question has shrunk from its chip into its small open
/// card, linear from 0 to 1; the widget eases it.
final questionDock = Signal.constant(0.0, debugLabel: "question_dock");

/// How far the first question is ticked off on its small card, from 0 to
/// 1.
final questionAnswered = Signal.constant(0.0, debugLabel: "question_answered");

/// How far the second question has dropped in as its small card, linear
/// from 0 to 1, and how far it is ticked off.
final questionSharing = Signal.constant(0.0, debugLabel: "question_sharing");
final questionSharingAnswered = Signal.constant(
  0.0,
  debugLabel: "question_sharing_answered",
);

/// How far the third question has dropped in as its small card, linear
/// from 0 to 1, and how far it is ticked off.
final questionTcp = Signal.constant(0.0, debugLabel: "question_tcp");
final questionTcpAnswered = Signal.constant(
  0.0,
  debugLabel: "question_tcp_answered",
);

/// A big chip's height; its width and place come from the [QuestionRow].
const _chipHeight = 80.0;

/// How much larger a chip is drawn while it stands in the middle of the
/// slide, and the height of the middle of the chips there.
const _middleScale = 1.25;
const _middleY = 400.0;

/// The question chips as far as the signals above have brought them, laid
/// out on the whole sky canvas.
class QuestionChips extends ConsumerWidget {
  const QuestionChips({super.key});

  /// How far above its place a chip starts its drop.
  static const _drop = 240.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final drops = [for (final drop in questionDrops) ref.watch(drop)];
    final light = ref.watch(questionLight);
    final leave = ref.watch(questionLeave);
    final dock = ref.watch(questionDock);
    final settle = Curves.easeInOutCubic.transform(ref.watch(questionSettle));
    // In the middle the chips asked so far stand side by side, centred, so
    // each new one pushes the ones before it to the left.
    final asked = [
      for (final drop in drops)
        Curves.easeInOutCubic.transform(drop.clamp(0.0, 1.0)),
    ].fold(0.0, (sum, drop) => sum + drop);
    final scale = _middleScale + (1 - _middleScale) * settle;
    Offset place(int index) {
      const step = QuestionRow.chip + QuestionRow.gap;
      final row = Offset(QuestionRow.left + index * step, QuestionRow.top);
      final middle =
          Offset(
            skyCanvas.width / 2 +
                (index - (asked - 1) / 2) * step * _middleScale,
            _middleY,
          ) -
          const Offset(QuestionRow.chip, _chipHeight) * (_middleScale / 2);
      return Offset.lerp(middle, row, settle)!;
    }

    return SkyCanvasBox(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final (index, question) in PaperQuestion.values.indexed)
            if (index > 0 || dock <= 0)
              Positioned(
                left: place(index).dx,
                top: place(index).dy,
                width: QuestionRow.chip,
                height: _chipHeight,
                child: Transform.scale(
                  scale: scale,
                  alignment: Alignment.topLeft,
                  child: _dropped(
                    drops[index],
                    _Chip(
                      question,
                      light: index == 0 ? light : 0,
                      away: index == 0 ? 0 : leave,
                    ),
                  ),
                ),
              ),
          // The first question shrinks towards its top left corner, which
          // stays put, into exactly its small card.
          if (dock > 0 && dock < 1)
            Positioned(
              left: QuestionRow.left,
              top: QuestionRow.top,
              child: _Chip(
                PaperQuestion.queue,
                light: light,
                small: Curves.easeInOutCubic.transform(dock),
              ),
            ),
          if (dock >= 1)
            QuestionCards(
              queue: (drop: 1, check: ref.watch(questionAnswered)),
              sharing: (
                drop: ref.watch(questionSharing),
                check: ref.watch(questionSharingAnswered),
              ),
              tcp: (
                drop: ref.watch(questionTcp),
                check: ref.watch(questionTcpAnswered),
              ),
            ),
        ],
      ),
    );
  }

  Widget _dropped(double shown, Widget chip) {
    if (shown <= 0) return const SizedBox();
    return Opacity(
      opacity: (shown * 3).clamp(0.0, 1.0),
      child: Transform.translate(
        offset: Offset(0, -_drop * (1 - _backOut(shown))),
        child: chip,
      ),
    );
  }
}

/// One question as a card with its tile mark on its top right corner:
/// [small] runs from the big chip (0) to exactly the small open card of
/// [MiniQuestionCard] (1). [light] lifts and rings it; [away] fades it out
/// and up.
class _Chip extends StatelessWidget {
  const _Chip(this.question, {this.light = 0, this.away = 0, this.small = 0});

  final PaperQuestion question;
  final double light;
  final double away;
  final double small;

  @override
  Widget build(BuildContext context) {
    if (away >= 1) return const SizedBox();
    final slide = context.slide;
    double lerp(double big, double mini) => lerpDouble(big, mini, small)!;
    final mark = lerp(52, 40);
    final colour = slide.shape(question.color);
    // The small card stays bright: it is the question in focus.
    const faint = 1.0;
    final card = Stack(
      clipBehavior: Clip.none,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: QuestionRow.chip * (1 - small),
            minHeight: _chipHeight * (1 - small),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                if (light > 0)
                  BoxShadow(
                    color: colour.withValues(alpha: 0.5 * light),
                    blurRadius: 36 * light,
                    spreadRadius: 4 * light,
                  ),
              ],
            ),
            child: SlideCard(
              padding: EdgeInsets.fromLTRB(
                lerp(24, 20),
                lerp(22, 16),
                lerp(44, 36),
                lerp(22, 16),
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  question.text,
                  style: slide.body.copyWith(fontSize: lerp(24, 22)),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: lerp(-18, -14),
          top: lerp(-18, -14),
          child: Tile(
            shape: question.shape,
            turns: 3,
            color: colour,
            size: mark,
          ),
        ),
      ],
    );
    return Opacity(
      opacity: (faint + (1 - faint) * light) * (1 - away),
      child: Transform.translate(
        offset: Offset(0, -60 * Curves.easeIn.transform(away)),
        child: Transform.scale(scale: 1 + 0.06 * light, child: card),
      ),
    );
  }
}

/// An ease that overshoots a little before it settles, for a drop that
/// lands; the same as the small question cards.
double _backOut(double t) {
  const overshoot = 1.4;
  final u = t.clamp(0.0, 1.0) - 1;
  return 1 + (overshoot + 1) * u * u * u + overshoot * u * u;
}
