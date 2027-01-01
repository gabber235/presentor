import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_selection.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio/studio_time.dart";
import "package:presentor_studio/presentor_studio.dart";

import "knob_studio.dart";

final _size = Knob.number("size", 10, min: 0, max: 100);
final _left = Knob.number("left", 1);
final _right = Knob.number("right", 2);

final _lamps = StudioPanel(
  title: "Lamps",
  knobs: [_left, _right],
  builder: (context, edit) => Column(
    children: [
      for (final knob in [_left, _right]) KnobControl(edit.of(knob)),
    ],
  ),
);

class _Page extends Slide {
  const _Page(this.id, [this.controls = const []]);

  @override
  final String id;

  @override
  final List<StudioControl> controls;

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("start", (ref) sync* {});
    yield ref.stage("next", (ref) sync* {});
  }

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => Text("size ${ref.watch(_size)}"),
  );
}

const _first = SelectedStage("One/start");
const _second = SelectedStage("One/next");

Finder _field(String label) => find.byWidgetPredicate(
  (widget) => widget is KnobEntry<String> && widget.edit.label == label,
  description: "the field $label",
);

final _hold = _field("Hold");

final _asked = find.byKey(const ValueKey("studio_unread"));

/// What is said of the texts that do not read, without the buttons.
Iterable<Text> get _said => find
    .descendant(of: _asked, matching: find.byType(Text))
    .evaluate()
    .map((element) => element.widget as Text)
    .where((text) => !const {"Show field", "Discard edit"}.contains(text.data));

extension on WidgetTester {
  String textIn(Finder field) => widget<TextField>(
    find.descendant(
      of: field,
      matching: find.byType(TextField),
      matchRoot: true,
    ),
  ).controller!.text;

  String? problemIn(Finder field) => widget<TextField>(
    find.descendant(
      of: field,
      matching: find.byType(TextField),
      matchRoot: true,
    ),
  ).decoration!.errorText;

  Future<void> type(Finder field, String text) async {
    await enterText(field, text);
    await pump();
  }

  Future<void> enter() async {
    if (testTextInput.isVisible) {
      await testTextInput.receiveAction(TextInputAction.done);
    }
    await pumpAndSettle();
  }

  Future<void> clickAway() async {
    await tapAt(const Offset(900, 300));
    await pumpAndSettle();
  }
}

