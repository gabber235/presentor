import "dart:io";

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";
import "package:presentor/takes.dart";
import "package:presentor_launcher/presentor_launcher.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_screen.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio/take_outcome_fields.dart";
import "package:presentor_launcher/src/studio/take_store_io.dart";
import "package:presentor_launcher/src/studio_live_io.dart";
import "package:presentor_studio/presentor_studio.dart";

import "studio_fakes.dart";

/// What Studio wrote before the settings of a talk were knobs: a choice, a
/// whole number, a choice that is gone since, a length and two clips, and a
/// performance of a quiz whose award was given to another player for seven
/// points.
const _before = "test/fixtures/before_knobs";

final _target = Knob.choice("target", "a", {
  "a": "Alpha",
  "b": "Beta",
}, label: "Send to");
final _count = Knob.integer("count", 2, min: 1, max: 8, label: "Amount");
final _place = Knob.choice("place", "delft", {"delft": "Delft"});

final _height = Signal.constant(0.0, debugLabel: "height");

class _Launch extends Slide {
  const _Launch();

  @override
  String get id => "Launch";

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => Text(
      "${ref.watch(_target)} ${ref.watch(_count)} ${ref.watch(_place)}",
      key: const ValueKey("shown"),
    ),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("intro", (ref) sync* {
      yield ref.beat("rise", 1.seconds, (time) => _height(1.0, time));
    });
    yield ref.stage("orbit", (ref) sync* {
      yield ref.beat("drift", 500.ms, (time) => _height(2.0, time));
    });
  }
}

const _red = Player("Rowan", id: "p1", color: Color(0xFFE5484D));
const _blue = Player("Morgan", id: "p2", color: Color(0xFF3355FF));

void main() {
  late Directory folder;

  setUp(() {
    folder = Directory.systemTemp.createTempSync("old_files");
    for (final file in Directory(_before).listSync(recursive: true)) {
      if (file is! File) continue;
      final to = File("${folder.path}${file.path.substring(_before.length)}");
      to.parent.createSync(recursive: true);
      file.copySync(to.path);
    }
  });
  tearDown(() => folder.deleteSync(recursive: true));

  testWidgets("a studio file of before knobs keeps its settings", (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1400, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = "${folder.path}/studio.db";
    StudioLayer read() => StudioStore.read(db, (store) => store.layer);
    final before = read();
    final files = StudioFiles(
      {"talk": db},
      library: "${folder.path}/sounds/${SoundLibrary.file}",
      background: false,
      every: null,
    );
    addTearDown(files.dispose);
    await tester.pumpWidget(
      TalkApp(
        deck: Deck(
          title: "Launch",
          slides: const [_Launch()],
          designSize: const Size(320, 180),
          controls: [_target, _count, _place],
        ),
        themeMemory: ThemeModeMemory.none,
        studio: TalkStudio(
          files.followed["talk"]!.live,
          openSession: () => StudioSession(
            file: files.writerOf("talk"),
            audio: RecordingStudioAudio(),
            recorder: const SilentRecorder(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pumpAndSettle();
    String shown() =>
        tester.widget<Text>(find.byKey(const ValueKey("shown"))).data!;
    expect(
      shown(),
      "b 7 delft",
      reason:
          "the slide should show what was saved, and the code's own value for "
          "a choice that is gone",
    );
    expect(
      find.textContaining("gone"),
      findsWidgets,
      reason: "the value the code no longer takes should be told",
    );

    final studio = tester
        .widget<StudioScreen>(find.byType(StudioScreen))
        .controller;
    studio.editOf(_count).of(_count).set(5);
    await tester.pumpAndSettle();
    expect(shown(), "b 5 delft", reason: "an old value can still be changed");
    final after = read();
    expect(after.settings.cells, {
      ...before.settings.cells,
      StudioSetting.knob.on("count"): 5,
    }, reason: "a change should leave every other setting as it was");
    expect(
      (after.clips.length, "${after.clips}", "${after.sounds}"),
      (2, "${before.clips}", "${before.sounds}"),
      reason: "the clips and their sounds should still be there",
    );
    await studio.undo();
    await tester.pumpAndSettle();
    expect(
      read().settings.cells,
      before.settings.cells,
      reason: "one undo should give back the file as it was",
    );
  });

  test("a performance of before knobs keeps its points", () async {
    const deck = Deck(
      title: "Quiz night",
      slides: [],
      extensions: [
        Quiz(players: [_red, _blue], memory: ScoreMemory.none),
      ],
    );
    final store = FileTakeStore("${folder.path}/takes");
    final entry = (await store.list()).single;
    final stored = await store.open(entry.id);
    expect(stored.problems, isEmpty, reason: "nothing of it should be damaged");
    final resolved = ResolvedTake(stored.take, stored.branch.edits.toList());
    final award = resolved.outcomes.first;
    int points(Player player) =>
        TakeScores.at(resolved, award.output!, deck).totalOf(player);
    expect(
      (points(_red), points(_blue)),
      (0, 7),
      reason: "the award should still be the one that was edited",
    );
    final outcome = stored.take.outcomes[award.id]!;
    expect(
      (outcome.result["player"], outcome.result["points"]),
      ("p1", 3),
      reason: "what was recorded should still be there under the edit",
    );
    final fields = award.record
        .controls(deck)
        .expand((control) => control.knobs);
    expect(
      {
        for (final knob in fields)
          knob.name: knob.problemOf(award.record.result[knob.name]),
      },
      {"player": null, "points": null},
      reason: "both fields should take the saved values, ready to edit",
    );
  });
}
