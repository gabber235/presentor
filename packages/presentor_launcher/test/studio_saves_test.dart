import "dart:io";
import "dart:math";

import "package:flutter/gestures.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_selection.dart";
import "package:presentor_studio/presentor_studio.dart";

import "knob_studio.dart";

/// How many random orders to go through.
final _orders = int.parse(Platform.environment["STUDIO_ORDERS"] ?? "8");

final _story = Signal.constant(0.0, debugLabel: "story");
final _size = Knob.number("size", 10, min: 0, max: 100);
final _lamp = Knob.position("lamp", const Offset(100, 60));
final _from = Knob.number("from", 2);
final _until = Knob.number("until", 6);
final _warmth = Knob.number("warmth", 3);

final _legs = Knob("legs", const {
  "pier": 1.0,
  "harbour": 1.0,
}, kind: const _Legs());

/// The seconds of each way of a camera, each a part of its own.
class _Legs extends KnobKind<Map<String, double>>
    with PartsKind<Map<String, double>> {
  const _Legs();

  @override
  Map<String, double> load(Object saved) => {
    for (final MapEntry(:key, :value) in (saved as Map).entries)
      "$key": (value as num).toDouble(),
  };

  @override
  Map<String, Object?> save(Map<String, double> value) => {...value};

  @override
  Widget control(BuildContext context, KnobEdit<Map<String, double>> edit) =>
      Column(
        children: [
          for (final leg in ["pier", "harbour"])
            KnobControl(
              edit.part(
                (legs) => legs[leg]!,
                (legs, to) => {...legs, leg: to},
                label: leg,
                kind: const NumberKind(),
              ),
            ),
        ],
      );
}

final _rain = StudioPanel(
  title: "Rain",
  knobs: [_from, _until],
  builder: (context, edit) => const SizedBox(height: 20),
  track: (read, edit) => KnobTrack(
    clock: _story,
    spans: [
      edit.part(
        (values) => KnobSpan(values.read(_from), values.read(_until)),
        (values, span) =>
            values.having(_from, span.start).having(_until, span.end),
        label: "Shower",
      ),
    ],
  ),
);

final _sun = StudioPanel(
  title: "Sun",
  knobs: [_warmth],
  builder: (context, sun) => Listener(
    key: const ValueKey("dial"),
    behavior: HitTestBehavior.opaque,
    onPointerMove: (_) => sun.change(sun.value.having(_warmth, 7)),
    onPointerUp: (_) => sun.done(),
    child: const SizedBox(height: 20),
  ),
);

class _Page extends Slide {
  const _Page();

  @override
  String get id => "One";

  @override
  List<StudioControl> get controls => [_size, _lamp, _rain, _sun, _legs];

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage(
      "start",
      (ref) => [_story(10, 2.seconds, curve: Curves.linear)],
    );
  }

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => Text(
      "size ${ref.watch(_size).round()} lamp ${ref.watch(_lamp).dx.round()} "
      "from ${ref.watch(_from).round()} warmth ${ref.watch(_warmth).round()} "
      "legs ${ref.watch(_legs)}",
    ),
  );
}

/// A way to change a setting: how it goes until just before it is let go, and
/// how it is let go.
typedef _Way = ({
  String name,
  Knob<Object> knob,
  Object theirs,
  Future<Future<void> Function()> Function(WidgetTester tester) take,
});

Future<Future<void> Function()> _drag(
  WidgetTester tester,
  Finder at,
  Offset by,
) async {
  final gesture = await tester.startGesture(tester.getCenter(at));
  await gesture.moveBy(by);
  await tester.pump();
  return gesture.up;
}