void main() {
  late TalkFolder folder;
  late StudioController studio;
  late List<StudioFileWrote> writes;

  setUp(() => folder = TalkFolder());
  tearDown(() => folder.delete());

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(1800, 1200),
  }) async {
    studio = await tester.openControls(folder, [
      _Page("One", [_size, _lamps]),
      const _Page("Two"),
    ], size: size);
    writes = [];
    final following = studio.session.file.events.listen((event) {
      if (event is StudioFileWrote) writes.add(event);
    });
    addTearDown(following.cancel);
  }

  Duration? heldBy(SelectedStage stage) =>
      folder.read().settings.cells[StudioSetting.hold.on(stage.key)]
          as Duration?;

  List<StudioConflict> left() =>
      StudioStore.read(folder.db, (store) => store.conflicts);

  Future<void> elsewhere(WidgetTester tester, StudioCell cell, Object value) {
    StudioStore.open(folder.db)
      ..apply(StudioChange([RowEdit.cell(cell, value)]))
      ..close();
    folder.follow();
    return tester.pumpAndSettle();
  }

  group("a hold that is typed", () {
    Future<void> typed(WidgetTester tester, String text) async {
      await open(tester);
      studio.select(_first);
      await tester.pumpAndSettle();
      await tester.type(_hold, text);
    }

    for (final (how, then) in <(String, Future<void> Function(WidgetTester))>[
      ("another stage is selected", (tester) => tester.pumpAndSettle()),
      ("Studio closes before the next frame", (_) async {}),
      ("Enter is pressed on another stage", (tester) => tester.enter()),
      (
        "Studio is asked whether it can be left",
        (tester) async {
          expect(
            await studio.settle(),
            isTrue,
            reason: "There is nothing to ask",
          );
        },
      ),
    ]) {
      testWidgets("is saved on its own stage when $how", (tester) async {
        await typed(tester, "4s");
        studio.select(_second);
        if (how.startsWith("Enter")) await tester.pumpAndSettle();
        await then(tester);
        await Future.wait([studio.close(), studio.close()]);
        await tester.pumpAndSettle();
        expect(heldBy(_first), 4.seconds, reason: "It was typed there");
        expect(heldBy(_second), isNull, reason: "Nobody typed a thing there");
        expect(writes, hasLength(1), reason: "It was typed once");
      });
    }

    testWidgets("is saved on its own stage when another one is clicked", (
      tester,
    ) async {
      await typed(tester, "4s");
      await tester.tap(find.byKey(ValueKey("stage:${_second.key}")));
      await tester.pumpAndSettle();
      expect(studio.selected, _second, reason: "The other one is selected");
      expect(
        [heldBy(_first), heldBy(_second)],
        [4.seconds, null],
        reason: "It was typed on the first",
      );
    });

    testWidgets("is saved once, however often Studio is left", (tester) async {
      await typed(tester, "4s");
      await tester.enter();
      expect(await studio.settle(), isTrue, reason: "All is saved");
      expect(await studio.settle(), isTrue, reason: "All is still saved");
      await Future.wait([studio.close(), studio.close()]);
      await tester.pumpAndSettle();
      expect(heldBy(_first), 4.seconds, reason: "It was typed");
      expect(writes, hasLength(1), reason: "It was typed once");
    });

    for (final away in [false, true]) {
      final where = away ? ", also from another stage" : "";
      testWidgets("and is no time keeps Studio open$where", (tester) async {
        await typed(tester, "4ss");
        if (away) {
          studio.select(_second);
          await tester.pumpAndSettle();
          expect(
            tester.textIn(_hold),
            isNot("4ss"),
            reason: "It was typed for the other stage",
          );
        }
        for (final time in ["first", "second"]) {
          expect(
            await studio.settle(),
            isFalse,
            reason: "The $time time it should not just be dropped",
          );
          await tester.pumpAndSettle();
        }
        expect(studio.selected, _first, reason: "It should show its stage");
        expect(
          [tester.textIn(_hold), tester.problemIn(_hold)],
          ["4ss", "Try 1.5s or 250ms."],
          reason: "The field should have the text and how to write one",
        );
        expect(_said.map((text) => text.data), [
          'Slide "One", stage "start"',
          'Hold wasn\'t saved. You entered "4ss". Try 1.5s or 250ms.',
        ], reason: "Both slides have such a stage, so it should say which");
        expect(writes, isEmpty, reason: "There is nothing to save yet");
        await tester.type(_hold, "5s");
        expect(await studio.settle(), isTrue, reason: "It reads now");
        await tester.pumpAndSettle();
        expect(
          [heldBy(_first), heldBy(_second)],
          [5.seconds, null],
          reason: "The corrected time belongs to the same stage",
        );
        expect(_asked, findsNothing, reason: "There is nothing left to ask");
        expect(writes, hasLength(1), reason: "It is one edit");
      });
    }

    testWidgets("and is no time can be discarded", (tester) async {
      await typed(tester, "4ss");
      final before = studioTime(
        StudioController.lengthOf(studio.timeline.stages.first),
      );
      expect(await studio.settle(), isFalse, reason: "It does not read");
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey("unread_drop:Hold")));
      await tester.pumpAndSettle();
      expect(
        [tester.textIn(_hold), tester.problemIn(_hold)],
        [before, null],
        reason: "The field should show the time in effect",
      );
      expect(_asked, findsNothing, reason: "It was answered");
      expect(await studio.settle(), isTrue, reason: "It was given up");
      await studio.close();
      await tester.pumpAndSettle();
      expect(writes, isEmpty, reason: "Nothing was changed");
    });

    testWidgets("and is no time is given up by Escape", (tester) async {
      await typed(tester, "4ss");
      await tester.clickAway();
      await tester.tap(_hold);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(await studio.settle(), isTrue, reason: "Escape says so");
      expect(writes, isEmpty, reason: "Nothing was changed");
    });

    testWidgets("and is no time stays while someone else saves one", (
      tester,
    ) async {
      await typed(tester, "4ss");
      await tester.clickAway();
      await elsewhere(tester, StudioSetting.hold.on(_first.key), 7.seconds);
      expect(
        [tester.textIn(_hold), await studio.settle()],
        ["4ss", false],
        reason: "Only who typed it can give it up",
      );
      await tester.pumpAndSettle();
      await tester.type(_hold, "5s");
      await tester.enter();
      expect(heldBy(_first), 5.seconds, reason: "It was typed last");
      expect(
        left(),
        hasLength(1),
        reason: "They typed it before they could see the 7 seconds",
      );
    });

    testWidgets("keeps what someone else saved meanwhile to choose", (
      tester,
    ) async {
      await typed(tester, "4s");
      await elsewhere(tester, StudioSetting.hold.on(_first.key), 7.seconds);
      studio.select(_second);
      await tester.pumpAndSettle();
      expect(heldBy(_first), 4.seconds, reason: "It was typed there");
      expect(left(), hasLength(1), reason: "7 seconds should be there too");
    });

    testWidgets("gives way to a reset", (tester) async {
      await typed(tester, "4s");
      await tester.enter();
      await tester.type(_hold, "9ss");
      await tester.clickAway();
      await tester.tap(find.text("use code"));
      await tester.pumpAndSettle();
      expect(heldBy(_first), isNull, reason: "That is what the reset is for");
      expect(
        [tester.problemIn(_hold), await studio.settle()],
        [null, true],
        reason: "The text was about the time that is gone",
      );
    });

    testWidgets("closes Studio by its key only once it reads", (tester) async {
      await typed(tester, "4ss");
      await tester.clickAway();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.pumpAndSettle();
      expect(studio.closed, isFalse, reason: "It should ask first");
      expect(_asked, findsOneWidget, reason: "The presenter should see why");
      await tester.tap(find.byKey(const ValueKey("unread_drop:Hold")));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.pumpAndSettle();
      expect(studio.closed, isTrue, reason: "Nothing holds it up any more");
    });
  });

  group("a setting that is typed", () {
    final size = inLine("Size", find.byType(TextField));
    final one = inLine("Left", find.byType(TextField));
    final other = inLine("Right", find.byType(TextField));

    for (final away in [false, true]) {
      final where = away ? ", also from another slide" : "";
      testWidgets("and does not read keeps Studio open$where", (tester) async {
        await open(tester);
        await tester.type(size, "12");
        await tester.type(size, "12x");
        if (away) {
          studio.goToSlide(1);
          await tester.pumpAndSettle();
        }
        expect(await studio.settle(), isFalse, reason: "12x is no number");
        await tester.pumpAndSettle();
        expect(studio.shownSlide, 0, reason: "It should show its slide");
        expect(
          [tester.textIn(size), tester.problemIn(size)],
          ["12x", isNotNull],
          reason: "The field should have the text and the reason",
        );
        expect(
          folder.saved("size"),
          isNull,
          reason: "12 was only on the way to something else",
        );
        expect(find.text("size 10.0"), findsOneWidget, reason: "Nor shown");
        await tester.type(size, "13");
        expect(await studio.settle(), isTrue, reason: "It reads now");
        expect(folder.saved("size"), 13, reason: "It should be saved");
      });
    }

    testWidgets("is corrected from what was there when it was typed", (
      tester,
    ) async {
      await open(tester);
      await tester.type(size, "12x");
      await tester.clickAway();
      await elsewhere(tester, StudioSetting.knob.on("size"), 50);
      expect(tester.textIn(size), "12x", reason: "It is not answered yet");
      await tester.type(size, "12");
      await tester.enter();
      expect(folder.saved("size"), 12, reason: "It was typed last");
      expect(left(), hasLength(1), reason: "The 50 should be there to choose");
    });

    testWidgets("and does not read stays while another one is changed", (
      tester,
    ) async {
      await open(tester);
      await tester.type(one, "5x");
      await tester.type(other, "7");
      await tester.enter();
      expect(folder.saved("right"), 7, reason: "That one reads");
      expect(tester.textIn(one), "5x", reason: "This one is not answered yet");
      await tester.type(one, "5");
      await tester.enter();
      expect(
        [folder.saved("left"), folder.saved("right")],
        [5, 7],
        reason: "Each should have what was typed in it",
      );
      expect(left(), isEmpty, reason: "Nobody else changed a thing");
    });

    testWidgets("and does not read gives way to the slider beside it", (
      tester,
    ) async {
      await open(tester);
      await tester.type(size, "12x");
      await tester.clickAway();
      await tester.tap(inLine("Size", find.byType(KnobSlider)));
      await tester.pumpAndSettle();
      expect(tester.problemIn(size), isNull, reason: "Another was chosen");
      expect(await studio.settle(), isTrue, reason: "There is nothing to ask");
      expect(folder.saved("size"), isNotNull, reason: "The slider set one");
    });
  });

  testWidgets("a field that is given another value keeps what was typed for "
      "the first", (tester) async {
    final kept = <String>[];
    var now = "Door";
    late StateSetter change;
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: StatefulBuilder(
            builder: (context, setState) {
              change = setState;
              final name = now;
              String? typed;
              return KnobEntry<String>(
                KnobEdit(
                  label: name,
                  value: () => "$name ",
                  original: () => "",
                  onChange: (text) => typed = text,
                  onDone: () => kept.add("$name: $typed"),
                  onCancel: () {},
                ),
                show: (text) => text,
                read: (text) => text,
              );
            },
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), "open");
    change(() => now = "Table");
    await tester.pumpAndSettle();
    await tester.enter();
    expect(kept, ["Door: open"], reason: "Nobody typed for the table");
    expect(
      tester.textIn(find.byType(TextField)),
      "Table ",
      reason: "The field is about the table now",
    );
  });

  group("a volume that is typed", () {
    final dial = _field("Volume");

    Future<void> openDial(WidgetTester tester) async {
      folder.sounds();
      await open(tester);
      studio.select(const SelectedClip("tick"));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byWidgetPredicate(
          (widget) =>
              widget is Tooltip &&
              (widget.message ?? "").contains("Click to type a volume"),
        ),
      );
      await tester.pumpAndSettle();
      expect(dial, findsOneWidget, reason: "It can be typed");
    }

    double? gain() =>
        folder.read().clips.singleWhere((clip) => clip.id == "tick").gain;

    for (final (how, leave) in <(String, Future<void> Function(WidgetTester))>[
      ("Enter is pressed", (tester) => tester.enter()),
      ("its field is left", (tester) => tester.clickAway()),
      ("Studio closes", (tester) => studio.close()),
      (
        "another thing is selected",
        (tester) async {
          studio.select(_first);
          await tester.pumpAndSettle();
        },
      ),
    ]) {
      testWidgets("is saved when $how", (tester) async {
        await openDial(tester);
        final before = gain();
        await tester.type(dial, "-3");
        await leave(tester);
        await tester.pumpAndSettle();
        expect(gain(), isNot(before), reason: "Nobody gave it up");
        expect(writes, hasLength(1), reason: "It was typed once");
      });
    }

    testWidgets("and is none keeps Studio open", (tester) async {
      await openDial(tester);
      await tester.type(dial, "loud");
      await tester.clickAway();
      studio.select(_first);
      await tester.pumpAndSettle();
      expect(await studio.settle(), isFalse, reason: "It is not answered yet");
      await tester.pumpAndSettle();
      expect(
        [tester.textIn(dial), tester.problemIn(dial)],
        ["loud", "Enter −96 to +12 dB."],
        reason: "The field should have the text and the reason",
      );
      expect(_said.map((text) => text.data), [
        'Clip "Tick"',
        'Volume wasn\'t saved. You entered "loud". Enter −96 to +12 dB.',
      ], reason: "It should say of which clip");
      await tester.tap(dial);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(dial, findsNothing, reason: "Escape closes the field");
      expect(await studio.settle(), isTrue, reason: "It was given up");
      expect(writes, isEmpty, reason: "Nothing was changed");
    });

    testWidgets("of a clip that someone removes can only be discarded", (
      tester,
    ) async {
      await openDial(tester);
      await tester.type(dial, "loud");
      await tester.clickAway();
      StudioStore.open(folder.db)
        ..apply(StudioChange([RowEdit.clip("tick", null)]))
        ..close();
      folder.follow();
      await tester.pumpAndSettle();
      expect(await studio.settle(), isFalse, reason: "It is not answered yet");
      await tester.pumpAndSettle();
      expect(_said.map((text) => text.data), [
        'Clip "Tick"',
        'Volume wasn\'t saved. You entered "loud". Enter −96 to +12 dB. '
            "This field is no longer available.",
      ], reason: "There is no field to go back to");
      expect(
        find.text("Show field"),
        findsNothing,
        reason: "It would show nothing",
      );
      await tester.tap(find.text("Discard edit"));
      await tester.pumpAndSettle();
      expect(await studio.settle(), isTrue, reason: "It was given up");
    });
  });

  testWidgets("what is asked is in sight in a small window", (tester) async {
    await open(tester, size: const Size(900, 700));
    studio.select(_first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(_hold);
    await tester.type(_hold, "4ss");
    expect(await studio.settle(), isFalse, reason: "It is no time");
    await tester.pumpAndSettle();
    final panel = tester.getRect(
      find.ancestor(of: _asked, matching: find.byType(Scrollable)).first,
    );
    final title = find.descendant(
      of: _asked,
      matching: find.text('Slide "One", stage "start"'),
    );
    expect(
      tester.getRect(title).top,
      greaterThanOrEqualTo(panel.top),
      reason: "It should show which stage it is about",
    );
  });

  testWidgets("an empty text that does not read is not quoted", (tester) async {
    await open(tester);
    studio.select(_first);
    await tester.pumpAndSettle();
    await tester.type(_hold, "");
    expect(await studio.settle(), isFalse, reason: "It is no time");
    await tester.pumpAndSettle();
    expect(
      _said.last.data,
      "Hold wasn't saved. Try 1.5s or 250ms.",
      reason: "There is nothing to quote",
    );
  });
}
