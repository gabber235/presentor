import "dart:math" as math;

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_tour/mini_slide.dart";
import "package:presentor_tour/world.dart";

// The boards that join the cast for one scene each: the grid of looks
// (scene 5), the film strip (scene 6) and the handout (scene 7).

/// The four colour presets, in the grid's order.
const presets = [
  SlideColors.sky,
  SlideColors.ocean,
  SlideColors.ember,
  SlideColors.graphite,
];

/// A small talk framed as a card, in [theme] when given.
class MiniCard extends StatelessWidget {
  const MiniCard({this.theme, this.still, this.edge = 4, super.key});

  final ThemeData? theme;
  final MiniMoment? still;
  final double edge;

  @override
  Widget build(BuildContext context) {
    Widget card(BuildContext context) => DecoratedBox(
      decoration: BoxDecoration(
        color: context.slide.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.slide.shape(0), width: edge),
      ),
      // The small talk sits inside the edge, not under it.
      child: Padding(
        padding: EdgeInsets.all(edge),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18 - edge),
          child: FittedBox(
            fit: BoxFit.cover,
            child: MiniSlide(still: still),
          ),
        ),
      ),
    );
    final theme = this.theme;
    return theme == null
        ? card(context)
        : Theme(
            data: theme,
            child: Builder(builder: card),
          );
  }
}

/// The grid of looks: every preset in the deck's brightness on top and the
/// other below. The deck's own look is left out; the window stands there.
final lookGrid = BoxActor(
  "look grid",
  Place.rect(looks.bounds),
  (context) => const _LookGrid(),
  order: 1,
);

class _LookGrid extends ConsumerWidget {
  const _LookGrid();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shown = ref.watch(gridShown);
    final picked = Curves.easeInOutCubic.transform(ref.watch(gridPicked));
    final brightness = Theme.of(context).brightness;
    final other = brightness == Brightness.light
        ? Brightness.dark
        : Brightness.light;
    final origin = looks.bounds.topLeft;
    final middle = looks.bounds.center;
    final cells = <(int, int)>[
      for (var row = 0; row < looks.rows; row++)
        for (var column = 0; column < looks.columns; column++)
          if (column != 0 || row != 0) (column, row),
    ];
    // The cells nearest the middle come first.
    double reach(int column, int row) =>
        (looks.at(column, row).center - middle).distance /
        (looks.bounds.width / 2);
    final target = windowMiddle.shift(-origin);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (final (column, row) in cells)
          () {
            final isPicked = column == pickedColumn && row == pickedRow;
            final arrive = Curves.easeOutBack.transform(
              ((shown * 1.6) - reach(column, row) * 0.6).clamp(0.0, 1.0),
            );
            final cell = looks.at(column, row).shift(-origin);
            final rect = isPicked ? Rect.lerp(cell, target, picked)! : cell;
            final gone = isPicked ? 0.0 : picked;
            final scale = arrive * (1 - 0.4 * gone);
            final opacity = (arrive * (1 - gone)).clamp(0.0, 1.0);
            return Positioned.fromRect(
              rect: rect,
              child: Opacity(
                opacity: opacity,
                child: Transform.scale(
                  scale: scale,
                  child: MiniCard(
                    theme: buildTheme(
                      row == 0 ? brightness : other,
                      colors: presets[column],
                    ),
                    edge: 4 + 4 * (isPicked ? picked : 0),
                  ),
                ),
              ),
            );
          }(),
      ],
    );
  }
}

/// The moments the frames of the strip show, left to right: the small talk
/// as a film plays it.
const _frames = [
  MiniMoment(time: 1),
  MiniMoment(time: 4),
  MiniMoment(time: 6),
  MiniMoment(time: 8, night: 1, lights: 0.4),
  MiniMoment(time: 10, night: 1, lights: 1),
];

/// The film strip: the small talk at five moments, as the agent films it.
/// The middle frame is left out; the window stands there.
final filmStrip = BoxActor(
  "film strip",
  Place.rect(frames.bounds),
  (context) => const _FilmStrip(),
  order: 1,
);

class _FilmStrip extends ConsumerWidget {
  const _FilmStrip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shown = ref.watch(stripShown);
    final dimmed = ref.watch(stripDimmed);
    final origin = frames.bounds.topLeft;
    const middle = middleFrame;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (var index = 0; index < frames.columns; index++)
          if (index != middle)
            () {
              final away = (index - middle).abs() / middle;
              final arrive = Curves.easeOutCubic.transform(
                ((shown * 1.5) - away * 0.5).clamp(0.0, 1.0),
              );
              // Frames slide out from behind the middle one.
              final rest = frames.at(index).shift(-origin);
              final from = frames.at(middleFrame).shift(-origin);
              return Positioned.fromRect(
                rect: Rect.lerp(from, rest, arrive)!,
                child: Opacity(
                  opacity: (arrive * (1 - 0.65 * dimmed)).clamp(0.0, 1.0),
                  child: MiniCard(still: _frames[index]),
                ),
              );
            }(),
      ],
    );
  }
}

/// The handout: one page per break point of the small talk, fanned out,
/// the last with the deck's credit.
final handout = BoxActor(
  "handout",
  Place.rect(handoutBounds),
  (context) => const _Handout(),
  order: 1,
);

const _pages = [
  MiniMoment(time: 1),
  MiniMoment(time: 5),
  MiniMoment(time: 8, night: 1, lights: 0.5),
  MiniMoment(time: 10, night: 1, lights: 1),
];

class _Handout extends ConsumerWidget {
  const _Handout();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fan = Curves.easeInOutCubic.transform(ref.watch(handoutFan));
    final slide = context.slide;
    const page = Size(400, 300);
    final middle = handoutBounds.size.center(Offset.zero);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (final (index, moment) in _pages.indexed)
          () {
            final spread = index - (_pages.length - 1) / 2;
            final center =
                middle + Offset(spread * 330 * fan, (spread.abs() * 26) * fan);
            return Positioned.fromRect(
              rect: Rect.fromCenter(
                center: center,
                width: page.width,
                height: page.height,
              ),
              child: Transform.rotate(
                angle: spread * 0.07 * fan,
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFFFF),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0x33000000),
                        blurRadius: 24 * math.max(fan, 0.3),
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.fromLTRB(22, 22, 22, 0),
                  child: Column(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: SizedBox(
                          width: page.width - 44,
                          height: (page.width - 44) * 9 / 16,
                          child: Theme(
                            data: buildTheme(Brightness.light),
                            child: FittedBox(child: MiniSlide(still: moment)),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Center(
                          child: index == _pages.length - 1
                              ? Theme(
                                  data: buildTheme(Brightness.light),
                                  child: const PresentorCredit(),
                                )
                              : Container(
                                  height: 10,
                                  width: 200,
                                  decoration: BoxDecoration(
                                    color: slide.muted.withValues(alpha: 0.25),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }(),
      ],
    );
  }
}
