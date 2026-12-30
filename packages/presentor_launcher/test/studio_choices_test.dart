import "dart:io";

import "package:flutter/gestures.dart";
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
final _both = StudioPanel(
  title: "Both",
  knobs: [_height, _ship],
  builder: (context, edit) => const SizedBox(height: 10),
);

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
      await press(tester, find.text("The other version"));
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
        [_bell(gain: -6), false, contains("Not changed")],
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
    await press(tester, find.text("The other version"));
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

    await press(tester, find.text("The other version"));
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
        [contains("Not chosen"), 1],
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
          "In use now",
          "Other version 1",
          "Other version 2",
        ])
          find.text(title).evaluate().length,
      ],
      [1, 1, 1],
      reason: "each version should have its card",
    );
    expect(
      find.textContaining("found 3 versions"),
      findsOne,
      reason: "the panel should say how many there are",
    );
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
      find.textContaining("what else you can choose: Volume of bell"),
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
      "2 stay open, 1 with more than one other version, 1 with one that does "
      "not fit any more",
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
          find.descendant(of: window, matching: find.textContaining("open.")),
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
