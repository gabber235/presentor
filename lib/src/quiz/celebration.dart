import "dart:math" as math;

import "package:flutter_hooks/flutter_hooks.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A player just marked as having answered a question right, as a
/// celebration over the slide shows it ([Deck.celebration]).
@immutable
class Celebration {
  /// Celebrates [player] scoring [points], showing [face].
  const Celebration({required this.player, required this.points, this.face});

  /// Who answered right.
  final Player player;

  /// What the answer was worth ([Question.points]).
  final int points;

  /// One of the player's [Player.faces], picked at random for this
  /// celebration, or `null` when they have none.
  final ImageProvider? face;
}

/// Builds what shows over the slide while [celebration] plays: [progress]
/// runs from 0 to 1 over [celebrationLength], and nothing shows after it.
typedef CelebrationBuilder =
    Widget Function(
      BuildContext context,
      Celebration celebration,
      Animation<double> progress,
    );

/// How long a celebration stays over the slide.
final celebrationLength = 1500.ms;

/// The celebration Presentor shows by default: the player's face pops in
/// on a card with their name and the points, while tiles in their colour
/// burst out from behind it, and all of it shrinks away at the end.
///
/// Laid out over the whole slide, in the slide theme ([SlideTheme]).
class PlayerCelebration extends StatelessWidget {
  /// Shows [celebration] at [progress].
  const PlayerCelebration({
    required this.celebration,
    required this.progress,
    super.key,
  });

  /// Who to celebrate.
  final Celebration celebration;

  /// How far the celebration is, from 0 to 1.
  final Animation<double> progress;

  @override
  Widget build(BuildContext context) {
    final theme = SlideTheme.of(context);
    final player = celebration.player;
    final colors = [player.color, ...theme.accents];
    final points = celebration.points;
    final pointsColor = switch (Theme.of(context).brightness) {
      Brightness.light => player.color,
      Brightness.dark => Color.lerp(player.color, Colors.white, 0.35)!,
    };
    return AnimatedBuilder(
      animation: progress,
      builder: (context, _) {
        final t = progress.value;
        final pop = Curves.elasticOut.transform(
          const Interval(0, 0.45).transform(t),
        );
        final away = Curves.easeInBack.transform(
          const Interval(0.82, 1).transform(t),
        );
        final burst = Curves.easeOutCubic.transform(
          const Interval(0.05, 0.75).transform(t),
        );
        final fade = 1 - const Interval(0.6, 0.9).transform(t);
        final rise = Curves.easeOutBack.transform(
          const Interval(0.2, 0.55).transform(t),
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            Opacity(
              opacity: 0.4 * (1 - away) * math.min(1, t * 6),
              child: ColoredBox(color: Theme.of(context).colorScheme.surface),
            ),
            Center(
              child: SizedBox.square(
                dimension: 1000,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    for (var index = 0; index < _burst; index++)
                      _BurstTile(
                        index: index,
                        distance: burst,
                        opacity: fade,
                        color: colors[index % colors.length],
                      ),
                    Transform.scale(
                      scale: math.max(0, pop * (1 - away)),
                      child: DecoratedBox(
                        decoration: theme.card,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(56, 48, 56, 40),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              PlayerFace(
                                player: player,
                                face: celebration.face,
                                size: 320,
                              ),
                              const SizedBox(height: 28),
                              Text(player.name, style: theme.display),
                              const SizedBox(height: 4),
                              Transform.translate(
                                offset: Offset(0, 40 * (1 - rise)),
                                child: Opacity(
                                  opacity: rise.clamp(0, 1),
                                  child: Text(
                                    "+$points",
                                    style: theme.numbers.copyWith(
                                      fontSize: 72,
                                      color: pointsColor,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// How many tiles burst out from behind the card.
const _burst = 18;

class _BurstTile extends StatelessWidget {
  const _BurstTile({
    required this.index,
    required this.distance,
    required this.opacity,
    required this.color,
  });

  final int index;
  final double distance;
  final double opacity;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final angle = index / _burst * 2 * math.pi + (index.isEven ? 0.12 : -0.1);
    final reach = 260 + 180 * distance + (index % 3) * 40 * distance;
    final shape = TileShape.solid[index % TileShape.solid.length];
    return Transform.translate(
      offset: Offset(math.cos(angle), math.sin(angle)) * reach * distance,
      child: Transform.rotate(
        angle: distance * (index.isEven ? 3 : -3),
        child: Opacity(
          opacity: opacity.clamp(0, 1),
          child: Tile(shape: shape, color: color, size: 36 + (index % 4) * 10),
        ),
      ),
    );
  }
}

/// A round picture of [player]: [face], or a circle in their colour with
/// the first letter of their name when there is no picture. The picture is
/// a [Secret], blurred while secrets are hidden.
class PlayerFace extends StatelessWidget {
  /// Shows [face] of [player], or their first face when [face] is `null`.
  const PlayerFace({
    required this.player,
    required this.size,
    this.face,
    this.ring = true,
    super.key,
  });

  /// Whose face it is.
  final Player player;

  /// The picture to show; the player's first face when `null`.
  final ImageProvider? face;

  /// The width and height of the circle.
  final double size;

  /// Whether a ring in the player's colour goes around the picture.
  final bool ring;

  @override
  Widget build(BuildContext context) {
    final picture = face ?? player.faces.firstOrNull;
    final onColor =
        ThemeData.estimateBrightnessForColor(player.color) == Brightness.dark
        ? Colors.white
        : Colors.black;
    final width = ring ? math.max(3.0, size / 28) : 0.0;
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(width),
      decoration: BoxDecoration(shape: BoxShape.circle, color: player.color),
      child: ClipOval(
        child: picture == null
            ? ColoredBox(
                color: player.color,
                child: Center(
                  child: Text(
                    player.name.characters.firstOrNull?.toUpperCase() ?? "",
                    style: SlideTheme.of(context).display.copyWith(
                      fontSize: size * 0.45,
                      height: 1,
                      color: onColor,
                    ),
                  ),
                ),
              )
            : Secret.blurred(
                child: Image(
                  image: picture,
                  fit: BoxFit.cover,
                  width: size,
                  height: size,
                  gaplessPlayback: true,
                  errorBuilder: (context, _, _) =>
                      ColoredBox(color: player.color),
                ),
              ),
      ),
    );
  }
}

/// Plays a [celebration] over the slides each time [serial] changes, built
/// by [builder] or as a [PlayerCelebration], and shows nothing in between.
class CelebrationLayer extends HookWidget {
  /// Shows [celebration], played again whenever [serial] changes.
  const CelebrationLayer({
    required this.celebration,
    required this.serial,
    this.builder,
    super.key,
  });

  /// What to celebrate, or `null` for nothing.
  final Celebration? celebration;

  /// Counts the celebrations; a new number plays [celebration] from its
  /// start, also for the same player again.
  final int serial;

  /// Builds the celebration; a [PlayerCelebration] when `null`.
  final CelebrationBuilder? builder;

  @override
  Widget build(BuildContext context) {
    final controller = useAnimationController(duration: celebrationLength);
    useEffect(() {
      if (celebration != null) controller.forward(from: 0);
      return null;
    }, [serial]);
    final status = useListenableSelector(controller, () => controller.status);
    final shown = celebration;
    if (shown == null || status != AnimationStatus.forward) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child:
          builder?.call(context, shown, controller) ??
          PlayerCelebration(celebration: shown, progress: controller),
    );
  }
}