final _ways = <_Way>[
  (
    name: "a slider",
    knob: _size,
    theirs: 55.0,
    take: (tester) => _drag(
      tester,
      find.descendant(
        of: inLine("Size", find.byType(KnobSlider)),
        matching: find.byType(Slider),
      ),
      const Offset(20, 0),
    ),
  ),
  (
    name: "typing",
    knob: _size,
    theirs: 55.0,
    take: (tester) async {
      await tester.enterText(inLine("Size", find.byType(TextField)), "42");
      await tester.pump();
      return () => tester.testTextInput.receiveAction(TextInputAction.done);
    },
  ),
  (
    name: "an arrow key",
    knob: _size,
    theirs: 55.0,
    take: (tester) async {
      await tester.tap(inLine("Size", find.byType(KnobSlider)));
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      return () => tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
    },
  ),
  (
    name: "a handle on the slide",
    knob: _lamp,
    theirs: {"x": 200.0, "y": 100.0},
    take: (tester) => _drag(
      tester,
      find.descendant(of: gripOf("Lamp"), matching: find.byType(CustomPaint)),
      const Offset(20, 0),
    ),
  ),
  (
    name: "a block on the timeline",
    knob: _from,
    theirs: 11.0,
    take: (tester) => _drag(
      tester,
      find.ancestor(of: find.text("Shower"), matching: find.byType(Container)),
      const Offset(30, 0),
    ),
  ),
  (
    name: "a panel of the talk",
    knob: _warmth,
    theirs: 9.0,
    take: (tester) =>
        _drag(tester, find.byKey(const ValueKey("dial")), const Offset(20, 0)),
  ),
];

