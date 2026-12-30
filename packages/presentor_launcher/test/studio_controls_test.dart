import "dart:io";

import "package:flutter/gestures.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/presentor_launcher.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_screen.dart";
import "package:presentor_launcher/src/studio/studio_selection.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio_live_io.dart";
import "package:presentor_studio/presentor_studio.dart";

import "studio_fakes.dart";

/// A direction and a strength, a kind this test brings itself.
@immutable
class _Wind {
  const _Wind(this.direction, this.strength);

  final double direction;
  final double strength;

  @override
  bool operator ==(Object other) =>
      other is _Wind &&
      other.direction == direction &&
      other.strength == strength;

  @override
  int get hashCode => Object.hash(direction, strength);
}

class _WindKind extends KnobKind<_Wind> {
  const _WindKind();

  @override
  _Wind load(Object saved) => switch (saved) {
    [final num direction, final num strength] => _Wind(
      direction.toDouble(),
      strength.toDouble(),
    ),
    _ => throw const FormatException("A wind has a direction and a strength"),
  };

  @override
  Object save(_Wind value) => [value.direction, value.strength];

  @override
  String show(_Wind value) => "${value.strength} from ${value.direction}";

  @override
  Widget control(KnobEdit<_Wind> edit) => KnobPart(
    edit.part(
      (wind) => wind.strength,
      (wind, strength) => _Wind(wind.direction, strength),
    ),
    label: "Strength",
    kind: const NumberKind(min: 0, max: 10),
  );

  @override
  Widget handle(KnobEdit<_Wind> edit) => KnobGrip(
    edit,
    at: (wind) => Offset(wind.direction, 150),
    move: (wind, to) => _Wind(to.dx, wind.strength),
  );
}

final _place = Knob.position("place", const Offset(100, 60));
final _words = Knob.text("words", "Hello");
final _speed = Knob.number("speed", 2, min: 0, max: 10, step: 1);
final _pause = Knob.duration("pause", 1.seconds);
final _side = Knob.choice("side", "left", {"left": "Left", "right": "Right"});
final _wind = Knob("wind", const _Wind(40, 3), kind: const _WindKind());
final _height = Knob.number("height", 10, min: 0, max: 100);
final _warmth = Knob.number("warmth", 1, min: 0, max: 9);

final _sun = StudioPanel(
  title: "Sun",
  knobs: [_height, _warmth],
  builder: (context, sun) => Column(
    children: [
      KnobControl(sun, _height),
      KnobButton(
        "Evening",
        onPressed: () =>
            sun.set(sun.value.having(_height, 5).having(_warmth, 9)),
      ),
    ],
  ),
);

final _stands = Signal.constant(Offset.zero, debugLabel: "stands");

class _Stage extends Slide {
  const _Stage([this.controls = const []]);

  @override
  final List<StudioControl> controls;

  @override
  String get id => "Stage";

  @override
  Widget build(BuildContext context) => ConsumerBuilder(
    builder: (context, ref) => Stack(
      children: [
        Positioned(
          left: ref.watch(_place).dx,
          top: ref.watch(_place).dy,
          child: Text(ref.watch(_words), key: const ValueKey("shown")),
        ),
        Positioned(
          left: ref.watch(_stands).dx,
          top: ref.watch(_stands).dy,
          child: const SizedBox.square(key: ValueKey("scripted"), dimension: 8),
        ),
        Text("${ref.watch(_height)} ${ref.watch(_warmth)}"),
      ],
    ),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("start", (ref) sync* {
      yield _stands(ref.read(_place), 500.ms);
    });
  }
}

class _Second extends Slide {
  const _Second();

  @override
  String get id => "Second";

  @override
  List<StudioControl> get controls => [_side];

  @override
  Widget build(BuildContext context) =>
      ConsumerBuilder(builder: (context, ref) => Text(ref.watch(_side)));

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("second", (ref) => [wait(1.seconds)]);
  }
}

class _Folder {
  _Folder() {
    StudioStore.create(db).close();
  }

  final path = Directory.systemTemp.createTempSync("studio_controls").path;
  late final files = StudioFiles(
    {"talk": db},
    library: "$path/sounds/${SoundLibrary.file}",
    background: false,
    every: null,
  );

  String get db => "$path/studio.db";

  StudioLayer read() => StudioStore.read(db, (store) => store.layer);

