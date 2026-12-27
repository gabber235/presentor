import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";

/// The players of the deck ranked by their totals ([Scores.ranking]), each
/// on a card with their face, name, a bar of their total and the total.
///
/// It reads the [Scores] around it, so it follows every mark live. When a
/// total changes, the rows glide to their new places and the bars and
/// numbers count to their new values; the first build shows the totals as
/// they are, so a still of the slide shows them too. Outside a deck with
/// players it shows nothing.
class Scoreboard extends StatelessWidget {
  /// Ranks the players of the deck, each row [rowHeight] high.
  const Scoreboard({this.rowHeight = 120, this.gap = 16, super.key});

  /// The height of each player's row.
  final double rowHeight;

  /// The room between two rows.
  final double gap;

  @override
  Widget build(BuildContext context) {
    final scores = Scores.of(context);
    final ranking = scores.ranking;
    if (ranking.isEmpty) return const SizedBox.shrink();
    final best = ranking.first.total;
    final order = {
      for (final (index, score) in ranking.indexed) score.player.id: index,
    };
    return SizedBox(
      height: ranking.length * rowHeight + (ranking.length - 1) * gap,
      child: Stack(
        children: [
          for (final player in scores.players)
            AnimatedPositioned(
              key: ValueKey(player.id),
              duration: _glide,
              curve: Curves.easeInOutCubic,
              left: 0,
              right: 0,
              top: order[player.id]! * (rowHeight + gap),
              height: rowHeight,
              child: _Row(
                score: ranking[order[player.id]!],
                best: best,
                height: rowHeight,
              ),
            ),
        ],
      ),
    );
  }
}

final _glide = 700.ms;

class _Row extends StatelessWidget {
  const _Row({required this.score, required this.best, required this.height});

  final PlayerScore score;
  final int best;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = SlideTheme.of(context);
    final player = score.player;
    final faceSize = height - 28;
    return DecoratedBox(
      decoration: theme.card,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Row(
          children: [
            SizedBox(
              width: 56,
              child: Text(
                "${score.rank}",
                style: theme.numbers.copyWith(
                  fontSize: height * 0.36,
                  color: theme.muted,
                ),
              ),
            ),
            PlayerFace(player: player, size: faceSize),
            const SizedBox(width: 24),
            SizedBox(
              width: 280,
              child: Text(
                player.name,
                style: theme.heading.copyWith(fontSize: height * 0.3),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 24),
            Expanded(
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: best == 0 ? 0 : score.total / best),
                duration: _glide,
                curve: Curves.easeOutCubic,
                builder: (context, share, _) => _Bar(
                  share: share,
                  color: player.color,
                  track: theme.muted.withValues(alpha: 0.16),
                  height: height * 0.22,
                ),
              ),
            ),
            const SizedBox(width: 28),
            SizedBox(
              width: 120,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: score.total.toDouble()),
                duration: _glide,
                curve: Curves.easeOutCubic,
                builder: (context, total, _) => Text(
                  "${total.round()}",
                  textAlign: TextAlign.end,
                  style: theme.numbers.copyWith(fontSize: height * 0.4),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.share,
    required this.color,
    required this.track,
    required this.height,
  });

  final double share;
  final Color color;
  final Color track;
  final double height;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(height / 2);
    return Container(
      height: height,
      decoration: BoxDecoration(color: track, borderRadius: radius),
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: share.clamp(0, 1),
        heightFactor: 1,
        child: DecoratedBox(
          decoration: BoxDecoration(color: color, borderRadius: radius),
        ),
      ),
    );
  }
}
