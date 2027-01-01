import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";

/// The players by their points, small enough for a panel of the presenter
/// view, where only the presenter sees them.
///
/// It follows every mark at once. A face the audience has not seen stays
/// covered, as in the previews ([SpoilerSafe]). A [Quiz] adds it to the
/// presenter view by itself; use it to place the standings in a
/// [PresenterInterface.layout] of your own.
class QuizStandings extends StatelessWidget {
  /// Shows the standings of the quiz around it.
  const QuizStandings({super.key});

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final score in Scores.of(context).ranking)
        _Row(score, key: ValueKey(("standing", score.player.id))),
    ],
  );
}

class _Row extends StatelessWidget {
  const _Row(this.score, {super.key});

  final PlayerScore score;

  @override
  Widget build(BuildContext context) {
    final PlayerScore(:player, :rank, :total) = score;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            SizedBox(
              width: 24,
              child: Text(
                "$rank",
                style: 15.0.chrome(color: ChromeColors.muted),
              ),
            ),
            SpoilerSafe(child: PlayerFace(player: player, size: 32)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                player.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: 17.0.chrome(weight: 600),
              ),
            ),
            const SizedBox(width: 8),
            Text("$total", style: 20.0.chrome(weight: 700)),
          ],
        ),
      ),
    );
  }
}