  Object? saved(String name) =>
      read().settings.valueOf<Object>(StudioSetting.knob, name);

  void save(String name, Object value) => StudioStore.open(db)
    ..apply(StudioChange([RowEdit.cell(StudioSetting.knob.on(name), value)]))
    ..close();

  void delete() {
    files.dispose();
    Directory(path).deleteSync(recursive: true);
  }
}

extension on WidgetTester {
  Future<StudioController> openControls(
    _Folder folder, {
    List<StudioControl> slide = const [],
    List<StudioControl> talk = const [],
    Size size = const Size(1400, 1000),
    Size canvas = const Size(320, 180),
  }) async {
    view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(view.reset);
    await pumpWidget(
      TalkApp(
        deck: Deck(
          title: "Controls",
          slides: [_Stage(slide), const _Second()],
          designSize: canvas,
          controls: talk,
        ),
        themeMemory: ThemeModeMemory.none,
        studio: TalkStudio(
          folder.files.followed["talk"]!.live,
          openSession: () => StudioSession(
            file: folder.files.writerOf("talk"),
            audio: RecordingStudioAudio(),
            recorder: const SilentRecorder(),
          ),
        ),
      ),
    );
    await pump();
    await sendKeyEvent(LogicalKeyboardKey.keyS);
    await pumpAndSettle();
    final studio = widget<StudioScreen>(find.byType(StudioScreen)).controller
      ..seek(900.ms, sound: false);
    await pumpAndSettle();
    return studio;
  }

  double get slideScale => getSize(find.byType(KnobHandles)).width == 0
      ? 0
      : renderObject<RenderBox>(
          find.byType(KnobHandles),
        ).getTransformTo(null).getMaxScaleOnAxis();
}

Finder _line(String label) => find.byWidgetPredicate(
  (widget) => widget is KnobLine && widget.edit.label == label,
  description: "the line of $label",
);

Finder _in(String label, Finder found) =>
    find.descendant(of: _line(label), matching: found);

Finder _grip(String label) => find.byWidgetPredicate(
  (widget) => widget is KnobGrip && widget.edit.label == label,
  description: "the grip of $label",
);

Finder get _shown => find.byKey(const ValueKey("shown"));

