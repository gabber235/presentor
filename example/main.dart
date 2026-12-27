import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A talk of one slide. Press the right arrow for the next stage and P for
/// the presenter view.
void main() => Deck(title: "Square numbers", slides: [_Squares()]).run();

/// Counts how many tiles a square of a side needs, one side per stage.
class _Squares extends Slide {
  _Squares();

  static const _sides = [2, 3, 4];

  final _side = Signal.constant(1.0, debugLabel: "side");

  @override
  String get id => "squares";

  @override
  String get heading => "The next square adds an L of tiles";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    for (final side in _sides) {
      yield ref.stage("side_$side", (ref) sync* {
        ref.say("A side of $side needs ${side * side} tiles.");
        final grow = _side(side.toDouble(), 600.ms);
        yield side == _sides.first ? runningHeading.play(grow) : grow;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.slide;
    return SlideFrame.titled(
      child: ConsumerBuilder(
        builder: (context, ref) {
          final side = ref.watch(_side);
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: tokens.spacing.xl,
            children: [
              CustomPaint(
                size: const Size.square(560),
                painter: _Tiles(side, tokens.shapes),
              ),
              SizedBox(
                width: 420,
                child: Text(
                  "${side.round()} × ${side.round()} = "
                  "${side.round() * side.round()}",
                  style: tokens.title,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Tiles in a square of [side], the last ones still growing. Each L has a
/// colour of its own.
class _Tiles extends CustomPainter {
  const _Tiles(this.side, this.colors);

  final double side;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / _Squares._sides.last;
    for (var row = 0; row < _Squares._sides.last; row++) {
      for (var column = 0; column < _Squares._sides.last; column++) {
        final ring = row > column ? row : column;
        final grown = (side - ring).clamp(0.0, 1.0);
        if (grown == 0) continue;
        final center = Offset(column + 0.5, row + 0.5) * cell;
        final tile = Rect.fromCenter(
          center: center,
          width: cell * 0.9 * grown,
          height: cell * 0.9 * grown,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(tile, const Radius.circular(12)),
          Paint()..color = colors[ring % colors.length],
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Tiles old) => side != old.side || colors != old.colors;
}
