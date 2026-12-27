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
  String get heading => "A square grows by its side twice";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    for (final side in _sides) {
      yield ref.stage("side_$side", (ref) sync* {
        ref.say("A side of $side needs ${side * side} tiles.");
        yield _side(side.toDouble(), 600.ms);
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
              ColoredBox(
                color: tokens.shapes.first,
                child: SizedBox.square(dimension: 120 * side),
              ),
              Text("${(side * side).round()} tiles", style: tokens.display),
            ],
          );
        },
      ),
    );
  }
}