void main() {
  late _Folder folder;

  setUp(() => folder = _Folder());
  tearDown(() => folder.delete());

  testWidgets("a place dragged on the slide follows and is one step to undo", (
    tester,
  ) async {
    final studio = await tester.openControls(folder, slide: [_place]);
    final scale = tester.slideScale;
    final before = tester.getTopLeft(_shown);
    final dot = find.descendant(
      of: _grip("Place"),
      matching: find.byType(CustomPaint),
    );
    final gesture = await tester.startGesture(tester.getCenter(dot));
    for (var step = 0; step < 6; step++) {
      await gesture.moveBy(Offset(5 * scale, 2 * scale));
      await tester.pump(16.ms);
    }
    expect(
      tester.getTopLeft(_shown) - before,
      within(distance: 1.5 * scale, from: Offset(30, 12) * scale),
      reason: "the words should follow the pointer before it lets go",
    );
    expect(
      folder.saved("place"),
      isNull,
      reason: "nothing should be written while it is dragged",
    );
    await gesture.up();
    await tester.pumpAndSettle();
    expect(folder.saved("place"), {
      "x": 130.0,
      "y": 72.0,
    }, reason: "letting go should save the place in the units of the slide");
    expect(
      tester.getTopLeft(find.byKey(const ValueKey("scripted"))) -
          (before - Offset(100, 60) * scale),
      within(distance: scale, from: Offset(130, 72) * scale),
      reason: "what the script moved there should have followed too",
    );
    await studio.undo();
    await tester.pumpAndSettle();
    expect(
      (folder.saved("place"), tester.getTopLeft(_shown), studio.canUndo),
      (null, before, false),
      reason: "one undo should take back the whole drag",
    );
  });

  testWidgets("a script follows a knob that is still being dragged", (
    tester,
  ) async {
    await tester.openControls(folder, slide: [_place]);
    final scripted = find.byKey(const ValueKey("scripted"));
    final before = tester.getTopLeft(scripted);
    final scale = tester.slideScale;
    final gesture = await tester.startGesture(
      tester.getCenter(
        find.descendant(of: _grip("Place"), matching: find.byType(CustomPaint)),
      ),
    );
    await gesture.moveBy(Offset(20 * scale, 0));
    await gesture.moveBy(Offset(20 * scale, 0));
    for (var frame = 0; frame < 6; frame++) {
      await tester.pump(16.ms);
    }
    expect(
      tester.getTopLeft(scripted) - before,
      within(distance: 1.5 * scale, from: Offset(40 * scale, 0)),
      reason: "the slide should not wait until the drag is over",
    );
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets("Escape gives up on a drag that goes on", (tester) async {
    final studio = await tester.openControls(folder, slide: [_place]);
    final before = tester.getTopLeft(_shown);
    final gesture = await tester.startGesture(
      tester.getCenter(
        find.descendant(of: _grip("Place"), matching: find.byType(CustomPaint)),
      ),
    );
    await gesture.moveBy(const Offset(40, 0));
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(
      (tester.getTopLeft(_shown), studio.canUndo),
      (before, false),
      reason: "the slide should be as it was, with nothing to undo",
    );
  });

  testWidgets("a typed value shows at once, and a wrong one says why", (
    tester,
  ) async {
    await tester.openControls(folder, slide: [_words, _pause]);
    final words = _in("Words", find.byType(TextField));
    await tester.tap(words);
    await tester.enterText(words, "Good evening");
    await tester.pump();
    expect(
      tester.widget<Text>(_shown).data,
      "Good evening",
      reason: "the slide should follow every letter",
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(
      folder.saved("words"),
      "Good evening",
      reason: "Enter should keep it",
    );

    final pause = _in("Pause", find.byType(TextField));
    await tester.tap(pause);
    await tester.enterText(pause, "soon");
    await tester.pump();
    expect(
      _in("Pause", find.textContaining("1.5s")),
      findsOneWidget,
      reason: "the field should say what it takes",
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(
      (folder.saved("pause"), tester.widget<TextField>(pause).controller!.text),
      (null, "1 s"),
      reason: "what does not fit should not be kept",
    );
  });

  testWidgets("a changed value is marked and goes back to the code", (
    tester,
  ) async {
    await tester.openControls(folder, slide: [_speed]);
    final back = _in("Speed", find.byTooltip("Back to what the code says"));
    expect(back, findsNothing, reason: "nothing was changed yet");
    final speed = _in("Speed", find.byType(TextField));
    await tester.tap(speed);
    await tester.enterText(speed, "7");
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(folder.saved("speed"), 7, reason: "the value should be saved");
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(
      (folder.saved("speed"), back.evaluate().length),
      (null, 0),
      reason:
          "the file should hold nothing, so a later change in the code shows",
    );
  });

  testWidgets("a slider takes the arrow keys, a held key as one step", (
    tester,
  ) async {
    final studio = await tester.openControls(folder, slide: [_speed]);
    await tester.tap(_in("Speed", find.byType(Slider)));
    await tester.pumpAndSettle();
    await studio.undo();
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(folder.saved("speed"), 5, reason: "three presses are three steps");
    await studio.undo();
    await tester.pumpAndSettle();
    expect(folder.saved("speed"), isNull, reason: "they are one step to undo");
  });

  testWidgets("a kind of the talk's own has its control and its handle", (
    tester,
  ) async {
    await tester.openControls(folder, slide: [_wind]);
    final scale = tester.slideScale;
    final dot = find.descendant(
      of: _grip("Wind"),
      matching: find.byType(CustomPaint),
    );
    await tester.drag(dot, Offset(60 * scale, 0));
    await tester.pumpAndSettle();
    final saved = folder.saved("wind");
    expect(
      saved,
      isA<List<Object?>>().having((wind) => wind.last, "strength", 3.0),
      reason: "dragging should change the direction and keep the strength",
    );
    expect(
      _wind.valueIn(folder.read().settings).direction,
      closeTo(100, 22),
      reason: "the direction should follow the drag",
    );
    expect(
      _in("Wind", find.byType(KnobSlider)),
      findsOneWidget,
      reason: "Studio should show the control of the kind",
    );
  });

  testWidgets("a panel of the talk changes several knobs in one step", (
    tester,
  ) async {
    final studio = await tester.openControls(folder, slide: [_sun]);
    await tester.tap(find.text("Evening"));
    await tester.pumpAndSettle();
    expect(
      (folder.saved("height"), folder.saved("warmth")),
      (5, 9),
      reason: "the panel should write both",
    );
    expect(
      find.text("5.0 9.0"),
      findsOneWidget,
      reason: "the slide should show both",
    );
    expect(
      find.byTooltip("Back to what the code says"),
      findsNWidgets(2),
      reason: "the panel and the changed knob in it should be marked",
    );
    await studio.undo();
    await tester.pumpAndSettle();
    expect(
      (folder.saved("height"), folder.saved("warmth"), studio.canUndo),
      (null, null, false),
      reason: "one undo should take back both",
    );
  });

  group("a control that fails", () {
    Future<void> shows(WidgetTester tester, Widget Function() build) async {
      final failing = StudioPanel(
        title: "Broken",
        builder: (context, edit) => build(),
        handle: (context, edit) => build(),
      );
      await tester.openControls(folder, slide: [failing, _words]);
      expect(
        tester.takeException(),
        isNotNull,
        reason: "the error should still be reported",
      );
      while (tester.takeException() != null) {}
      expect(
        find.text("Broken does not work: no sun"),
        findsOneWidget,
        reason: "its place should say what went wrong",
      );
      final words = _in("Words", find.byType(TextField));
      await tester.enterText(words, "Still here");
      await tester.pump();
      while (tester.takeException() != null) {}
      expect(
        tester.widget<Text>(_shown).data,
        "Still here",
        reason: "the rest of Studio should go on",
      );
    }

    testWidgets("in its builder", (tester) async {
      await shows(tester, () => throw StateError("no sun"));
    });

    testWidgets("in a widget it builds", (tester) async {
      await shows(
        tester,
        () => Builder(builder: (context) => throw StateError("no sun")),
      );
    });
  });

  testWidgets("a saved value the code does not take is shown", (tester) async {
    folder
      ..save("side", "up")
      ..save("oldName", 4);
    final studio = await tester.openControls(folder, talk: [_side]);
    expect(
      _in("Side", find.textContaining("What was saved is not used")),
      findsOneWidget,
      reason: "a refused value should not be lost silently",
    );
    expect(
      find.text("oldName"),
      findsOneWidget,
      reason: "a value without a knob should be shown too",
    );
    await tester.tap(find.byTooltip("Forget oldName"));
    await tester.tap(_in("Side", find.byTooltip("Back to what the code says")));
    await tester.pumpAndSettle();
    expect(
      (folder.saved("oldName"), folder.saved("side")),
      (null, null),
      reason: "both can be cleaned up",
    );
    expect(studio.canUndo, isTrue, reason: "and that can be undone");
  });

  testWidgets("the slide on screen comes first, and the others are near", (
    tester,
  ) async {
    final studio = await tester.openControls(
      folder,
      slide: [_words],
      talk: [_speed],
    );
    expect(
      tester.getTopLeft(_line("Words")).dy,
      lessThan(tester.getTopLeft(_line("Speed")).dy),
      reason: "what is on the slide matters most",
    );
    expect(_line("Side"), findsNothing, reason: "it belongs to another slide");
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey("studio_settings")),
        matching: find.text("Second"),
      ),
    );
    await tester.pumpAndSettle();
    expect(studio.shownSlide, 1, reason: "a slide in the list should open");
    expect(_line("Side"), findsOneWidget, reason: "with its own settings");
  });

  testWidgets("taking a handle shows its line in place of the selection", (
    tester,
  ) async {
    final studio = await tester.openControls(folder, slide: [_place]);
    studio.select(const SelectedStage("Stage/start"));
    await tester.pumpAndSettle();
    expect(_line("Place"), findsNothing, reason: "the stage is selected");
    await tester.drag(
      find.descendant(of: _grip("Place"), matching: find.byType(CustomPaint)),
      const Offset(50, 0),
    );
    await tester.pumpAndSettle();
    expect(
      _line("Place"),
      findsOneWidget,
      reason: "the presenter should see what they are changing",
    );
  });

  testWidgets("the handles hide while the talk plays and when asked", (
    tester,
  ) async {
    final studio = await tester.openControls(folder, slide: [_place]);
    studio.showsHandles = false;
    await tester.pump();
    expect(_grip("Place"), findsNothing, reason: "they were hidden");
    studio
      ..showsHandles = true
      ..seek(Duration.zero, sound: false)
      ..togglePlay();
    await tester.pump(16.ms);
    expect(
      _grip("Place"),
      findsNothing,
      reason: "nothing covers a playing talk",
    );
    studio.togglePlay();
    await tester.pumpAndSettle();
    expect(_grip("Place"), findsOneWidget, reason: "they come back");
  });

  testWidgets("a talk without controls has nothing new in Studio", (
    tester,
  ) async {
    await tester.pumpWidget(const SizedBox());
    final deck = Deck(
      title: "Plain",
      slides: const [_Stage()],
      designSize: const Size(320, 180),
    );
    await tester.pumpWidget(
      TalkApp(
        deck: deck,
        themeMemory: ThemeModeMemory.none,
        studio: TalkStudio(
          folder.files.followed["talk"]!.live,
          openSession: () => StudioSession(
            file: folder.files.writerOf("talk"),
            audio: RecordingStudioAudio(),
            recorder: const SilentRecorder(),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(
      find.byType(KnobHandles),
      findsNothing,
      reason: "a show never has handles",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pumpAndSettle();
    expect(
      (
        find.byKey(const ValueKey("studio_settings")).evaluate().length,
        find.byKey(const ValueKey("studio_settings_button")).evaluate().length,
        find.byType(KnobHandles).evaluate().length,
      ),
      (0, 0, 0),
      reason: "there is nothing to change",
    );
  });

  testWidgets("the handles are not in a show or in a still", (tester) async {
    await tester.pumpWidget(
      TalkApp(
        deck: Deck(
          title: "Show",
          slides: [
            _Stage([_place]),
          ],
          designSize: const Size(320, 180),
        ),
        themeMemory: ThemeModeMemory.none,
      ),
    );
    await tester.pump(1.seconds);
    expect(
      (_shown.evaluate().length, find.byType(KnobHandles).evaluate().length),
      (1, 0),
      reason: "the room sees the slide and nothing to drag",
    );
  });

  testWidgets("rows are added, typed in and removed", (tester) async {
    final player = Knob.text("player", "");
    final points = Knob.integer("points", 0, min: 0);
    final scores = Knob.rows(
      "scores",
      [player, points],
      [
        KnobValues({player: "Blue", points: 3}),
      ],
    );
    await tester.openControls(folder, slide: [scores]);
    await tester.tap(find.text("Add a row"));
    await tester.pumpAndSettle();
    final fields = _in("Scores", find.byType(TextField));
    await tester.tap(fields.at(2));
    await tester.enterText(fields.at(2), "Red");
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(folder.saved("scores"), [
      {"player": "Blue", "points": 3},
      {"player": "Red", "points": 0},
    ], reason: "the new row should be saved with its name");
    await tester.tap(find.byTooltip("Remove row 1"));
    await tester.pumpAndSettle();
    expect(folder.saved("scores"), [
      {"player": "Red", "points": 0},
    ], reason: "the first row should be gone");
  });

  testWidgets("handles keep their size however small the slide is drawn", (
    tester,
  ) async {
    Future<double> dot(Size window) async {
      await tester.pumpWidget(const SizedBox());
      await tester.openControls(
        folder,
        slide: [_place],
        size: window,
        canvas: const Size(1920, 1080),
      );
      return tester
          .getRect(
            find.descendant(
              of: _grip("Place"),
              matching: find.byType(CustomPaint),
            ),
          )
          .width;
    }

    final large = await dot(const Size(2400, 1600));
    expect(
      await dot(const Size(1000, 700)),
      closeTo(large, 0.5),
      reason: "a dot on a small slide should be as easy to take",
    );
  });

  testWidgets("a mouse over a line finds its handle on the slide", (
    tester,
  ) async {
    final studio = await tester.openControls(folder, slide: [_place]);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(_line("Place")));
    await tester.pumpAndSettle();
    expect(
      studio.activeControl,
      _place,
      reason: "the handle and its line should stand out together",
    );
    await mouse.moveTo(tester.getCenter(find.byType(KnobHandles)));
    await tester.pumpAndSettle();
    expect(
      studio.activeControl,
      isNull,
      reason: "the empty slide around a handle is not the handle",
    );
    await mouse.removePointer();
  });
}
