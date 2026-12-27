import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";

/// Two rounds for a talks folder. See doc/quiz.md for the music and controls.
final quizNightDeck = Deck(
  title: "Quiz night",
  secrets: true,
  designSize: const Size(1920, 1080),
  extensions: const [
    Quiz(
      players: [
        Player("Red", id: "red", color: Color(0xFFB32C49)),
        Player("Blue", id: "blue", color: Color(0xFF2457A8)),
      ],
    ),
  ],
  presenter: PresenterInterface(
    panels: [
      PresenterPanel(
        title: "Scoring",
        builder: (_) =>
            const Text("One point per team. Mark after the reveal."),
      ),
    ],
  ),
  slides: [
    _Round("days", "How many days are in a leap year?", "366"),
    _Round("weeks", "How many full weeks is that?", "52"),
    ContentSlide(id: "scores", title: "Final score", body: const Scoreboard()),
  ],
);

class _Round extends Slide with QuestionSlide {
  _Round(this.id, this._prompt, this._answer);

  @override
  final String id;

  final String _prompt;
  final String _answer;
  final _shown = Signal.constant(0.0);

  @override
  Question get question => Question(accepting: (read) => read(_shown) == 1);

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("ask", (ref) sync* {
      ref
        ..say(_prompt)
        ..plan(10.seconds)
        ..set(SoundLane.music, SoundBed.loop(const SoundTrack("round")));
    });
    yield ref.stage("answer", (ref) sync* {
      ref
        ..set(SoundLane.music, null)
        ..say(_answer, secret: true)
        ..plan(5.seconds);
      yield _shown(1.0, 400.ms);
    });
  }

  @override
  Widget build(BuildContext context) => Center(
    child: ConsumerBuilder(
      builder: (context, ref) {
        final shown = ref.watch(_shown);
        return Column(
          mainAxisSize: MainAxisSize.min,
          spacing: context.slide.spacing.xl,
          children: [
            Text(_prompt, style: context.slide.title),
            if (shown > 0)
              Secret.text(_answer, style: context.slide.display, shown: shown),
          ],
        );
      },
    ),
  );
}
