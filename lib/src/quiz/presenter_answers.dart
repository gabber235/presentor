import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";

/// Who is marked as right on a slide that takes answers: every player with
/// their digit key, lit when marked. A click marks or unmarks them, as
/// their digit does. Nothing on a slide that asks nothing.
class QuizAnswers extends ConsumerWidget {
  /// Shows the accepted answers for [slideId].
  const QuizAnswers({required this.slideId, super.key});

  /// The question's slide.
  final String slideId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scores = Scores.of(context);
    final question = scores.questionOf(slideId);
    if (question == null || question.accepting?.call(ref.watch) == false) {
      return const SizedBox.shrink();
    }
    final marked = scores.markedOn(slideId);
    return Padding(
      padding: const EdgeInsets.only(right: 20),
      child: Semantics(
        container: true,
        label: marked.isEmpty
            ? "Nobody marked right"
            : "Marked right: ${marked.map((player) => player.name).join(", ")}",
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (index, player) in scores.players.indexed)
              _AnswerButton(
                player: player,
                digit: index < 9 ? index + 1 : null,
                marked: scores.isMarked(slideId, player),
              ),
          ],
        ),
      ),
    );
  }
}

class _AnswerButton extends StatelessWidget {
  const _AnswerButton({
    required this.player,
    required this.digit,
    required this.marked,
  });

  final Player player;
  final int? digit;
  final bool marked;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: digit == null ? player.name : "${player.name}: press $digit",
      textStyle: 13.0.chrome(),
      decoration: BoxDecoration(
        color: ChromeColors.raised,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: ValueKey(("answer", player.id)),
          onTap: () => Actions.maybeInvoke(context, ToggleAnswer(player)),
          customBorder: const CircleBorder(),
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: AnimatedOpacity(
              duration: 150.ms,
              opacity: marked ? 1 : 0.35,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  PlayerFace(player: player, size: 40),
                  Positioned(
                    right: -4,
                    bottom: -4,
                    child: !marked && digit == null
                        ? const SizedBox.shrink()
                        : Container(
                            width: 20,
                            height: 20,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: marked
                                  ? const Color(0xFF3FBF7F)
                                  : ChromeColors.navy,
                              shape: BoxShape.circle,
                            ),
                            child: marked
                                ? const Icon(Icons.check_rounded, size: 14)
                                : Text(
                                    "$digit",
                                    style: 12.0.chrome(weight: 700),
                                  ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
