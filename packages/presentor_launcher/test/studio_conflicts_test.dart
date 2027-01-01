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
import "merged_studio.dart";
import "studio_fakes.dart";

final _height = Knob.number("height", 40, min: 0, max: 90, unit: "°");
final _sky = Knob.color("sky", const Color(0xFF204060));
final _label = Knob.position("label", const Offset(20, 100));
final _ship = Knob.text("ship", "Aurora");
final _team = Knob.text("team", "");
final _points = Knob.integer("points", 0);
final _scores = Knob.rows("scores", [_team, _points], const []);

class _Page extends Slide {
  const _Page(this.id, [this.controls = const []]);

  @override
  final String id;

  @override
  final List<StudioControl> controls;

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => ColoredBox(
      color: ref.watch(_sky),
      child: Stack(
        children: [
          Text("$id ${ref.watch(_height)} ${ref.watch(_ship)}"),
          Positioned(
            left: ref.watch(_label).dx,
            top: ref.watch(_label).dy,
            child: Column(
              children: [
                for (final row in ref.watch(_scores))
                  Text("${row.read(_team)} ${row.read(_points)}"),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("start", (ref) sync* {
      yield wait(1.seconds);
    });
  }
}

final _slides = [
  _Page("One", [_height, _sky, _label]),
  _Page("Two", [_scores]),
];

StudioChange _knob(Knob<Object> knob, Object? value) =>
    StudioChange([RowEdit.cell(StudioSetting.knob.on(knob.name), value)]);

final _sound = StudioSound(
  hash: "b" * 64,
  name: "bell",
  format: "wav",
  length: 2.seconds,
);

StudioClip _bell({double gain = 0}) => StudioClip(
  id: "bell",
  track: ClipTrack.sound,
  key: "Two/start",
  sound: TalkSound(_sound),
  gain: gain,
);

List<List<Object>> _rows(Map<String, int> points) => [
  for (final MapEntry(:key, :value) in points.entries) [key, value],
];

List<Map<String, Object>> _scored(Map<String, int> points) => [
  for (final [team, value] in _rows(points)) {"team": team, "points": value},
];

final _hold = StudioSetting.hold.on("One/start");

void _base(StudioStore store) => store
  ..apply(_knob(_height, 40.0))
  ..apply(_knob(_scores, _scored({"Red": 1, "Green": 2, "Blue": 3, "Pink": 4})))
  ..apply(StudioChange([RowEdit.cell(_hold, 3.seconds)]))
  ..apply(StudioChange([RowEdit.clip("bell", _bell())]));

/// Changes everything a merge can leave two versions of on this branch.
void _mine(StudioStore store) => store
  ..apply(_knob(_height, 60.0))
  ..apply(_knob(_sky, "#FF0000"))
  ..apply(_knob(_scores, _scored({"Red": 5, "Green": 2, "Blue": 3, "Pink": 4})))
  ..apply(StudioChange([RowEdit.cell(_hold, 4.seconds)]))
  ..apply(StudioChange([RowEdit.clip("bell", _bell(gain: -6))]));

/// Changes the same on the other one, and removes the sound.
void _other(StudioStore store) => store
  ..apply(_knob(_height, 80.0))
  ..apply(_knob(_sky, "#00FF00"))
  ..apply(_knob(_scores, _scored({"Red": 1, "Green": 9, "Blue": 3, "Cyan": 7})))
  ..apply(StudioChange([RowEdit.cell(_hold, 5.seconds)]))
  ..apply(StudioChange([RowEdit.clip("bell", null)]));

void _heightOnly(StudioStore store, double height) =>
    store.apply(_knob(_height, height));

final _button = find.byKey(const ValueKey("studio_conflicts"));
final _panel = find.byKey(const ValueKey("studio_conflict"));

Finder _choice(Object name) =>
    find.byKey(ValueKey<(String, Object)>(("choose", name)));

void main() {
  late StudioGit git;
  late TalkFolder folder;

  setUpAll(() => git = StudioGit());
  tearDownAll(() => git.delete());
  setUp(() => folder = TalkFolder());
  tearDown(() => folder.delete());

  void meet({bool rebase = false}) => git.meet(
    folder.path,
    base: _base,
    ours: _mine,
    theirs: _other,
    rebase: rebase,
  );

  void meetOnHeight({bool rebase = false}) => git.meet(
    folder.path,
    base: _base,
    ours: (store) => _heightOnly(store, 60),
    theirs: (store) => _heightOnly(store, 80),
    rebase: rebase,
  );

  List<StudioConflict> open() =>
      StudioStore.read(folder.db, (store) => store.conflicts);

  Future<StudioController> openStudio(WidgetTester tester) =>
      tester.openControls(folder, _slides, talk: [_ship]);

  Future<void> choose(WidgetTester tester, VersionOrigin origin) async {
    await tester.ensureVisible(_choice(origin));
    await tester.pumpAndSettle();
    await tester.tap(_choice(origin));
    await tester.pump(500.ms);
    await tester.pumpAndSettle();
  }

  Future<TestGesture> pointAt(WidgetTester tester, Finder found) async {
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(found));
    await tester.pumpAndSettle();
    return mouse;
  }

  testWidgets("a talk without conflicts shows nothing of them", (tester) async {
    await openStudio(tester);

    expect(
      (_button.evaluate().length, _panel.evaluate().length),
      (0, 0),
      reason: "nothing should ask for a choice there is not",
    );
  });

  testWidgets("every kind of conflict of a git merge is named with its place "
      "and its versions", (tester) async {
    meet();
    final studio = await openStudio(tester);

    expect(
      {
        for (final conflict in studio.conflicts)
          studio.describe(conflict): [
            for (final version in studio.versionsOf(conflict)) version.origin,
          ],
      },
      {
        for (final named in [
          (what: "Height", where: "Slide One"),
          (what: "Sky", where: "Slide One"),
          (what: "Hold of start", where: "Slide One, stage start"),
          (what: "Scores", where: "Slide Two"),
          (what: "bell", where: "Slide Two, stage start"),
        ])
          named: [VersionOrigin.inUse, VersionOrigin.other],
      },
      reason: "each should say what it is, where, and offer two versions",
    );
    expect(
      find.descendant(of: _button, matching: find.text("5 to choose")),
      findsOne,
      reason: "the top bar should say how many are left",
    );
  });

  testWidgets("pointing at a version shows it on the slide and saves nothing", (
    tester,
  ) async {
    meetOnHeight();
    final studio = await openStudio(tester);
    expect(find.text("One 60.0 Aurora"), findsOne, reason: "ours is in use");

    final mouse = await pointAt(tester, _choice(VersionOrigin.other));
    expect(
      find.text("One 80.0 Aurora"),
      findsOne,
      reason: "the slide should show the other version",
    );
    expect(
      (folder.saved("height"), open().length, studio.canUndo),
      (60.0, 1, false),
      reason: "looking should leave the file and the undo steps as they are",
    );

    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(
      find.text("One 60.0 Aurora"),
      findsOne,
      reason: "the slide should go back when the pointer leaves",
    );
  });

  testWidgets("only the version on the slide has a border, and nothing moves "
      "for it", (tester) async {
    meet();
    final studio = await openStudio(tester);
    studio.openToChoose(
      studio.conflicts.singleWhere((one) => one.key.first == _height.name),
    );
    await tester.pumpAndSettle();
    List<bool> bordered() => [
      for (final origin in [VersionOrigin.inUse, VersionOrigin.other])
        tester
            .widgetList<Material>(
              find.ancestor(
                of: _choice(origin),
                matching: find.byType(Material),
              ),
            )
            .map((material) => material.shape)
            .whereType<RoundedRectangleBorder>()
            .any((shape) => shape.side != BorderSide.none),
    ];
    List<Rect> places() => [
      for (final text
          in find
              .descendant(
                of: find.byKey(const ValueKey("studio_inspector")),
                matching: find.byType(Text),
              )
              .evaluate())
        tester.getRect(find.byWidget(text.widget)),
    ];
    expect(bordered(), [true, false], reason: "the slide shows what is in use");
    final before = places();

    await pointAt(tester, _choice(VersionOrigin.other));
    expect(bordered(), [
      false,
      true,
    ], reason: "the border should go to the version now on the slide");
    expect(places(), before, reason: "no text should move with the border");
  });

  testWidgets("the keys reach a version and show it on the slide", (
    tester,
  ) async {
    meetOnHeight();
    await openStudio(tester);
    bool focused() => Focus.of(
      tester.element(
        find.descendant(
          of: _choice(VersionOrigin.other),
          matching: find.text("Use this"),
        ),
      ),
    ).hasPrimaryFocus;
    for (var tab = 0; tab < 60 && !focused(); tab++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(focused(), isTrue, reason: "Tab should come to the button");
    expect(
      find.text("One 80.0 Aurora"),
      findsOne,
      reason: "the version in focus should show on the slide",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(500.ms);
    await tester.pumpAndSettle();
    expect(folder.saved("height"), 80.0, reason: "Enter should choose it");
  });

  testWidgets("the keys go through the whole panel before they leave it", (
    tester,
  ) async {
    meetOnHeight();
    await tester.openControls(folder, [
      _Page("One", [
        _height,
        for (var index = 0; index < 12; index++)
          Knob.number("extra$index", 1, min: 0, max: 9),
      ]),
    ], size: const Size(1600, 1000));
    final panel = tester.element(
      find.byKey(const ValueKey("studio_inspector")),
    );
    bool inPanel() {
      var found = false;
      FocusManager.instance.primaryFocus?.context?.visitAncestorElements((one) {
        found = one == panel;
        return !found;
      });
      return found;
    }

    Future<int> tabWhile(bool Function() here) async {
      var stops = 0;
      for (; stops < 200 && here(); stops++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      return stops;
    }

    await tabWhile(() => !inPanel());
    final first = await tabWhile(inPanel);
    await tabWhile(() => !inPanel());
    final second = await tabWhile(inPanel);

    expect(first, greaterThan(26), reason: "every setting has two stops");
    expect(second, first, reason: "each round should stop at the same places");
  });

  testWidgets("choosing saves at once, and one undo opens the choice again", (
    tester,
  ) async {
    meetOnHeight();
    final studio = await openStudio(tester);

    await choose(tester, VersionOrigin.other);
    expect(
      (folder.saved("height"), open().length, _button.evaluate().length),
      (80.0, 0, 0),
      reason: "the version should be saved and nothing should ask any more",
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.pumpAndSettle();
    expect(
      (folder.saved("height"), open().length, _panel.evaluate().length),
      (60.0, 1, 1),
      reason: "one undo should bring back the value and the choice",
    );
    expect(studio.canUndo, isFalse, reason: "a choice is one step");

    await choose(tester, VersionOrigin.inUse);
    expect(
      (folder.saved("height"), open().length),
      (60.0, 0),
      reason: "keeping what is in use should settle it as well",
    );
  });

  testWidgets("a value changed while its choice is open keeps the other "
      "version", (tester) async {
    meetOnHeight();
    final studio = await openStudio(tester);

    studio.editOf(_height).set(KnobValues.saved([_height], (_) => 10));
    await tester.pumpAndSettle();

    expect(folder.saved("height"), 10, reason: "the edit should be saved");
    expect(
      [
        for (final version in studio.versionsOf(studio.openConflict!))
          (version.origin, version.side),
      ],
      [
        (VersionOrigin.inUse, "10.0"),
        (VersionOrigin.before, "60.0"),
        (VersionOrigin.other, "80.0"),
      ],
      reason: "both versions of the merge should still be there to choose",
    );
    await choose(tester, VersionOrigin.other);
    expect(
      (folder.saved("height"), open().length),
      (80.0, 0),
      reason: "the other version should still be there to take",
    );
  });

  testWidgets("a merge while Studio is open asks at once", (tester) async {
    final studio = await openStudio(tester);

    meetOnHeight();
    folder.follow();
    await tester.pumpAndSettle();

    expect(
      (_button.evaluate().length, _panel.evaluate().length, studio.toast),
      (1, 1, "1 new choice to make"),
      reason: "the choice should show without opening the talk again",
    );
    expect(
      find.text("One 60.0 Aurora"),
      findsOne,
      reason: "the slide should show what is called in use",
    );
    studio.select(const SelectedStage("One/start"));
    await tester.pumpAndSettle();
    expect(
      _button,
      findsOne,
      reason: "the way back should stay while something else is selected",
    );
    await tester.tap(_button);
    await tester.pumpAndSettle();
    expect(_panel, findsOne, reason: "the button should open the choice");
  });

  testWidgets("a rebase says as well which version is in use", (tester) async {
    meetOnHeight(rebase: true);
    final studio = await openStudio(tester);

    expect(
      [
        for (final version in studio.versionsOf(studio.openConflict!))
          (version.origin, version.side),
      ],
      [(VersionOrigin.inUse, "60.0"), (VersionOrigin.other, "80.0")],
      reason: "the version the slide shows should be called in use",
    );
    expect(
      find.text("One 60.0 Aurora"),
      findsOne,
      reason: "the slide should show the version called in use",
    );
  });

  testWidgets("rows changed on both sides show what differs", (tester) async {
    meet();
    final studio = await openStudio(tester);
    studio.openToChoose(
      studio.conflicts.singleWhere((one) => one.key.first == _scores.name),
    );
    await tester.pumpAndSettle();

    final marked = [
      for (final tip in tester.widgetList<Tooltip>(
        find.descendant(of: _panel, matching: find.byType(Tooltip)),
      ))
        if (const {"Added", "Removed", "Changed"}.contains(tip.message))
          tip.message,
    ];
    expect(marked, [
      "Changed",
      "Changed",
      "Removed",
      "Added",
    ], reason: "Red and Green differ, Pink is gone and Cyan is new");
    expect(studio.shownSlide, 1, reason: "the slide of the rows should show");

    await choose(tester, VersionOrigin.other);
    expect(
      folder.saved("scores"),
      _scored({"Red": 1, "Green": 9, "Blue": 3, "Cyan": 7}),
      reason: "the whole other list should be saved",
    );
  });

  testWidgets("a sound one side removed can go or stay", (tester) async {
    meet();
    final studio = await openStudio(tester);
    final bell = studio.conflicts.singleWhere(
      (one) => one.table == StudioTable.clips.name,
    );
    studio.openToChoose(bell);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: _panel, matching: find.text("Removed")),
      findsOne,
      reason: "the version without the sound should say so",
    );

    final [_, removed] = studio.versionsOf(bell);
    studio.look(removed);
    await tester.pumpAndSettle();
    expect(
      (studio.timeline.clips.length, folder.read().clips.length),
      (0, 1),
      reason: "looking should take it off the timeline and not out of the file",
    );

    await choose(tester, VersionOrigin.other);
    expect(folder.read().clips, isEmpty, reason: "the sound should be gone");
    await studio.undo();
    await tester.pumpAndSettle();
    expect(
      (folder.read().clips.single.gain, studio.openConflict),
      (-6.0, bell),
      reason: "one undo should bring back the sound and its choice",
    );
  });

  group("a sound both sides changed", () {
    void sound(StudioStore store, double gain, String text) => store
      ..apply(StudioChange([RowEdit.clip("bell", _bell(gain: gain))]))
      ..apply(
        StudioChange([
          RowEdit(StudioTable.notes, [
            "1",
          ], StudioNote(id: "1", key: "Two/start", text: text).toRow()),
        ]),
      );

    setUp(
      () => git.meet(
        folder.path,
        base: (store) => sound(store, 0, "Which bell?"),
        ours: (store) => sound(store, -6, "A softer bell?"),
        theirs: (store) => sound(store, -9, "A lower bell?"),
      ),
    );

    testWidgets("names the part that differs, of a note as well", (
      tester,
    ) async {
      final studio = await openStudio(tester);

      expect(
        [for (final one in studio.conflicts) studio.describe(one).what],
        unorderedEquals(["Volume of bell", "Text of note 1"]),
        reason: "only what both sides changed should be named",
      );
    });

    testWidgets("can be heard in each version", (tester) async {
      final audio = RecordingStudioAudio();
      final studio = await tester.openControls(folder, _slides, audio: audio);
      studio.openToChoose(
        studio.conflicts.singleWhere(
          (one) => one.column == ClipField.gain.columnName,
        ),
      );
      await tester.pumpAndSettle();

      for (final (origin, gain) in [
        (VersionOrigin.other, -9.0),
        (VersionOrigin.inUse, -6.0),
      ]) {
        final listen = find.byKey(
          ValueKey<(String, Object)>(("listen", origin)),
        );
        await tester.ensureVisible(listen);
        await tester.tap(listen);
        await tester.pump(100.ms);
        expect(
          audio.played.last.single.placed.clip.gain,
          gain,
          reason: "the version asked for should sound: ${origin.name}",
        );
      }
      expect(
        (folder.read().clips.single.gain, open().length),
        (-6.0, 2),
        reason: "listening should save nothing",
      );
      await tester.pumpAndSettle();
    });

    testWidgets("cannot be taken once it is removed, and says so", (
      tester,
    ) async {
      final studio = await openStudio(tester);
      StudioStore.open(folder.db)
        ..apply(StudioChange([RowEdit.clip("bell", null)]))
        ..close();
      folder.follow();
      await tester.pumpAndSettle();
      final volume = studio.conflicts.singleWhere(
        (one) => one.column == ClipField.gain.columnName,
      );
      studio.openToChoose(volume);
      await tester.pumpAndSettle();

      expect(
        find.textContaining(
          "This version is unavailable. The clip was removed.",
        ),
        findsWidgets,
        reason: "a version nothing can hold should say why",
      );
      await choose(tester, VersionOrigin.inUse);
      expect(
        (studio.conflicts.length, folder.read().clips.length),
        (1, 0),
        reason: "keeping it removed should end this choice",
      );
    });
  });

  for (final (origin, height, clips) in [
    (VersionOrigin.inUse, 60.0, 1),
    (VersionOrigin.other, 80.0, 0),
  ]) {
    testWidgets("everything at once is one step: ${origin.name}", (
      tester,
    ) async {
      meet();
      final studio = await openStudio(tester);
      final every = find.byKey(ValueKey(("every", origin)));
      await tester.ensureVisible(every);
      await tester.pumpAndSettle();
      await tester.tap(every);
      await tester.pump(500.ms);
      await tester.pumpAndSettle();

      expect(
        (folder.saved("height"), folder.read().clips.length, open().length),
        (height, clips, 0),
        reason: "all of them should be settled the same way",
      );
      await studio.undo();
      await tester.pumpAndSettle();
      expect(
        (folder.saved("height"), folder.read().clips.length, open().length),
        (60.0, 1, 5),
        reason: "one undo should open them all again",
      );
    });
  }

  testWidgets("the sound of a version a merge took away is brought back", (
    tester,
  ) async {
    final audio = File("${folder.path}/${_sound.file}");
    git.meet(
      folder.path,
      base: (store) {
        audio
          ..createSync(recursive: true)
          ..writeAsStringSync("a bell");
        _base(store);
      },
      ours: (store) =>
          store.apply(StudioChange([RowEdit.clip("bell", _bell(gain: -6))])),
      theirs: (store) {
        store
          ..apply(StudioChange([RowEdit.clip("bell", null)]))
          ..prune((held) => held.pruning, folder: folder.path);
      },
    );
    expect(
      [audio.existsSync(), open().length],
      [false, 1],
      reason: "git takes the audio away that the other branch pruned",
    );

    folder.follow();
    expect(
      audio.existsSync() ? audio.readAsStringSync() : null,
      "a bell",
      reason: "a version that can be chosen should be there to hear",
    );
  });

  testWidgets("a double click makes one choice", (tester) async {
    meet();
    await openStudio(tester);
    await tester.ensureVisible(_choice(VersionOrigin.inUse));
    await tester.pumpAndSettle();
    final place = tester.getCenter(_choice(VersionOrigin.inUse));

    await tester.tapAt(place);
    await tester.pump(80.ms);
    await tester.tapAt(place);
    await tester.pump(500.ms);
    await tester.pumpAndSettle();

    expect(open(), hasLength(4), reason: "the next one still needs a choice");
  });
}
