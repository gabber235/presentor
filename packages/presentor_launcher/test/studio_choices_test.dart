import "dart:convert";
import "dart:io";

import "package:flutter/gestures.dart";
import "package:flutter/rendering.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_selection.dart";
import "package:presentor_studio/presentor_studio.dart";

import "knob_studio.dart";

final _height = Knob.number("height", 40, min: 0, max: 90);
final _ship = Knob.text("ship", "Aurora");
final _label = Knob.position("label", const Offset(20, 100));
final _depth = Knob.number("depth", 5, min: 0, max: 9);
final _crew = Knob.rows("crew", [Knob.text("name", "")], const []);
final _both = StudioPanel(
  title: "Both",
  knobs: [_height, _ship],
  builder: (context, edit) => const SizedBox(height: 10),
);

/// How high each lamp hangs, by its name.
class _LampsKind extends KnobKind<Map<String, double>>
    with PartsKind<Map<String, double>> {
  const _LampsKind();

  @override
  Map<String, double> load(Object saved) => (saved as Map).cast();

  @override
  Map<String, Object?> save(Map<String, double> value) => value;

  @override
  SaidParts partsOf(Map<String, double> value) => (
    parts: [
      for (final MapEntry(key: name, value: height) in value.entries)
        (name: name, words: "Hangs at $height"),
    ],
    note: value.containsKey("bow") ? "Measured from the deck." : null,
  );

  @override
  Widget control(BuildContext context, KnobEdit<Map<String, double>> edit) =>
      const SizedBox();
}

final _lamps = Knob<Map<String, double>>("lamps", const {
  "bow": 1,
}, kind: const _LampsKind());

class _Page extends Slide {
  const _Page(this.controls);

  @override
  String get id => "One";

  @override
  final List<StudioControl> controls;

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => Stack(
      children: [
        Text("One ${ref.watch(_height)} ${ref.watch(_ship)}"),
        Positioned(
          left: ref.watch(_label).dx,
          top: ref.watch(_label).dy,
          child: const Text("Here"),
        ),
      ],
    ),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("start", (ref) sync* {
      yield wait(1.seconds);
    });
  }
}

final _bellSound = StudioSound(
  hash: "b" * 64,
  name: "bell",
  format: "wav",
  length: 2.seconds,
);

StudioClip _bell({double gain = 0, Duration offset = .zero}) => StudioClip(
  id: "bell",
  track: ClipTrack.sound,
  key: "One/start",
  sound: TalkSound(_bellSound),
  gain: gain,
  offset: offset,
);

/// What is open on the knob [name], with [versions], the first in use.
StudioConflict _onKnob(String name, List<Object?> versions) =>
    StudioConflict.between(
      versions,
      table: StudioTable.settings.name,
      key: [name, StudioSetting.knob.name],
      base: "40.0",
      column: SettingField.value.columnName,
    );

/// What is open on the volume of the bell.
StudioConflict _onGain(List<double> versions) => StudioConflict.between(
  versions,
  table: StudioTable.clips.name,
  key: const ["bell"],
  base: 0.0,
  column: ClipField.gain.columnName,
);

/// What is open on the bell as a whole, which another branch removed.
StudioConflict _onBell(StudioClip ours) => StudioConflict.between(
  [ours.toRow(), null],
  table: StudioTable.clips.name,
  key: const ["bell"],
  base: _bell().toRow(),
);

Finder _choice(Object name) =>
    find.byKey(ValueKey<(String, Object)>(("choose", name)));

