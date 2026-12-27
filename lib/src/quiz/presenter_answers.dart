import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";

/// Touch scoring on the shared display, without the presenter's notes.
class QuizBoard extends StatefulWidget {
  /// Shows the player switch and, when selected, the current marks.
  const QuizBoard({required this.slideId, super.key});

  /// The slide the audience is seeing.
  final String slideId;

  @override
  State<QuizBoard> createState() => _QuizBoardState();
}

class _QuizBoardState extends State<QuizBoard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    if (Scores.of(context).players.isEmpty) return const SizedBox.shrink();
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        DockButton(
          icon: Icons.groups_rounded,
          label: "Players",
          keyLabel: "",
          active: _open,
          onPressed: () => setState(() => _open = !_open),
        ),
        if (_open) ...[
          QuizAnswers(slideId: widget.slideId),
          DockButton(
            icon: Icons.restart_alt,
            label: "Clear all scores",
            keyLabel: "⇧⌫",
            onPressed: () => Actions.maybeInvoke(
              context,
              const InvokePresenterAction("quiz.clear"),
            ),
          ),
        ],
      ],
    );
  }
}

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
        child: Wrap(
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
    void toggle() => Actions.maybeInvoke(context, ToggleAnswer(player));
    return Semantics(
      button: true,
      toggled: marked,
      label: player.name,
      onTap: toggle,
      excludeSemantics: true,
      child: Tooltip(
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
            onTap: toggle,
            customBorder: const CircleBorder(),
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    width: 2,
                    color: marked
                        ? const Color(0xFF3FBF7F)
                        : ChromeColors.muted,
                  ),
                ),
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
                                  ? const Icon(
                                      Icons.check_rounded,
                                      size: 16,
                                      color: ChromeColors.navy,
                                    )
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
      ),
    );
  }
}