void main() {
  late TalkFolder folder;

  setUp(() => folder = TalkFolder());
  tearDown(() => folder.delete());

  Future<StudioController> open(WidgetTester tester) => tester.openControls(
    folder,
    const [_Page()],
    size: const Size(1800, 1200),
  );

  List<StudioConflict> left() =>
      StudioStore.read(folder.db, (store) => store.conflicts);

  Object? valueOf(Object? side) => StudioValue.json.load(switch (side) {
    final Map<String, Object?> row => row[SettingField.value.columnName],
    _ => side,
  });

  for (final (:name, :knob, :theirs, :take) in _ways) {
    testWidgets("$name keeps what someone else saved during it, to choose", (
      tester,
    ) async {
      final studio = await open(tester);
      final letGo = await take(tester);
      final seen = knob.valueIn(studio.picture.overrides);
      folder
        ..save(knob.name, theirs)
        ..follow();
      await tester.pump();
      await letGo();
      await tester.pumpAndSettle();
      expect(
        knob.valueIn(folder.read().settings),
        seen,
        reason: "What is saved should be what the slide showed",
      );
      expect(
        [for (final side in left().single.versions) valueOf(side)],
        [folder.saved(knob.name), theirs],
        reason: "Both should be there to choose",
      );
      expect(
        find.text("Choose a version"),
        findsOneWidget,
        reason: "Studio should ask at once",
      );

      await studio.undo();
      await tester.pumpAndSettle();
      expect(
        folder.saved(knob.name),
        theirs,
        reason: "An undo should bring back the file from before",
      );
      expect(left(), isEmpty, reason: "There was nothing to choose before");
      await studio.redo();
      await tester.pumpAndSettle();
      expect(
        (knob.valueIn(folder.read().settings), left().length),
        (seen, 1),
        reason: "A redo should do all of it again",
      );
    });

    testWidgets("$name keeps both when Studio closes during it", (
      tester,
    ) async {
      final studio = await open(tester);
      await take(tester);
      final seen = knob.valueIn(studio.picture.overrides);
      folder
        ..save(knob.name, theirs)
        ..follow();
      await tester.pump();
      await studio.close();
      expect(
        knob.valueIn(folder.read().settings),
        seen,
        reason: "What the slide showed should be saved",
      );
      expect(
        [for (final side in left().single.versions) valueOf(side)],
        [folder.saved(knob.name), theirs],
        reason: "The other should be there to choose the next time",
      );
    });
  }

  testWidgets("a reset someone else made during a drag is a version too", (
    tester,
  ) async {
    folder.save("size", 30.0);
    await open(tester);
    final letGo = await _ways.first.take(tester);
    StudioStore.open(folder.db)
      ..apply(StudioChange([RowEdit.cell(StudioSetting.knob.on("size"), null)]))
      ..close();
    folder.follow();
    await tester.pump();
    await letGo();
    await tester.pumpAndSettle();
    expect(
      [for (final side in left().single.versions) valueOf(side)],
      [folder.saved("size"), null],
      reason: "The talk default should be there to choose",
    );
  });

  testWidgets("the same value from both leaves nothing to choose", (
    tester,
  ) async {
    await open(tester);
    await tester.enterText(inLine("Size", find.byType(TextField)), "42");
    await tester.pump();
    folder
      ..save("size", 42)
      ..follow();
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(left(), isEmpty, reason: "42 is 42, however it is written");
  });

  testWidgets("a hold typed over one someone else saved keeps both", (
    tester,
  ) async {
    final studio = await open(tester);
    final stage = studio.timeline.stages.first;
    studio.select(SelectedStage(stage.key));
    await tester.pumpAndSettle();
    final field = find.byWidgetPredicate(
      (widget) => widget is KnobEntry<String> && widget.edit.label == "Hold",
    );
    await tester.enterText(field, "4s");
    await tester.pump();
    final cell = StudioSetting.hold.on(stage.key);
    StudioStore.open(folder.db)
      ..apply(StudioChange([RowEdit.cell(cell, 7.seconds)]))
      ..close();
    folder.follow();
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(
      folder.read().settings.cells[cell],
      4.seconds,
      reason: "What was typed should be saved",
    );
    expect(left(), hasLength(1), reason: "7 seconds should be there to choose");
  });

  group("a hold that is typed when the studio closes", () {
    late StudioController studio;
    late StudioCell cell;
    final field = find.byWidgetPredicate(
      (widget) => widget is KnobEntry<String> && widget.edit.label == "Hold",
    );

    Future<void> type(WidgetTester tester, String text) async {
      studio = await open(tester);
      final stage = studio.timeline.stages.first;
      cell = StudioSetting.hold.on(stage.key);
      studio.select(SelectedStage(stage.key));
      await tester.pumpAndSettle();
      await tester.enterText(field, text);
      await tester.pump();
    }

    Duration? held() => folder.read().settings.cells[cell] as Duration?;

    for (final (how, close) in <(String, Future<void> Function())>[
      ("closes", () => studio.close()),
      ("is asked whether it can be left", () => studio.settle()),
    ]) {
      testWidgets("is saved when it $how", (tester) async {
        await type(tester, "4s");
        await close();
        await tester.pumpAndSettle();
        expect(held(), 4.seconds, reason: "Nobody gave it up");
        expect(left(), isEmpty, reason: "Nobody else changed it");
      });
    }

    testWidgets("is a choice beside what someone else saved", (tester) async {
      await type(tester, "4s");
      StudioStore.open(folder.db)
        ..apply(StudioChange([RowEdit.cell(cell, 7.seconds)]))
        ..close();
      folder.follow();
      await tester.pump();
      await studio.close();
      await tester.pumpAndSettle();
      expect(held(), 4.seconds, reason: "It was made from what was there");
      expect(left(), hasLength(1), reason: "7 seconds should stay to choose");
    });

    testWidgets("is given up by Escape", (tester) async {
      await type(tester, "4s");
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await studio.close();
      await tester.pumpAndSettle();
      expect(held(), isNull, reason: "Escape says so");
    });

    testWidgets("is not saved when it is no time", (tester) async {
      await type(tester, "soon");
      await studio.close();
      await tester.pumpAndSettle();
      expect(held(), isNull, reason: "There is no such hold");
      expect(
        tester.takeException(),
        isNull,
        reason: "The studio should close all the same",
      );
    });
  });

  /// Has someone else make [change] in the file, and Studio see it.
  Future<void> elsewhere(WidgetTester tester, StudioChange change) async {
    StudioStore.open(folder.db)
      ..apply(change)
      ..close();
    folder.follow();
    await tester.pump();
  }

  testWidgets("a handle that is held still when someone saves keeps both", (
    tester,
  ) async {
    final studio = await open(tester);
    final gesture = await tester.startGesture(
      tester.getCenter(
        find.descendant(of: gripOf("Lamp"), matching: find.byType(CustomPaint)),
      ),
    );
    await tester.pump(1.seconds);
    folder
      ..save("lamp", {"x": 200.0, "y": 100.0})
      ..follow();
    await tester.pump();
    await gesture.moveBy(const Offset(20, 0));
    await tester.pump();
    final seen = _lamp.valueIn(studio.picture.overrides);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(
      _lamp.valueIn(folder.read().settings),
      seen,
      reason: "What is saved should be what the slide showed",
    );
    expect(left(), hasLength(1), reason: "The place it had should stay too");
  });

  group("a setting of several parts", () {
    Finder field(String leg) => inLine(leg, find.byType(TextField));

    testWidgets("keeps what each of two people changed of it", (tester) async {
      folder.save("legs", {"pier": 2.0, "harbour": 3.0});
      final studio = await open(tester);
      await tester.enterText(field("pier"), "5");
      await tester.pump();
      folder
        ..save("legs", {"pier": 2.0, "harbour": 7.0})
        ..follow();
      await tester.pump();
      expect(_legs.valueIn(studio.picture.overrides), {
        "pier": 5.0,
        "harbour": 7.0,
      }, reason: "The slide should show both while it is typed");
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(folder.saved("legs"), {
        "pier": 5,
        "harbour": 7,
      }, reason: "Both changes should be saved");
      expect(left(), isEmpty, reason: "There is nothing to choose");

      folder
        ..save("legs", {"pier": 5.0, "harbour": 9.0})
        ..follow();
      await tester.pump();
      await studio.undo();
      await tester.pumpAndSettle();
      expect(folder.saved("legs"), {
        "pier": 2,
        "harbour": 9,
      }, reason: "An undo should put back its own part only");
      await studio.redo();
      await tester.pumpAndSettle();
      expect(folder.saved("legs"), {
        "pier": 5,
        "harbour": 9,
      }, reason: "And so should a redo");
    });

    testWidgets("asks about the part both changed, with the others in both", (
      tester,
    ) async {
      final studio = await open(tester);
      await tester.enterText(field("pier"), "5");
      await tester.pump();
      folder
        ..save("legs", {"pier": 6.0, "harbour": 7.0})
        ..follow();
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(
        [for (final side in left().single.versions) valueOf(side)],
        [
          {"pier": 5, "harbour": 7},
          {"pier": 6, "harbour": 7},
        ],
        reason: "The versions should differ in the pier only",
      );
      studio.openToChoose(studio.conflicts.single);
      await tester.pumpAndSettle();
      expect(
        [
          for (final pier in ["5.0", "6.0"])
            find
                .descendant(
                  of: find.byKey(const ValueKey("studio_conflict")),
                  matching: find.textContaining(
                    "pier: $pier",
                    findRichText: true,
                  ),
                )
                .evaluate()
                .length,
        ],
        [1, 1],
        reason: "Each card should say what is different about it",
      );
    });
  });

  group("a sound", () {
    late StudioController studio;

    StudioClip tick() => folder.read().clips.single;

    Future<void> openSound(WidgetTester tester) async {
      folder.sounds();
      studio = await open(tester);
      studio.selectPlacement(studio.timeline.clips.single);
      await tester.pumpAndSettle();
    }

    StudioChange field(ClipField field, Object? value) => StudioChange([
      RowEdit.clipFields(tick().withValues({field: value}), {field}),
    ]);

    testWidgets("dragged while someone else moves it keeps both", (
      tester,
    ) async {
      await openSound(tester);
      final block = find.byKey(const ValueKey("clip:tick:One/start"));
      final gesture = await tester.startGesture(
        tester.getCenter(block),
        kind: PointerDeviceKind.mouse,
      );
      await gesture.moveBy(const Offset(60, 0));
      await tester.pump();
      await tester.pump();
      final shown = studio.placement!.clip.offset;
      await elsewhere(tester, field(ClipField.offset, 1234.ms));
      expect(
        studio.placement!.clip.offset,
        shown,
        reason: "It should stay under the pointer",
      );
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tick().offset, shown, reason: "It should stay where it was put");
      expect(left().single.versions, [
        shown.inMilliseconds,
        1234,
      ], reason: "Both places should be there to choose");
      await studio.undo();
      await tester.pumpAndSettle();
      expect(
        (tick().offset, left().length),
        (1234.ms, 0),
        reason: "An undo should bring back the file from before",
      );
    });

    testWidgets("dragged while someone else makes it louder keeps both", (
      tester,
    ) async {
      await openSound(tester);
      final block = find.byKey(const ValueKey("clip:tick:One/start"));
      final gesture = await tester.startGesture(
        tester.getCenter(block),
        kind: PointerDeviceKind.mouse,
      );
      await gesture.moveBy(const Offset(60, 0));
      await tester.pump();
      await tester.pump();
      final shown = studio.placement!.clip.offset;
      await elsewhere(tester, field(ClipField.gain, -6.0));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(
        (tick().offset, tick().gain, left().length),
        (shown, -6.0, 0),
        reason: "Two changes that go together need no choice",
      );
    });

    testWidgets("dragged while someone else removes it is asked about", (
      tester,
    ) async {
      await openSound(tester);
      final block = find.byKey(const ValueKey("clip:tick:One/start"));
      final gesture = await tester.startGesture(
        tester.getCenter(block),
        kind: PointerDeviceKind.mouse,
      );
      await gesture.moveBy(const Offset(60, 0));
      await tester.pump();
      await tester.pump();
      final shown = studio.placement!.clip.offset;
      await elsewhere(
        tester,
        StudioChange([
          const RowEdit(StudioTable.clips, ["tick"], null),
        ]),
      );
      await gesture.moveBy(const Offset(1, 0));
      await tester.pump();
      await tester.pump();
      await gesture.moveBy(const Offset(-1, 0));
      await tester.pump();
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tick().offset, shown, reason: "It should still be there");
      expect(
        left().single.versions.last,
        isNull,
        reason: "Without it should be there to choose",
      );
    });

    testWidgets("whose volume two people slide keeps both", (tester) async {
      await openSound(tester);
      final slider = find.byKey(const ValueKey("inspector_gain"));
      final gesture = await tester.startGesture(tester.getCenter(slider));
      await gesture.moveBy(const Offset(-30, 0));
      await tester.pump();
      await elsewhere(tester, field(ClipField.gain, 3.0));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(left().single.versions, [
        tick().gain,
        3.0,
      ], reason: "Both volumes should be there to choose");
    });

    testWidgets("whose menu was open does not lose what someone else set", (
      tester,
    ) async {
      await openSound(tester);
      final seen = studio.seen;
      final clip = tick();
      await elsewhere(tester, field(ClipField.gain, 3.0));
      seen.edit(() => studio.setClip(clip.copyWith(muted: true)));
      await tester.pumpAndSettle();
      expect(
        (tick().muted, tick().gain, left().length),
        (true, 3.0, 0),
        reason: "Muting it should leave the volume alone",
      );
    });
  });

  testWidgets("no order of what two people do loses a version", (tester) async {
    final knobs = {for (final way in _ways) way.knob, _until};
    for (var seed = 0; seed < _orders; seed++) {
      final random = Random(seed);
      final log = <String>[];
      final talk = TalkFolder();
      addTearDown(talk.delete);
      final studio = await tester.openControls(talk, const [
        _Page(),
      ], size: const Size(1800, 2400));
      List<StudioConflict> open() =>
          StudioStore.read(talk.db, (store) => store.conflicts);
      Map<Knob<Object>, Set<Object>> versions() => {
        for (final knob in knobs)
          knob: {
            for (final value in [
              talk.saved(knob.name),
              for (final conflict in open())
                if (conflict.key.first == knob.name)
                  ...conflict.versions.map(valueOf),
            ])
              if (value == null) knob.fallback else knob.kind.load(value),
          },
      };
      Map<Knob<Object>, Object> shown() => {
        for (final knob in knobs) knob: knob.valueIn(studio.picture.overrides),
      };
      void expectKept(
        Map<Knob<Object>, Set<Object>> before,
        bool Function(Knob<Object> knob, Object version) mayGo,
      ) {
        final now = versions();
        expect(
          [
            for (final MapEntry(key: knob, value: versions) in before.entries)
              for (final version in versions.difference(now[knob]!))
                if (!mayGo(knob, version)) "${knob.name} $version",
          ],
          isEmpty,
          reason: "Nobody chose against it (seed $seed):\n${log.join("\n")}",
        );
      }

      void other() {
        final way = _ways[random.nextInt(_ways.length)];
        final to = random.nextInt(1000) / 10;
        final value = switch (way.knob) {
          _ when random.nextInt(6) == 0 => null,
          final knob when knob == _lamp => {"x": to, "y": 50.0},
          _ => to,
        };
        log.add("someone else saves ${way.knob.name} $value");
        StudioStore.open(talk.db)
          ..apply(
            StudioChange([
              RowEdit.cell(StudioSetting.knob.on(way.knob.name), value),
            ]),
          )
          ..close();
        if (random.nextBool()) {
          log.add("and Studio sees it");
          talk.follow();
        }
      }

      final mine = {for (final knob in knobs) knob: <Object>{}};
      for (var step = 0; step < 25; step++) {
        if (studio.looking) {
          log.add("stop looking at ${studio.lookedAt!.conflict.key.first}");
          studio.look(null);
        }
        await tester.pump();
        final before = versions();
        final saw = shown();
        switch (random.nextInt(8)) {
          case 0:
            other();
          case 1:
            log.add("undo");
            await studio.undo();
            await tester.pumpAndSettle();
            expectKept(before, (knob, it) => mine[knob]!.contains(it));
          case 2:
            log.add("redo");
            await studio.redo();
            await tester.pumpAndSettle();
            expectKept(
              before,
              (knob, it) => mine[knob]!.contains(it) || saw[knob] == it,
            );
          case 3 when studio.conflicts.isNotEmpty:
            final conflict =
                studio.conflicts[random.nextInt(studio.conflicts.length)];
            final all = studio.versionsOf(conflict);
            final version = all[random.nextInt(all.length)];
            log.add("choose ${conflict.key.first} ${version.name}");
            await studio.choose(version);
            await tester.pumpAndSettle();
            expectKept(before, (knob, it) => knob.name == conflict.key.first);
          default:
            final way = _ways[random.nextInt(_ways.length)];
            log.add("begin ${way.name}");
            final letGo = await way.take(tester);
            expectKept(before, (knob, it) => saw[knob] == it);
            final held = versions();
            for (final knob in knobs) {
              mine[knob]!.addAll(held[knob]!.difference(before[knob]!));
            }
            for (var i = random.nextInt(3); i > 0; i--) {
              other();
              await tester.pump();
            }
            final last = versions();
            final now = shown();
            log.add("let go at ${now[way.knob]}");
            await letGo();
            await tester.pumpAndSettle();
            expectKept(
              last,
              (knob, it) =>
                  saw[knob] == it ||
                  mine[knob]!.contains(it) && held[knob]!.contains(it),
            );
            for (final knob in knobs) {
              if (now[knob] == saw[knob]) continue;
              mine[knob]!.add(now[knob]!);
            }
            if (now[way.knob] != saw[way.knob]) {
              expect(
                way.knob.valueIn(talk.read().settings),
                now[way.knob],
                reason:
                    "What is saved should be what the slide showed "
                    "(seed $seed):\n${log.join("\n")}",
              );
            }
        }
      }
      await studio.close();
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets("two edits after each other are never a choice", (tester) async {
    final studio = await open(tester);
    final edit = studio.editOf(_size).of(_size);
    final seen = studio.seen;
    edit
      ..set(20)
      ..set(30);
    seen.edit(() => studio.unset(StudioSetting.knob.on("size")));
    await tester.pumpAndSettle();
    expect(
      (folder.saved("size"), left().length),
      (null, 0),
      reason: "What Studio itself wrote was before the presenter",
    );
  });
}
