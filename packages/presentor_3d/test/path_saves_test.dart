import "dart:ui" as ui;

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";
import "package:presentor_3d/src/studio/path_knob.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_studio/presentor_studio.dart";

import "../../presentor_launcher/test/knob_studio.dart";

const _home = Shot.page();

ShotPath _pathAt(double first, double second) => ShotPath(_home, [
  ShotLeg(first, 1, _home, name: "Door", id: "door"),
  ShotLeg(second, 1, _home, name: "Table", id: "table"),
]);

/// A space whose drawing keeps a picture of its own, as the sea or the sky of a
/// talk does, and whose camera goes along [plays]. Studio is given [declared],
/// the path as it is at another moment.
class _Scene extends Slide {
  _Scene({required this.declared, required this.plays});

  final ShotPath declared;
  final ShotPath plays;

  final _shore = ui.Path()
    ..moveTo(2, 3)
    ..lineTo(4, 5);

  late final Space room = Space(
    "room",
    behind: (read) =>
        (canvas, view) => canvas.drawPath(_shore, ui.Paint()),
    follows: Signal.derived(
      (signals) => plays.edited(signals.read(camera)).at(2),
      initialValue: plays.from,
    ),
  );

  late final Knob<PathEdits> camera = room.pathKnob("camera", declared);

  @override
  String get id => "One";

  @override
  List<StudioControl> get controls => [camera];

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("start", (ref) sync* {});
    yield ref.stage("next", (ref) sync* {});
  }
}

void main() {
  late TalkFolder folder;

  /// The start of each way of [path] in every version there is of the camera.
  List<List<double>> versionsOf(_Scene scene) {
    final kind = scene.camera.kind;
    final rows = StudioStore.read(folder.db, (store) => store.rows);
    List<double> startsOf(Object? saved) => [
      for (final leg
          in scene.plays
              .edited(saved == null ? const PathEdits() : kind.load(saved))
              .legs)
        leg.start,
    ];
    final conflict = rows.conflicts.singleOrNull;
    if (conflict == null) return [startsOf(folder.saved("camera"))];
    return [
      for (final version in conflict.versions)
        startsOf(StudioValue.json.load((version! as Map)["value"])),
    ];
  }

  testWidgets("a shot of a space with a drawing of its own is saved as the app "
      "saves it", (tester) async {
    folder = TalkFolder(background: true);
    addTearDown(folder.delete);
    final path = _pathAt(1, 4);
    final scene = _Scene(declared: path, plays: path);
    final studio = await tester.openControls(folder, [scene]);
    studio
        .editOf(scene.camera)
        .of(scene.camera)
        .set(path.timed(const PathEdits(), 0, const KnobSpan(3, 4)));
    await tester.pump();
    expect(tester.takeException(), isNull, reason: "It should just be saved");
    final isClosed = await tester.live(studio.close().then((_) => true));
    expect(isClosed, isTrue, reason: "Studio should close");
    expect(versionsOf(scene), [
      [3.0, 4.0],
    ], reason: "The move should be in the file");
  });

  for (final (name, declared, mine, theirs, expected) in [
    (
      "that cross where the path plays are a choice",
      _pathAt(1, 6),
      (0, const KnobSpan(3, 4)),
      (1, const KnobSpan(2, 3)),
      [
        [3.0, 4.0],
        [1.0, 2.0],
      ],
    ),
    (
      "that cross the other way around are a choice too",
      _pathAt(1, 6),
      (1, const KnobSpan(2, 3)),
      (0, const KnobSpan(3, 4)),
      [
        [1.0, 2.0],
        [3.0, 4.0],
      ],
    ),
    (
      "that only cross in the path as it was declared go together",
      _pathAt(1, 2),
      (0, const KnobSpan(3, 4)),
      (1, const KnobSpan(5, 6)),
      [
        [3.0, 5.0],
      ],
    ),
  ]) {
    testWidgets("two moves $name", (tester) async {
      folder = TalkFolder();
      addTearDown(folder.delete);
      final plays = _pathAt(1, 4);
      final scene = _Scene(declared: declared, plays: plays);
      PathEdits moved((int, KnobSpan) to) =>
          plays.timed(const PathEdits(), to.$1, to.$2);
      final studio = await tester.openControls(folder, [scene]);
      final edit = studio.editOf(scene.camera).of(scene.camera)
        ..change(moved(mine));
      await tester.pump();
      folder
        ..save("camera", scene.camera.kind.save(moved(theirs)))
        ..follow();
      await tester.pump();
      edit.done();
      await tester.pumpAndSettle();
      expect(
        versionsOf(scene),
        expected,
        reason: "A shot should only go on when someone put it there",
      );
      final cell = StudioSetting.knob.on("camera");
      final before = folder.read().settings.cells[cell];
      await studio.undo();
      await tester.pumpAndSettle();
      expect(
        folder.read().settings.cells[cell],
        scene.camera.kind.save(moved(theirs)),
        reason: "Undo should leave what the other one did",
      );
      await studio.redo();
      await tester.pumpAndSettle();
      expect(
        folder.read().settings.cells[cell],
        before,
        reason: "Redo should give it back",
      );
    });
  }
}
