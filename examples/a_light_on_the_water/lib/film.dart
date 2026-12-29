import "dart:ui" as ui;

import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

import "day.dart";
import "knee.dart";
import "night.dart";
import "score.dart";
import "stock.dart";

/// Seconds since the first click, for what keeps moving while it waits.
final breath = ClockSignal(debugLabel: "breath");

/// Seconds since the one plane set out alone.
final passing = ClockSignal(debugLabel: "passing");

/// Every stretch of the film, by the slide it belongs to.
final chapters = <String, List<Stretch>>{
  "A point of light": [Stretch("still", 0, 3, ""), spotted, aStar],
  "Two aircraft": [twoAircraft, alone],
  "On his knee": [knee, needle],
};

/// The seconds of the film.
final story = Story([for (final chapter in chapters.values) ...chapter]);

/// One chapter of the film. All chapters show the same picture, so nothing
/// happens on screen where one goes over into the next.
class Chapter extends Slide {
  const Chapter(this.name);

  final String name;

  @override
  String get id => name;

  @override
  bool get hasFooter => false;

  @override
  Turn turn(AnimationRef ref) => const Turn.cut();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    for (final stretch in chapters[name]!) {
      yield stretch.stage(ref, story);
    }
  }

  @override
  Widget build(BuildContext context) => const _Screen();
}

class _Screen extends ConsumerWidget {
  const _Screen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final moment = Moment(
      story.watch(ref),
      ref.watch(breath),
      ref.watch(passing),
    );
    return ColoredBox(
      color: const Color(0xFF070B1C),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const Image(image: StockImage(), excludeFromSemantics: true),
          ValueListenableBuilder(
            valueListenable: Stock.ready,
            builder: (context, stock, _) => RepaintBoundary(
              child: CustomPaint(
                painter: stock == null ? null : _Projector(stock, moment),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Projector extends CustomPainter {
  const _Projector(this.stock, this.moment);

  final Stock stock;
  final Moment moment;

  @override
  bool shouldRepaint(_Projector old) => !old.moment.sameAs(moment);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..clipRect(Offset.zero & size)
      ..scale(size.width / 1920, size.height / 1080);
    if (Knee.started(moment)) {
      Knee(moment).draw(canvas, stock);
    } else if (Day.started(moment)) {
      Day(moment).draw(canvas, stock);
    } else {
      Night(moment).draw(canvas, stock);
    }
    final edge = Color.fromRGBO(4, 8, 20, .40 - .26 * Day(moment).light);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 1920, 1080),
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(960, 500),
          1240,
          [edge.withValues(alpha: 0), edge.withValues(alpha: 0), edge],
          const [0, .45, 1],
        ),
    );
  }
}