void main() {
  late TalkFolder folder;

  setUp(() => folder = TalkFolder());
  tearDown(() => folder.delete());

  AppliedChange write(StudioChange change) {
    final store = StudioStore.open(folder.db);
    try {
      return store.apply(change);
    } finally {
      store.close();
    }
  }

  void leave(List<StudioConflict> conflicts) => write(
    StudioChange([
      for (final conflict in conflicts)
        RowEdit(StudioTable.conflicts, conflict.spot, conflict.toRow()),
    ]),
  );

  void heights(List<double> versions) {
    folder.save("height", versions.first);
    leave([
      _onKnob("height", [for (final version in versions) "$version"]),
    ]);
  }

  List<StudioConflict> open() =>
      StudioStore.read(folder.db, (store) => store.conflicts);

  Future<StudioController> openStudio(
    WidgetTester tester, [
    List<StudioControl>? controls,
  ]) => tester.openControls(folder, [
    _Page(controls ?? [_height, _ship, _label]),
  ], exports: true);

  ConflictVersion versionOf(
    StudioController studio,
    VersionOrigin origin, [
    StudioConflict? conflict,
  ]) => studio
      .versionsOf(conflict ?? studio.openConflict!)
      .firstWhere((version) => version.origin == origin);

  Future<void> press(WidgetTester tester, Finder found) async {
    await tester.ensureVisible(found);
    await tester.pumpAndSettle();
    await tester.tap(found);
    await tester.pump(500.ms);
    await tester.pumpAndSettle();
  }

  group("a version that is only looked at is never saved", () {
    testWidgets("with another setting of the same panel", (tester) async {
      folder.save("ship", "Aurora");
      leave([
        _onKnob("ship", const ['"Aurora"', '"Borealis"']),
      ]);
      final studio = await openStudio(tester, [_both]);
      await press(tester, find.text("Other version"));
      expect(
        find.textContaining("Borealis"),
        findsWidgets,
        reason: "the slide should show the version that was pressed",
      );

      final edit = studio.editOf(_both);
      edit.set(edit.value.having(_height, 50.0));
      await tester.pumpAndSettle();

      expect(
        [folder.saved("height"), folder.saved("ship"), open().length],
        [50.0, "Aurora", 1],
        reason: "only the height was changed",
      );
    });

    testWidgets("with the volume of a sound that is muted or moved", (
      tester,
    ) async {
      final pick = StudioClip(
        track: ClipTrack.pick,
        key: "One/start",
        sound: const AutoSound(),
        gain: -6,
      );
      write(StudioChange([RowEdit.clip(pick.id, pick)]));
      final volume = StudioConflict.between(
        const [-6.0, -9.0],
        table: StudioTable.clips.name,
        key: [pick.id],
        base: 0.0,
        column: ClipField.gain.columnName,
      );
      leave([volume]);
      final studio = await openStudio(tester);

      studio
        ..look(versionOf(studio, VersionOrigin.other))
        ..mutePick("One/start", muted: true);
      await tester.pumpAndSettle();

      final held = folder.read().clips.single;
      expect(
        [held.gain, held.muted, open()],
        [
          -6.0,
          true,
          [volume],
        ],
        reason: "muting should not save the volume that was looked at",
      );
    });

    testWidgets("nor what was made from it", (tester) async {
      write(StudioChange([RowEdit.clip("bell", _bell(gain: -6))]));
      leave([
        _onGain(const [-6, -9]),
      ]);
      final studio = await openStudio(tester);
      studio.look(versionOf(studio, VersionOrigin.other));
      final placed = studio.timeline.clips.single;
      expect(placed.clip.gain, -9, reason: "the timeline shows the other one");

      studio.setClip(placed.clip.copyWith(muted: true));
      await tester.pumpAndSettle();

      expect(
        [folder.read().clips.single, studio.looking, studio.toast],
        [_bell(gain: -6), false, contains("Preview closed.")],
        reason: "an edit of what was looked at should be refused and say so",
      );
    });
  });

  testWidgets("the first press beside the panel ends the look, and the next "
      "one works on what is there", (tester) async {
    heights([60, 80]);
    final studio = await openStudio(tester);
    final grip = tester.getCenter(
      find.descendant(of: gripOf("Label"), matching: find.byType(CustomPaint)),
    );
    await press(tester, find.text("Other version"));
    expect(find.text("One 80.0 Aurora"), findsOne, reason: "it is looked at");
    expect(
      studio.handled,
      isEmpty,
      reason: "a handle would change what is not saved",
    );

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    Future<void> drag() async {
      await mouse.down(grip);
      for (var step = 1; step <= 6; step++) {
        await mouse.moveTo(grip + Offset(8.0 * step, 4.0 * step));
        await tester.pump(16.ms);
      }
      await mouse.up();
      await tester.pumpAndSettle();
    }

    await drag();
    expect(
      [studio.lookedAt, folder.saved("label"), folder.saved("height")],
      [null, null, 60.0],
      reason: "the press should only end the look",
    );
    expect(find.text("One 60.0 Aurora"), findsOne, reason: "the slide is back");

    await drag();
    expect(
      [folder.saved("label"), folder.saved("height"), open().length],
      [isNotNull, 60.0, 1],
      reason: "the drag should move the label and choose nothing",
    );
    expect(studio.canUndo, isTrue, reason: "the drag is a step to undo");
  });

  testWidgets("a look ends when something else is selected or the keys go on", (
    tester,
  ) async {
    heights([60, 80]);
    final studio = await openStudio(tester);

    await press(tester, find.text("Other version"));
    studio.select(const SelectedStage("One/start"));
    await tester.pumpAndSettle();
    expect(
      [studio.lookedAt, find.text("One 60.0 Aurora").evaluate().length],
      [null, 1],
      reason: "without the panel the talk should show what the file holds",
    );

    studio.select(null);
    await tester.pumpAndSettle();
    for (var tab = 0; tab < 90 && !studio.looking; tab++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(studio.looking, isTrue, reason: "Tab should come to the version");
    for (var tab = 0; tab < 4; tab++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(
      studio.lookedAt,
      isNull,
      reason: "a field the keys go on to should change what the file holds",
    );
  });

  testWidgets("a file git puts in place ends the look", (tester) async {
    heights([60, 80]);
    final studio = await openStudio(tester);
    studio.look(versionOf(studio, VersionOrigin.other));
    await tester.pumpAndSettle();

    File(folder.db).deleteSync();
    StudioStore.create(folder.db)
      ..apply(
        StudioChange([RowEdit.cell(StudioSetting.knob.on("height"), 20.0)]),
      )
      ..close();
    folder.follow();
    await tester.pumpAndSettle();

    expect(
      [studio.lookedAt, studio.conflictCount],
      [null, 0],
      reason: "the version that was looked at is gone",
    );
    expect(
      find.text("One 20.0 Aurora"),
      findsOne,
      reason: "the slide should show the file that is there",
    );
  });

  for (final origin in [VersionOrigin.inUse, VersionOrigin.other]) {
    testWidgets("choosing ${origin.name} beside a value nobody saw chooses "
        "nothing", (tester) async {
      heights([60, 80]);
      final studio = await openStudio(tester);
      final seen = versionOf(studio, origin);
      folder.save("height", 70.0);

      await studio.choose(seen);
      await tester.pumpAndSettle();

      expect(
        [folder.saved("height"), open().single.versions],
        [
          70.0,
          ["60.0", "80.0"],
        ],
        reason: "what was saved should be what was seen, or nothing",
      );
      expect(
        [for (final one in studio.versionsOf(studio.openConflict!)) one.side],
        ["70.0", "60.0", "80.0"],
        reason: "the choice should be open again with the new value",
      );
      expect(
        [studio.toast, find.text("One 70.0 Aurora").evaluate().length],
        [contains("Choose again."), 1],
        reason: "it should be said, and the slide should show the new value",
      );
    });
  }

  testWidgets("a value and its choice are undone and done again together", (
    tester,
  ) async {
    heights([60, 80]);
    final studio = await openStudio(tester);
    await studio.choose(versionOf(studio, VersionOrigin.other));
    await studio.undo();
    folder.save("height", 70.0);

    await studio.redo();
    await tester.pumpAndSettle();

    expect(
      [folder.saved("height"), open().length],
      [70.0, 1],
      reason: "a redo that leaves the value should leave its choice open",
    );
  });

  testWidgets("a choice during a drag leaves nobody's work out", (
    tester,
  ) async {
    heights([60, 80]);
    final studio = await openStudio(tester);
    final edit = studio.editOf(_height);
    edit.change(edit.value.having(_height, 45.0));
    await tester.pump();

    await studio.choose(versionOf(studio, VersionOrigin.other));
    await tester.pumpAndSettle();

    expect(
      [folder.saved("height"), open().length],
      [45.0, 1],
      reason: "the choice was made beside a value that had changed",
    );
  });

  testWidgets("every version of several merges can be chosen", (tester) async {
    heights([60, 80, 90]);
    final studio = await openStudio(tester);

    expect(
      [
        for (final title in [
          "Current version",
          "Other version 1",
          "Other version 2",
        ])
          find.text(title).evaluate().length,
      ],
      [1, 1, 1],
      reason: "each version should have its card",
    );
    expect(
      find.text("Point to a version or use Tab to preview it."),
      findsOne,
      reason: "the panel should say how to see each",
    );
    studio.togglePlay();
    await tester.pump();
    expect(
      find.text("Pause to preview the versions."),
      findsOne,
      reason: "nothing can be tried while the talk plays",
    );
    studio.togglePlay();
    await tester.pumpAndSettle();
    await press(tester, _choice((VersionOrigin.other, 2)));
    expect(
      [folder.saved("height"), open().length],
      [90.0, 0],
      reason: "the last version should be there to take",
    );
    await studio.undo();
    await tester.pumpAndSettle();
    expect(open().single.versions, [
      "60.0",
      "80.0",
      "90.0",
    ], reason: "undo should open every version again");
  });

  testWidgets("a recording is not to be stopped to compare versions", (
    tester,
  ) async {
    heights([60, 80]);
    final studio = await openStudio(tester);
    expect(
      await studio.startRecording("One/start"),
      isTrue,
      reason: "the microphone should start",
    );
    await tester.pump();
    expect(
      find.text("You can compare versions after recording."),
      findsOne,
      reason: "the choice can wait",
    );
    await studio.stopRecording();
    await tester.pumpAndSettle();
  });

  testWidgets("a choice that removes a sound says first what goes with it", (
    tester,
  ) async {
    final ours = _bell(gain: -6);
    write(StudioChange([RowEdit.clip("bell", ours)]));
    final (volume, whole) = (_onGain(const [-6, -9]), _onBell(ours));
    leave([volume, whole]);
    final studio = await openStudio(tester);
    studio.openToChoose(whole);
    await tester.pumpAndSettle();

    expect(
      find.textContaining("This also clears the choice for Volume of bell."),
      findsOne,
      reason: "the version without the sound ends the choice of its volume",
    );
    await press(tester, _choice(VersionOrigin.inUse));
    expect(open(), [volume], reason: "keeping the sound settles only that");

    await studio.undo();
    studio.openToChoose(whole);
    await tester.pumpAndSettle();
    await press(tester, _choice(VersionOrigin.other));
    expect(
      [folder.read().clips.length, open().length],
      [0, 0],
      reason: "what was said should have happened",
    );
    await studio.undo();
    await tester.pumpAndSettle();
    expect(
      [folder.read().clips, open()],
      [
        [ours],
        unorderedEquals([volume, whole]),
      ],
      reason: "one undo should bring back the sound and both choices",
    );
  });

  testWidgets("all at once says what stays open and why, and opens it", (
    tester,
  ) async {
    write(StudioChange([RowEdit.clip("bell", _bell(gain: -6))]));
    folder
      ..save("height", 60.0)
      ..save("ship", "Aurora");
    leave([
      _onKnob("height", const ["60.0", "80.0"]),
      _onKnob("ship", const ['"Aurora"', '"Borealis"', '"Calypso"']),
      _onGain(const [-6, -9]),
    ]);
    write(StudioChange([RowEdit.clip("bell", null)]));
    final studio = await openStudio(tester);

    await press(
      tester,
      find.byKey(const ValueKey(("every", VersionOrigin.other))),
    );

    expect(
      [folder.saved("height"), folder.saved("ship"), open().length],
      [80.0, "Aurora", 2],
      reason: "only what has one other version that fits should be taken",
    );
    expect(
      studio.toast,
      "2 choices left. One has 3 or more versions. The other has an "
      "unavailable version.",
      reason: "it should say how many are left and why",
    );
    expect(
      open(),
      contains(studio.openConflict),
      reason: "the first one left should be open",
    );
    await studio.undo();
    await tester.pumpAndSettle();
    expect(
      [folder.saved("height"), open().length],
      [60.0, 3],
      reason: "all at once is one step",
    );
  });

  testWidgets("a value of a sound that is gone says so", (tester) async {
    write(StudioChange([RowEdit.clip("bell", _bell(gain: -6))]));
    leave([
      _onGain(const [-6, -9]),
    ]);
    write(StudioChange([RowEdit.clip("bell", null)]));
    await openStudio(tester);

    expect(
      [
        find.text("Removed").evaluate().length,
        find.byTooltip("Listen to this version").evaluate().length,
      ],
      [1, 0],
      reason: "a removed sound has no volume and nothing to hear",
    );
  });

  testWidgets("a choice that cannot be saved stays open", (tester) async {
    heights([60, 80]);
    final studio = await openStudio(tester);
    void writable({required bool yes}) => Process.runSync("chmod", [
      ...["-R", if (yes) "u+w" else "a-w", folder.path],
    ]);
    addTearDown(() => writable(yes: true));

    writable(yes: false);
    await studio.choose(versionOf(studio, VersionOrigin.other));
    await tester.pumpAndSettle();
    expect(
      [studio.error, studio.conflictCount, studio.canUndo, studio.toast],
      [isNotNull, 1, false, null],
      reason: "it should say why, and ask again",
    );
    expect(
      find.text("One 60.0 Aurora"),
      findsOne,
      reason: "the slide should show what the file holds",
    );

    writable(yes: true);
    await studio.choose(versionOf(studio, VersionOrigin.other));
    await tester.pumpAndSettle();
    expect(
      [folder.saved("height"), open().length],
      [80.0, 0],
      reason: "the same choice should be saved once it can be",
    );
  }, skip: Platform.isWindows);

  testWidgets("dragging a sound on the timeline leaves the choice of its "
      "volume open", (tester) async {
    write(StudioChange([RowEdit.clip("bell", _bell(gain: -6))]));
    final volume = _onGain(const [-6, -9]);
    leave([volume]);
    final studio = await openStudio(tester);
    studio.look(versionOf(studio, VersionOrigin.other));
    await tester.pumpAndSettle();
    final block = find.byKey(const ValueKey("clip:bell:One/start"));

    for (final (round, offset) in [(1, Duration.zero), (2, null)]) {
      await tester.dragFrom(
        tester.getCenter(block),
        const Offset(60, 0),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      final held = folder.read().clips.single;
      expect(
        [held.gain, held.offset, open()],
        [
          -6.0,
          offset ?? greaterThan(Duration.zero),
          [volume],
        ],
        reason: "drag $round should save no volume that was only looked at",
      );
    }
  });

  bool isBordered(WidgetTester tester, Object name) => tester
      .widgetList<Material>(
        find.ancestor(of: _choice(name), matching: find.byType(Material)),
      )
      .map((material) => material.shape)
      .whereType<RoundedRectangleBorder>()
      .any((shape) => shape.side != BorderSide.none);

  Future<TestGesture> pointAt(WidgetTester tester, Finder found) async {
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(found));
    await tester.pumpAndSettle();
    return mouse;
  }

  /// Whether the panel has [words] where a person can read them, not cut off.
  bool isRead(WidgetTester tester, String words) => tester
      .renderObjectList<RenderParagraph>(
        find.descendant(
          of: find.byKey(const ValueKey("studio_conflict")),
          matching: find.byType(RichText),
        ),
      )
      .any((paragraph) {
        final at = paragraph.text.toPlainText().indexOf(words);
        if (at < 0) return false;
        final last = at + words.length;
        return paragraph
            .getBoxesForSelection(
              TextSelection(baseOffset: last - 1, extentOffset: last),
            )
            .any((box) => box.bottom <= paragraph.size.height + 1);
      });

  void removeBell() => write(StudioChange([RowEdit.clip("bell", null)]));

  testWidgets("only a version that is shown has the border", (tester) async {
    write(StudioChange([RowEdit.clip("bell", _bell(gain: -6))]));
    leave([
      _onGain(const [-6, -9]),
    ]);
    removeBell();
    final studio = await openStudio(tester);

    await pointAt(tester, _choice(VersionOrigin.other));

    expect(studio.looking, isFalse, reason: "nothing can hold that version");
    expect(
      [
        for (final origin in [
          VersionOrigin.inUse,
          VersionOrigin.before,
          VersionOrigin.other,
        ])
          isBordered(tester, origin),
      ],
      [true, false, false],
      reason: "the timeline keeps showing what is in use",
    );
    expect(
      find.text("No preview"),
      findsNWidgets(2),
      reason: "a version that cannot be shown should say so",
    );
  });

  testWidgets("a preview of a setting the slide does not read says that it "
      "changes nothing", (tester) async {
    folder
      ..save("depth", 5.0)
      ..save("height", 60.0);
    final (depth, height) = (
      _onKnob("depth", const ["5.0", "7.0"]),
      _onKnob("height", const ["60.0", "80.0"]),
    );
    leave([depth, height]);
    final studio = await openStudio(tester, [_height, _depth]);

    for (final (conflict, said) in [
      (depth, findsOne),
      (height, findsNothing),
    ]) {
      studio.openToChoose(conflict);
      await tester.pumpAndSettle();
      final mouse = await pointAt(tester, _choice(VersionOrigin.other));
      expect(studio.looking, isTrue, reason: "the version should be shown");
      expect(
        find.text("No change here now"),
        said,
        reason: "${conflict.key.first} should say what can be seen of it",
      );
      await mouse.removePointer();
      await tester.pumpAndSettle();
    }
  });

  testWidgets("the other version of all is off where it would change nothing", (
    tester,
  ) async {
    write(StudioChange([RowEdit.clip("bell", _bell(gain: -6))]));
    folder.save("ship", "Aurora");
    leave([
      _onKnob("ship", const ['"Aurora"', '"Borealis"', '"Calypso"']),
      _onGain(const [-6, -9]),
    ]);
    removeBell();
    await openStudio(tester);
    bool isOn(VersionOrigin origin) => tester
        .widget<TextButton>(find.byKey(ValueKey(("every", origin))))
        .enabled;

    expect(
      [isOn(VersionOrigin.other), isOn(VersionOrigin.inUse)],
      [false, true],
      reason:
          "one has two other versions, and that of the other cannot be used",
    );

    folder.save("height", 60.0);
    leave([
      _onKnob("height", const ["60.0", "80.0"]),
    ]);
    folder.follow();
    await tester.pumpAndSettle();
    expect(
      isOn(VersionOrigin.other),
      isTrue,
      reason: "there is one other version to take now",
    );
  });

  testWidgets("all at once counts only what is still open afterwards", (
    tester,
  ) async {
    final ours = _bell(gain: -6);
    write(
      StudioChange([RowEdit.clip("bell", ours.copyWith(key: "Old/start"))]),
    );
    folder.save("ship", "Aurora");
    leave([
      _onGain(const [-6, -9, -12]),
      _onBell(ours),
      _onKnob("ship", const ['"Aurora"', '"Borealis"', '"Calypso"']),
    ]);
    final studio = await openStudio(tester);
    expect(studio.conflicts.map((one) => one.column).take(2), [
      "gain_db",
      null,
    ], reason: "the volume should be passed before the sound goes");

    await studio.chooseEvery(VersionOrigin.other);
    await tester.pumpAndSettle();

    expect(
      [folder.read().clips.length, open().length, studio.toast],
      [0, 1, "1 choice left. It has 3 or more versions."],
      reason: "the volume went with the sound",
    );
  });

  testWidgets("nothing a person reads names a stored id, hash or key", (
    tester,
  ) async {
    write(StudioChange([RowEdit.clip("bell", _bell(gain: -6))]));
    StudioNote note(List<String> sounds) => StudioNote(
      id: "1",
      key: StudioClip.fixed,
      clip: "bell",
      before: jsonEncode(_bell(gain: -3).toRow()),
      sounds: sounds,
    );
    final kept = note([_bellSound.hash]).toRow();
    write(
      StudioChange([
        RowEdit(StudioTable.notes, const ["1"], kept),
      ]),
    );
    final onNote = StudioConflict.between(
      [
        kept,
        {
          ...note([_bellSound.hash, "c" * 64]).toRow(),
          "key": "One/start",
          "clip": null,
          "before": StudioNote.nothing,
        },
      ],
      table: StudioTable.notes.name,
      key: const ["1"],
      base: null,
    );
    leave([onNote]);
    final studio = await openStudio(tester);

    String said() => [
      for (final text in tester.widgetList<RichText>(
        find.descendant(
          of: find.byKey(const ValueKey("studio_conflict")),
          matching: find.byType(RichText),
        ),
      ))
        text.text.toPlainText(),
    ].join("\n");
    expect(
      said(),
      allOf(
        isNot(anyOf(contains("bbbb"), contains("cccc"), contains("/time"))),
        isNot(anyOf(contains("gain_db"), contains("{"))),
        contains("bell, Volume -3dB"),
      ),
      reason: "a sound has a name, and what was there before its own words",
    );
    expect(studio.toast, isNull, reason: "nothing was said yet");
  });

  testWidgets("a message names a choice as the panel does", (tester) async {
    heights([60, 80]);
    final studio = await openStudio(tester);
    await studio.choose(versionOf(studio, VersionOrigin.other));
    folder.save("height", 70.0);

    await studio.undo();
    await tester.pumpAndSettle();

    expect(
      studio.toast,
      allOf(contains("Height"), isNot(contains("[")), isNot(contains("knob"))),
      reason: "a person knows the setting by its name",
    );
  });

  testWidgets("a message says what changed as the screen does", (tester) async {
    write(StudioChange([RowEdit.clip("bell", _bell())]));
    final studio = await openStudio(tester);
    final hold = StudioSetting.hold.on("One/start");
    StudioLayer held(Duration time) =>
        StudioLayer(Overrides({hold: time}), const []);
    final bell = _bell(gain: -3);

    for (final (change, said) in [
      (
        held(2.seconds).changeTo(held(3500.ms)),
        "hold of start 00:02.000 → 00:03.500",
      ),
      (StudioChange([RowEdit.cell(hold, 2.seconds)]), "hold of start"),
      (
        StudioChange([
          RowEdit.clipFields(bell, {ClipField.gain}, were: _bell(gain: -9)),
        ]),
        "volume of bell -9dB → -3dB",
      ),
      (
        StudioChange([
          RowEdit.clip("gone", null),
          RowEdit.cell(StudioSetting.knob.on("height"), 60.0),
        ]),
        "a removed clip and 1 more",
      ),
    ]) {
      expect(
        studio.describeChange(change),
        said,
        reason: "it should name what is on screen, never a key or an id",
      );
    }
  });

  group("a value with parts", () {
    Finder inCard(String title) => find.descendant(
      of: find
          .ancestor(of: find.text(title), matching: find.byType(Material))
          .first,
      matching: find.byType(Text),
    );
    List<String?> said(WidgetTester tester, String title) => [
      for (final text in tester.widgetList<Text>(inCard(title))) text.data,
    ];
    Future<void> choose(WidgetTester tester, List<Map<String, double>> all) {
      folder.save("lamps", all.first);
      leave([
        _onKnob("lamps", [for (final one in all) jsonEncode(one)]),
      ]);
      return openStudio(tester, [_lamps]);
    }

    testWidgets("has each under its own name, and its note once", (
      tester,
    ) async {
      await choose(tester, [
        {"bow": 1, "mast": 2},
        {"bow": 1, "mast": 3},
      ]);
      expect(
        said(tester, "Current version"),
        containsAllInOrder([
          "bow",
          "Hangs at 1.0",
          "mast",
          "Hangs at 2.0",
          "Measured from the deck.",
        ]),
        reason: "nobody should have to take a line apart",
      );
      expect(
        said(tester, "Other version"),
        containsAllInOrder(["bow", "Hangs at 1.0", "mast", "Hangs at 3.0"]),
        reason: "the same part should be at the same place",
      );
    });

    testWidgets("has those that differ first where there are many", (
      tester,
    ) async {
      Map<String, double> lamps(double last) => {
        for (final name in ["a", "b", "c", "d"]) name: 1,
        "last": last,
      };
      await choose(tester, [lamps(1), lamps(2)]);
      expect(
        said(tester, "Other version"),
        allOf(
          containsAllInOrder(["last", "Hangs at 2.0", "Show all"]),
          isNot(contains("a")),
        ),
        reason: "the difference should not be below what is the same",
      );
      await press(
        tester,
        find.descendant(
          of: find
              .ancestor(
                of: find.text("Other version"),
                matching: find.byType(Material),
              )
              .first,
          matching: find.text("Show all"),
        ),
      );
      expect(
        said(tester, "Other version"),
        containsAllInOrder(["a", "b", "c", "d", "last", "Show less"]),
        reason: "the whole of it should be there on request",
      );
    });
  });

  group("a long value shows what sets it apart", () {
    final same = "The ship leaves the harbour before the tide turns. " * 12;

    testWidgets("in a text, and all of it on request", (tester) async {
      final [north, south] = [
        for (final way in ["north", "south"]) "${same}It sails $way.",
      ];
      folder.save("ship", north);
      leave([
        _onKnob("ship", [jsonEncode(north), jsonEncode(south)]),
      ]);
      await openStudio(tester);

      expect(
        [isRead(tester, "north"), isRead(tester, "south")],
        [true, true],
        reason: "nobody can choose between two texts that look the same",
      );
      expect(
        find.text("Show all"),
        findsNWidgets(2),
        reason: "each text should say that there is more",
      );
      await press(tester, find.text("Show all").first);
      expect(
        [
          for (final paragraph in tester.renderObjectList<RenderParagraph>(
            find.descendant(
              of: find.byKey(const ValueKey("studio_conflict")),
              matching: find.byType(RichText),
            ),
          ))
            if (paragraph.text.toPlainText() == north)
              paragraph.didExceedMaxLines,
        ],
        [false],
        reason: "the whole text should be there to read",
      );
      expect(open(), hasLength(1), reason: "reading it chooses nothing");
    });

    testWidgets("in the cells of a list", (tester) async {
      List<Map<String, String>> crew(String way) => [
        {"name": "${same}It sails $way."},
      ];
      folder.save("crew", crew("north"));
      leave([
        _onKnob("crew", [jsonEncode(crew("north")), jsonEncode(crew("south"))]),
      ]);
      await openStudio(tester, [_height, _crew]);

      expect(
        [isRead(tester, "north"), isRead(tester, "south")],
        [true, true],
        reason: "a cell that differs should not be cut off",
      );
    });
  });

  testWidgets("a small window says how many versions are below, and goes "
      "there", (tester) async {
    heights([60, 80, 90]);
    await tester.openControls(folder, [
      _Page([_height]),
    ], size: const Size(1200, 600));
    final more = find.byKey(const ValueKey("versions_below"));
    bool isIn(Object name) =>
        find.byKey(const ValueKey("studio_inspector")).evaluate().isNotEmpty &&
        tester
            .getRect(find.byKey(const ValueKey("studio_inspector")))
            .contains(tester.getCenter(_choice(name)));

    for (var left = 2; left > 0; left--) {
      expect(
        find.descendant(
          of: more,
          matching: find.text(
            left == 1 ? "1 more version below" : "$left more versions below",
          ),
        ),
        findsOne,
        reason: "nobody would know of the $left below otherwise",
      );
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(
        isIn((VersionOrigin.other, 3 - left)),
        isTrue,
        reason: "a press should show the next one",
      );
    }
    expect(more, findsNothing, reason: "every version has been in view");
    expect(open(), hasLength(1), reason: "looking around chooses nothing");
  });

  group("the export window", () {
    final line = find.byKey(const ValueKey("export_choices"));
    final start = find.byKey(const ValueKey("export_start"));
    final window = find.byKey(const ValueKey("studio_export_dialog"));
    final three = [
      _onKnob("height", const ["60.0", "80.0"]),
      _onKnob("ship", const ['"Aurora"', '"Borealis"']),
      _onKnob("label", const ['{"x":20,"y":100}', '{"x":60,"y":40}']),
    ];

    void settle(List<StudioConflict> conflicts) => write(
      StudioChange([
        for (final conflict in conflicts)
          RowEdit(StudioTable.conflicts, conflict.spot, null),
      ]),
    );

    Future<void> openExport(WidgetTester tester) =>
        press(tester, find.byKey(const ValueKey("studio_export")));

    testWidgets("says how many choices are open, and follows them", (
      tester,
    ) async {
      await openStudio(tester);
      await openExport(tester);
      Rect at(Finder found) => tester.getRect(found);
      final without = (at(window), at(start));
      expect(line, findsNothing, reason: "there is nothing to choose");

      Future<void> follow(String? said) async {
        folder.follow();
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: window,
            matching: find.textContaining("in this talk."),
          ),
          said == null ? findsNothing : findsOne,
          reason: "it should be one line, or none",
        );
        if (said != null) {
          expect(
            find.descendant(of: line, matching: find.text(said)),
            findsOne,
            reason: "it should count what is open now",
          );
        }
      }

      leave(three);
      await follow(
        "3 choices left in this talk. The video uses the current versions.",
      );
      settle(three.sublist(1));
      await follow(
        "1 choice left in this talk. The video uses the current version.",
      );
      settle([three.first]);
      await follow(null);
      expect(
        (at(window), at(start)),
        without,
        reason: "it should leave no empty space behind",
      );
    });

    for (final (how, go) in [
      ("a press", (WidgetTester tester) => tester.tap(line)),
      (
        "the keyboard",
        (WidgetTester tester) async {
          for (var tab = 0; tab < 40; tab++) {
            final text = find.descendant(of: line, matching: find.byType(Text));
            if (Focus.of(tester.element(text)).hasPrimaryFocus) break;
            await tester.sendKeyEvent(LogicalKeyboardKey.tab);
            await tester.pump();
          }
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        },
      ),
    ]) {
      testWidgets("opens the first choice on $how", (tester) async {
        leave(three);
        final studio = await openStudio(tester);
        studio.openToChoose(studio.conflicts.last);
        await openExport(tester);
        expect(
          tester.getSemantics(line),
          isSemantics(isButton: true, hasTapAction: true),
          reason: "it should be told that it can be pressed",
        );

        await go(tester);
        await tester.pumpAndSettle();

        expect(window, findsNothing, reason: "the window should make place");
        expect(
          (studio.openConflict, studio.conflictCount),
          (studio.conflicts.first, 3),
          reason: "it should open the first, and choose nothing",
        );
        expect(
          find.byKey(const ValueKey("studio_conflict")).hitTestable(),
          findsOne,
          reason: "the versions should be there to choose from",
        );
      });
    }
  });
}
