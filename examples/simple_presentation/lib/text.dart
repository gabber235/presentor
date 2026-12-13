import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A text typed and retyped with the letter system: it is laid out where
/// it ends, so no letter moves while it is typed.
final text = LetterTextProperties(
  "Some text",
  typeIn: LetterEffect.rise(distance: 0.4),
  debugLabel: "animated text",
);

/// The same text decoding its letters, as a scramble that settles.
final decoded = LetterTextProperties(
  "",
  typeIn: LetterEffect.appear & LetterEffect.decode(),
  debugLabel: "decoded text",
);

class AnimatedText extends Slide {
  const AnimatedText();

  @override
  String get id => "AnimatedText";
  @override
  Widget build(BuildContext context) => const AnimatedTextWidget();

  @override
  Turn turn(AnimationRef ref) => const Turn.slide();

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("start", (ref) sync* {});
    yield* ref.stage("decode", (ref) sync* {
      yield* ref(
        decoded.type("A very long string that will be animated", 1.seconds),
      );
      yield* ref.waitFor(1.seconds);
      yield* ref(decoded.type("Go now", 1.seconds, span: 3));
      yield* ref.waitFor(1.seconds);
      yield* ref(text.type("Go at a later time", 1.seconds, span: 3));
      yield* ref.waitFor(1.seconds);
      yield* ref(
        text.type("Go at a later time in the future", 1.seconds, span: 3),
      );
      yield* ref.waitFor(1.seconds);
      yield* ref(
        text.type("Lets Go! On a journey to the future", 1.seconds, span: 3),
      );
    });
    yield* ref.stage("grow", (ref) sync* {
      yield* ref(
        text.type(
          "Lets Grow! On a journey to new beginnings",
          1.seconds,
          span: 3,
        ),
      );
    });
  }
}

class AnimatedTextWidget extends StatelessWidget {
  const AnimatedTextWidget({super.key});

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleLarge?.copyWith(
      color: Colors.greenAccent,
      fontSize: 36,
      fontWeight: FontWeight.bold,
    );
    return SizedBox(
      width: double.infinity,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 24,
        children: [
          LetterText(
            properties: decoded,
            style: style,
            textAlign: TextAlign.center,
          ),
          LetterText(
            properties: text,
            style: style,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
