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

/// The look picked in scene 5: the picked preset in the brightness the
/// deck is not shown in. From then on the deck wears it, until the window
/// turns back into the mark in scene 8.
ThemeData pickedTheme(Brightness deck) => buildTheme(
  deck == Brightness.light ? Brightness.dark : Brightness.light,
  colors: presets[pickedColumn],
);

/// A small talk framed as a card, in [theme] when given.
class MiniCard extends StatelessWidget {
  const MiniCard({
    this.theme,
    this.still,
    this.edge = 4,
    this.radius = 18,
    super.key,
  });

  final ThemeData? theme;
  final MiniMoment? still;
  final double edge;
  final double radius;

  @override
  Widget build(BuildContext context) {
    Widget card(BuildContext context) => DecoratedBox(
      decoration: BoxDecoration(
        color: context.slide.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: context.slide.shape(0), width: edge),
      ),
      // The small talk sits inside the edge, not under it.
      child: Padding(
        padding: EdgeInsets.all(edge),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius - edge),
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
                  // The picked cell grows into the window's own frame, so
                  // the window can take its place unseen.
                  child: MiniCard(
                    theme: isPicked
                        ? pickedTheme(brightness)
                        : buildTheme(
                            row == 0 ? brightness : other,
                            colors: presets[column],
                          ),
                    edge: 4 + 3 * (isPicked ? picked : 0),
                    radius: 18 + 12 * (isPicked ? picked : 0),
                  ),
                ),
              ),
            );
          }(),
      ],
    );
  }
}

/// The moments the frames of the sheet show, row by row: the small talk as
/// a film plays it. The window stands in for [windowFrame].
const _frames = [
  MiniMoment(time: 1),
  MiniMoment(time: 4),
  MiniMoment(time: 6),
  MiniMoment(time: 8, night: 0.5),
  null,
  MiniMoment(time: 10, night: 1, lights: 1),
];

/// The contact sheet the agent films: the small talk at six moments. The
/// window's frame is left out; the window stands there.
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
    final scan = ref.watch(scanned);
    final origin = frames.bounds.topLeft;
    final theme = pickedTheme(Theme.of(context).brightness);
    final from = frames.at(windowFrame.column, windowFrame.row).shift(-origin);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (final (index, still) in _frames.indexed)
          if (still != null)
            () {
              final column = index % frames.columns;
              final row = index ~/ frames.columns;
              final rest = frames.at(column, row).shift(-origin);
              final away = (rest.center - from.center).distance / 1100;
              final arrive = Curves.easeOutCubic.transform(
                ((shown * 1.5) - away * 0.5).clamp(0.0, 1.0),
              );
              final looked = (scan - scanOrder.indexOf(index)).clamp(0.0, 1.0);
              // Frames slide out from behind the window's frame.
              return Positioned.fromRect(
                rect: Rect.lerp(from, rest, arrive)!,
                child: Opacity(
                  opacity: arrive.clamp(0.0, 1.0),
                  child: CustomPaint(
                    foregroundPainter: _ScanPainter(
                      looked,
                      context.slide.accent,
                    ),
                    child: MiniCard(theme: theme, still: still, edge: 6),
                  ),
                ),
              );
            }(),
      ],
    );
  }
}

/// The agent's look over one frame: a band of light down it while it is
/// [looked] at, then a green check on its corner.
class _ScanPainter extends CustomPainter {
  _ScanPainter(this.looked, this.light);

  final double looked;
  final Color light;

  @override
  void paint(Canvas canvas, Size size) {
    if (looked <= 0) return;
    final frame = Offset.zero & size;
    if (looked < 1) {
      final y = size.height * Curves.easeInOutSine.transform(looked);
      final trail = Rect.fromLTRB(0, math.max(0, y - 90), size.width, y);
      canvas
        ..save()
        ..clipRRect(RRect.fromRectAndRadius(frame, const Radius.circular(18)))
        ..drawRect(
          trail,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                light.withValues(alpha: 0),
                light.withValues(alpha: 0.35),
              ],
            ).createShader(trail),
        )
        ..drawRect(
          Rect.fromLTRB(0, y - 4, size.width, y + 4),
          Paint()..color = light,
        )
        ..restore();
      return;
    }
    canvas.inspectAs("frame check");
    final middle = frame.topRight + const Offset(-34, 34);
    canvas
      ..drawCircle(middle, 26, Paint()..color = lintGreen)
      ..drawPath(
        Path()
          ..moveTo(middle.dx - 12, middle.dy + 1)
          ..lineTo(middle.dx - 4, middle.dy + 9)
          ..lineTo(middle.dx + 13, middle.dy - 8),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xFFFFFFFF),
      );
  }

  @override
  bool shouldRepaint(_ScanPainter old) =>
      old.looked != looked || old.light != light;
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
    const page = Size(500, 375);
    final middle = handoutBounds.size.center(Offset.zero);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (final (index, moment) in _pages.indexed)
          () {
            final spread = index - (_pages.length - 1) / 2;
            final center =
                middle + Offset(spread * 360 * fan, (spread.abs() * 30) * fan);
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
                  padding: const EdgeInsets.fromLTRB(26, 26, 26, 0),
                  child: Column(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: SizedBox(
                          width: page.width - 52,
                          height: (page.width - 52) * 9 / 16,
                          child: Theme(
                            data: pickedTheme(Theme.of(context).brightness),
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
                                  height: 12,
                                  width: 260,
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
