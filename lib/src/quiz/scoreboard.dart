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
    return SizedBox(
      height: ranking.length * rowHeight + (ranking.length - 1) * gap,
      child: Stack(
        children: [
          for (final player in scores.players)
            _Glide(
              key: ValueKey(player.id),
              curve: Curves.easeInOutCubic,
              value: (scores) => scores._placeOf(player) * (rowHeight + gap),
              builder: (top) => Positioned(
                left: 0,
                right: 0,
                top: top,
                height: rowHeight,
                child: _Row(
                  score: ranking[scores._placeOf(player)],
                  height: rowHeight,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

extension on Scores {
  int _placeOf(Player player) =>
      ranking.indexWhere((score) => score.player.id == player.id);

  double _shareOf(Player player) {
    final best = ranking.first.total;
    return best == 0 ? 0 : totalOf(player) / best;
  }
}

/// Glides to [value] of the scores when it changes: on the ticker during a
/// show, and on the recorded clock in a still of a take.
class _Glide extends StatelessWidget {
  const _Glide({
    required this.value,
    required this.curve,
    required this.builder,
    super.key,
  });

  final double Function(Scores scores) value;
  final Curve curve;
  final Widget Function(double value) builder;

  @override
  Widget build(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ScoresScope>()!;
    if (scope.recorded case final recorded?) {
      return builder(recorded.glided(value, scope.scores, curve: curve));
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value(scope.scores)),
      duration: RecordedScores.glide,
      curve: curve,
      builder: (_, value, _) => builder(value),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.score, required this.height});

  final PlayerScore score;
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
              child: _Glide(
                value: (scores) => scores._shareOf(player),
                curve: Curves.easeOutCubic,
                builder: (share) => _Bar(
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
              child: _Glide(
                value: (scores) => scores.totalOf(player).toDouble(),
                curve: Curves.easeOutCubic,
                builder: (total) => Text(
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
