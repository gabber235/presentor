import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";

class _Round extends Slide {
  const _Round();

  @override
  String get id => "Round";

  @override
  Widget build(BuildContext context) => const Text("Round");

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("rules", (ref) sync* {});
    yield ref.stage("play", (ref) sync* {});
  }
}

void main() {
  testWidgets(
    "presenter input wakes a resting stage and resumes across a review",
    (tester) async {
      final points = Signal.constant(0, debugLabel: "points");
      final height = Signal.constant(0.0, debugLabel: "height");
      final title = Signal.constant("Ready", debugLabel: "title");
      final award = act((tx) {
        tx.update(points, (value) => value + 1);
        return height
            .tween(1.0, 1.seconds, from: 0.0, curve: Curves.linear)
            .at(0.5, cue("bell"), name: "land")
            .withBinding(title.bind((read) => "Score ${read(points)}"));
      });
      final actions = PresenterInterface(
        actions: [
          PresenterAction(
            id: "award",
            label: "Award point",
            icon: Icons.add,
            shortcuts: const [SingleActivator(LogicalKeyboardKey.keyJ)],
            isAvailable: (show) =>
                show.parked.value == null && show.position.value.stage == 1,
            onInvoke: (show) => show.scripts.play(award),
          ),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: PresenterInterfaceScope(
            interface: actions,
            child: const Presentation(
              slides: [_Round()],
              positionMemory: PositionMemory.none,
              extensions: [Quiz(players: [], memory: ScoreMemory.none)],
            ),
          ),
        ),
      );
      await tester.pump();
      final show = Presentation.maybePresentorOf(
        tester.element(find.byType(PresentedSlides)),
      )!;
      final sounds = <Object>[];
      final detach = show.scripts.listen((event) {
        if (event is ScriptCueReached) sounds.add(event.payload);
      });
      addTearDown(detach);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
      expect(
        show.signals.read(points),
        1,
        reason: "a shortcut accepts its award before the next frame",
      );
      await tester.pump();
      await tester.pump(200.ms);
      final parked = show.signals.read(height);
      expect(
        parked,
        inExclusiveRange(0.0, 0.5),
        reason: "the live animation must wake a resting deck",
      );
      expect(
        show.signals.read(title),
        "Score 1",
        reason: "the active binding sees the transaction",
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
      await tester.pump(3.seconds);
      expect(
        sounds,
        isEmpty,
        reason: "reviewing the rules cannot ring the parked bell",
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      expect(
        show.signals.read(height),
        closeTo(parked, 0.00001),
        reason: "the live pose should return before any further ticks",
      );
      expect(
        show.signals.read(points),
        1,
        reason: "a disabled shortcut must leave the parked score alone",
      );
      await tester.pump();
      await tester.pump(400.ms);
      expect(sounds, [
        "bell",
      ], reason: "the resumed movement must cross its cue exactly once");
      await tester.pump(700.ms);
      expect(
        show.signals.read(title),
        "Ready",
        reason: "the binding should end with the movement",
      );
      expect(
        show.scripts.isActive,
        isFalse,
        reason: "the deck can rest again when the action finishes",
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
}
