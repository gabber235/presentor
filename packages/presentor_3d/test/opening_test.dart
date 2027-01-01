import "dart:async";
import "dart:io";
import "dart:math";
import "dart:ui" as ui;

import "package:flutter/rendering.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart" hide Switch;
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";
import "package:presentor_3d/src/render/engine.dart";
import "package:presentor_3d/src/render/opening.dart";
import "package:presentor_3d/src/render/pace.dart";
import "package:presentor_3d/src/render/space_view.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_test/presentor_test.dart" hide Shape;

import "room.dart";
import "support.dart";

const _size = Size(320, 180);
const _label = Color(0xff20a040);
const _evening = Light(
  sun: 0,
  power: .5,
  sky: Sky(
    zenith: Color(0xff102040),
    horizon: Color(0xff304060),
    ground: Color(0xff80a0c0),
  ),
);

/// How much the camera shows at first, for an author to change in Studio.
final _far = Knob.number("far", 200);

/// A page that looks the same on every screen.
class _Plain extends CustomPainter {
  const _Plain();

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawPaint(Paint()..color = _label);

  @override
  bool shouldRepaint(_Plain oldDelegate) => false;
}

/// A space that loads for as long as [ready] says, on the left of the slide.
class _Room {
  _Room(
    String name, {
    Future<void> Function()? loads,
    bool hasBehind = false,
    this.page,
    this.later,
  }) : space = Space(
         name,
         place: const Place.rect(Rect.fromLTWH(0, 0, 200, 180)),
         light: _evening,
         loads: loads,
         behind: hasBehind
             ? (read) =>
                   (canvas, view) => canvas.drawPaint(
                     Paint()..color = const Color(0xff203050),
                   )
             : null,
       );

  final Space space;

  /// What is printed on the box.
  final WidgetBuilder? page;

  /// What is printed on a sheet that comes while the box moves.
  final WidgetBuilder? later;

  late final box = Solid(
    "box",
    const Spot(60, 90, z: 20),
    (read) => const Shape.box(60, 60, 40, surface: Surface(brick)),
    space: space,
    page: page,
  );

  late final sheet = Solid(
    "sheet",
    const Spot(100, 40, z: 20),
    (read) => const Shape.box(30, 30, 10, surface: Surface(brick)),
    space: space,
    page: later,
  );
}

/// A slide with a [room] on the left and plain writing on the right.
class _Opens extends Slide {
  const _Opens(this.room);

  final _Room room;

  @override
  String get id => "opens";

  @override
  bool get hasFooter => false;

  @override
  Turn turn(AnimationRef ref) => const Turn.cut();

  @override
  Widget build(BuildContext context) => const Align(
    alignment: Alignment.bottomRight,
    child: SizedBox(width: 60, height: 40, child: ColoredBox(color: _label)),
  );

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("moves", (ref) {
      final far = ref.read(_far);
      return [
        ref.leaveOthers([room.space, room.box], duration: Duration.zero),
        [
          room.space.camera.set(
            Shot.page(
              part: Rect.fromCenter(
                center: const Offset(100, 90),
                width: far,
                height: far * .9,
              ),
            ),
          ),
          room.space.fadeIn(duration: 0.ms),
          room.box.fadeIn(duration: 0.ms),
        ].all(),
        [
          if (room.later != null) room.sheet.fadeIn(duration: 1.seconds),
          room.box.to(const Spot(150, 90, z: 20), 1.seconds),
        ].all(),
      ];
    });
    yield ref.stage(
      "returns",
      (ref) => [room.box.to(const Spot(60, 90, z: 20), 1.seconds)],
    );
  }
}

/// A slide with [spaces] side by side.
class _Spaces extends Slide {
  const _Spaces(this.spaces);

  final List<Space> spaces;

  @override
  String get id => "spaces";

  @override
  bool get hasFooter => false;

  @override
  Turn turn(AnimationRef ref) => const Turn.cut();

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage(
      "are there",
      (ref) => [
        ref.leaveOthers(spaces, duration: Duration.zero),
        [for (final space in spaces) space.fadeIn(duration: 0.ms)].all(),
      ],
    );
  }
}

class _Title extends Slide {
  const _Title();

  @override
  String get id => "title";

  @override
  bool get hasFooter => false;

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("is up", (ref) sync* {});
  }
}

/// Keeps pictures for as long as a test goes on.
class _Kept implements FirstPicture {
  final pictures = <String, ui.Image>{};
  final asked = <String>[];

  @override
  bool keeps = true;

  /// The colour that stands for every picture there is, or null for the
  /// pictures themselves.
  ui.Image? always;

  @override
  ui.Image? find(String look) {
    asked.add(look);
    return (always ?? pictures[look])?.clone();
  }

  @override
  void keep(String look, ui.Image picture) => pictures[look] = picture;
}

/// A talk in a window of [_size], with what it kept from before.
class _Show {
  _Show(
    this.tester,
    List<Slide> slides,
    this.kept, {
    Overrides? overrides,
    bool secrets = false,
  }) : deck = Deck(
         title: "Talk",
         secrets: secrets,
         slides: slides,
         designSize: _size,
         overrides: overrides ?? Overrides.none,
       );

  final WidgetTester tester;
  final Deck deck;
  final _Kept kept;
  final _key = GlobalKey();
  late ByteData _dots;

  Future<void> open({
    PresentationPosition start = PresentationPosition.start,
    Brightness brightness = Brightness.light,
  }) async {
    tester.view
      ..physicalSize = _size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(Engine.load);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: deck.themeFor(brightness),
        home: RepaintBoundary(
          key: _key,
          child: FirstPictureScope(
            kept,
            child: Builder(
              builder: (context) => deck.build(context, start: start),
            ),
          ),
        ),
      ),
    );
    await step();
  }

  Presentor get presentor => tester
      .widget<PresentationData>(find.byType(PresentationData).first)
      .presentor;

  RenderSpace get space =>
      RenderSpace.of(tester.renderObject(find.byType(Presentation)))!;

  Future<void> step([int frames = 1]) async {
    for (var frame = 0; frame < frames; frame++) {
      await tester.runAsync(() => Future<void>.delayed(2.ms));
      await tester.pump(16.ms);
    }
    await _look();
  }

  /// Goes on until the talk does, and gives the frame before that.
  Future<ByteData> wait() async {
    while (true) {
      final before = _dots;
      await step();
      if (!presentor.held.value) return before;
    }
  }

  Future<void> _look() => tester.runAsync(() async {
    final boundary =
        _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage();
    _dots = (await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    ))!;
    image.dispose();
  });

  ByteData get dots => _dots;

  Color at(double x, double y) {
    final i = (y.round() * _size.width.toInt() + x.round()) * 4;
    return Color.fromARGB(
      _dots.getUint8(i + 3),
      _dots.getUint8(i),
      _dots.getUint8(i + 1),
      _dots.getUint8(i + 2),
    );
  }
}

/// A window before the platform has said which screen it is on, as Flutter
/// has it on Linux until the window is made.
class _WindowWithoutScreen extends TestFlutterView {
  _WindowWithoutScreen(TestFlutterView window)
    : super(
        view: window,
        platformDispatcher: window.platformDispatcher,
        display: window.display,
      );

  @override
  TestDisplay get display => throw StateError("It is on no screen yet.");
}

/// How far the most different parts of two frames are apart, of 255.
int _gapOf(ByteData a, ByteData b) {
  var most = 0;
  for (var at = 0; at < a.lengthInBytes; at++) {
    most = max(most, (a.getUint8(at) - b.getUint8(at)).abs());
  }
  return most;
}

Future<ui.Image> _plain(Color color) {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(Offset.zero & _size, Paint()..color = color);
  return recorder.endRecording().toImage(320, 180);
}

void main() {
  setUp(Playthrough.forgetShared);

  testWidgets("the second time a talk opens with the picture it goes on from", (
    tester,
  ) async {
    final kept = _Kept();
    final first = _Show(tester, [_Opens(_Room("room", hasBehind: true))], kept);
    await first.open();
    expect(
      first.at(100, 90),
      looksLike(_evening.onGround),
      reason: "Without a picture it shows the colour of its ground",
    );
    expect(first.at(290, 160), looksLike(_label), reason: "2D is there");
    await first.wait();
    await first.step(3);
    expect(kept.pictures, hasLength(1), reason: "It is for the next time");

    final gate = Completer<void>();
    final show = _Show(tester, [
      _Opens(_Room("room", hasBehind: true, loads: () => gate.future)),
    ], kept);
    await show.open();
    await show.step(30);
    final presentor = show.presentor;
    expect(
      show.space.isWarm,
      isFalse,
      reason: "Setup: the space cannot show itself yet",
    );
    expect(presentor.held.value, isTrue, reason: "The talk waits for it");
    expect(
      presentor.visitTime,
      lessThanOrEqualTo(1.frames),
      reason: "No time passes but that of the frame the slide came in",
    );
    expect(
      show.at(60, 90).r,
      greaterThan(show.at(60, 90).b),
      reason: "The picture shows the red box",
    );
    expect(show.at(290, 160), looksLike(_label), reason: "2D is there");

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await show.step(10);
    expect(
      presentor.position.value,
      PresentationPosition.start,
      reason: "An impatient press skips nothing",
    );

    gate.complete();
    final still = await show.wait();
    expect(
      _gapOf(still, show.dots),
      lessThanOrEqualTo(2),
      reason: "The step from the picture to the space should not be seen",
    );
    expect(kept.pictures, hasLength(1), reason: "The picture was still right");
    final live = show.dots;
    await show.step(30);
    expect(_gapOf(live, show.dots), greaterThan(30), reason: "It moves now");
    expect(
      presentor.position.value.stage,
      0,
      reason: "The stage plays before the press counts",
    );
    await show.step(150);
    expect(
      presentor.position.value,
      const PresentationPosition(0, 1),
      reason: "The press counts now",
    );
  }, timeout: roomTime);

  testWidgets("a talk opens in a window that is on no screen yet", (
    tester,
  ) async {
    final never = Completer<void>();
    final deck = Deck(
      title: "Talk",
      slides: [_Opens(_Room("room", loads: () => never.future))],
    );
    await tester.pumpWidget(
      View(
        view: _WindowWithoutScreen(tester.view),
        child: MaterialApp(home: Builder(builder: deck.build)),
      ),
      wrapWithView: false,
    );
    await tester.pump(16.ms);
    expect(
      tester.takeException(),
      isNull,
      reason: "How often the screen refreshes is not needed before the 3D is",
    );
    expect(
      RenderSpace.of(tester.renderObject(find.byType(Presentation))),
      isNotNull,
      reason: "The space is there and gets ready",
    );
  });

  testWidgets("the 3D starts once the window shows the app", (tester) async {
    final never = Completer<void>();
    var isLoading = false;
    final room = _Room(
      "room",
      loads: () {
        isLoading = true;
        return never.future;
      },
    );
    tester.binding.deferFirstFrame();
    final show = _Show(tester, [_Opens(room)], _Kept());
    await show.open();
    tester.view.physicalSize = const Size(1, 1);
    await show.step(5);
    expect(
      isLoading,
      isFalse,
      reason: "It would hold up the picture that the app waits for",
    );
    tester.binding.allowFirstFrame();
    await show.step(5);
    expect(
      isLoading,
      isFalse,
      reason: "The window would stay black, as it has no size before this",
    );
    tester.view.physicalSize = _size;
    await show.step(5);
    expect(isLoading, isTrue, reason: "The app is on the screen now");
  });

  testWidgets("a slide that left before the window shows starts no 3D", (
    tester,
  ) async {
    var isLoading = false;
    final room = _Room("room", loads: () async => isLoading = true);
    tester.binding.deferFirstFrame();
    final show = _Show(tester, [_Opens(room)], _Kept());
    await show.open();
    await tester.pumpWidget(const SizedBox());
    tester.binding.allowFirstFrame();
    for (var frame = 0; frame < 5; frame++) {
      await tester.runAsync(() => Future<void>.delayed(2.ms));
      await tester.pump(16.ms);
    }
    expect(isLoading, isFalse, reason: "Nobody will see it");
  });

  testWidgets("a picture of something else is not shown", (tester) async {
    final kept = _Kept();
    final first = _Show(tester, [_Opens(_Room("room"))], kept);
    await first.open();
    await first.wait();
    await first.step(3);
    final look = kept.pictures.keys.single;

    final moved = _Show(
      tester,
      [_Opens(_Room("room"))],
      kept,
      overrides: Overrides({StudioSetting.knob.on(_far.name): 500.0}),
    );
    await moved.open();
    expect(
      kept.asked.last,
      isNot(look),
      reason: "Studio moved where the camera begins",
    );
    expect(
      moved.at(60, 90),
      moved.at(180, 20),
      reason: "The space should show nothing of before",
    );

    await first.open();
    expect(kept.asked.last, look, reason: "As it was, the picture is right");
  }, timeout: roomTime);

  testWidgets("only the moment a talk opens with has a picture", (
    tester,
  ) async {
    final kept = _Kept();
    final later = _Show(tester, [const _Title(), _Opens(_Room("room"))], kept);
    await later.open();
    await later.step(5);
    later.presentor.nextStage();
    await later.step();
    await later.wait();
    await later.step(3);
    for (final start in const [
      PresentationPosition(0, 1),
      PresentationPosition(1),
    ]) {
      await later.open(start: start);
      await later.wait();
      await later.step(3);
    }
    expect(kept.asked, isEmpty, reason: "It shows the ground or the slide");
    expect(kept.pictures, isEmpty, reason: "Nobody would look for it");
  }, timeout: roomTime);

  testWidgets("what changes while it loads is no picture of the opening", (
    tester,
  ) async {
    final kept = _Kept()..always = await tester.runAsync(() => _plain(_label));
    for (final isPutBack in [false, true]) {
      final gate = Completer<void>();
      final room = _Room("room", loads: () => gate.future);
      final show = _Show(tester, [_Opens(room)], kept);
      await show.open();
      await show.step(3);
      expect(show.at(60, 90), looksLike(_label), reason: "Setup: a picture");
      final place = show.presentor.signals.read(room.box.place);
      show.presentor.signals.set(room.box.place, const Spot(145, 90, z: 20));
      await show.step(2);
      expect(
        show.at(60, 90),
        isNot(looksLike(_label)),
        reason: "The box is somewhere else now",
      );
      if (isPutBack) show.presentor.signals.set(room.box.place, place);
      kept.always = null;
      gate.complete();
      await show.step();
      await show.wait();
      await show.step(6);
      expect(
        kept.pictures,
        isEmpty,
        reason: "The next audience would begin where this one was",
      );
      kept.always = await tester.runAsync(() => _plain(_label));
    }
  }, timeout: roomTime);

  testWidgets("two spaces at once have no picture", (tester) async {
    final kept = _Kept();
    final show = _Show(tester, [
      _Spaces([
        for (final (left, color) in const [
          (0.0, Color(0xffbb5522)),
          (160.0, Color(0xff2255bb)),
        ])
          Space(
            "room",
            place: Place.rect(Rect.fromLTWH(left, 0, 160, 180)),
            light: _evening,
            behind: (read) =>
                (canvas, view) => canvas.drawPaint(Paint()..color = color),
          ),
      ]),
    ], kept);
    await show.open();
    await show.wait();
    await show.step(4);
    expect(
      show.at(50, 90),
      isNot(looksLike(show.at(240, 90), within: 20)),
      reason: "Setup: they look different",
    );
    expect(kept.asked, isEmpty, reason: "One could show that of the other");
    expect(kept.pictures, isEmpty, reason: "Nothing tells them apart");
  }, timeout: roomTime);

  testWidgets("a talk that keeps secrets has no picture", (tester) async {
    final kept = _Kept();
    final show = _Show(tester, [_Opens(_Room("room"))], kept, secrets: true);
    await show.open();
    tester
        .widgetList<SecretMode>(find.byType(SecretMode))
        .firstWhere((mode) => mode.control != null)
        .control!
        .reveal();
    await show.wait();
    await show.step(4);
    expect(kept.asked, isEmpty, reason: "It may show an answer from before");
    expect(kept.pictures, isEmpty, reason: "The answer was on the screen");
  }, timeout: roomTime);

  testWidgets(
    "a page that may look different on another screen has no picture",
    (tester) async {
      Color colorIn(BuildContext context) => MediaQuery.highContrastOf(context)
          ? const Color(0xff00ff00)
          : const Color(0xffff0000);
      for (final (what, page) in <(String, WidgetBuilder)>[
        ("reads the screen", (context) => ColoredBox(color: colorIn(context))),
        (
          "reads it for a drawing",
          (context) => ColorFiltered(
            colorFilter: ColorFilter.mode(colorIn(context), BlendMode.src),
            child: const CustomPaint(painter: _Plain()),
          ),
        ),
        (
          "has a widget that may",
          (context) => CustomPaint(
            painter: const _Plain(),
            child: Builder(
              builder: (context) => ColoredBox(color: colorIn(context)),
            ),
          ),
        ),
      ]) {
        final kept = _Kept();
        final show = _Show(tester, [_Opens(_Room("room", page: page))], kept);
        await show.open();
        await show.wait();
        await show.step(3);
        expect(
          kept.asked,
          isEmpty,
          reason: "It $what: an old one may be wrong",
        );
        expect(kept.pictures, isEmpty, reason: "It $what: so may this one");
      }
    },
    timeout: roomTime,
  );

  testWidgets("a page that looks the same everywhere or comes later keeps it", (
    tester,
  ) async {
    for (final (what, room) in [
      (
        "is a plain drawing",
        _Room("room", page: (context) => const CustomPaint(painter: _Plain())),
      ),
      ("comes later", _Room("room", later: (context) => const Text("later"))),
    ]) {
      final kept = _Kept();
      final show = _Show(tester, [_Opens(room)], kept);
      await show.open();
      await show.wait();
      await show.step(3);
      expect(kept.pictures, hasLength(1), reason: "The page $what");
    }
  }, timeout: roomTime);

  testWidgets("who keeps no new picture is given none", (tester) async {
    final kept = _Kept()..keeps = false;
    final show = _Show(tester, [_Opens(_Room("room"))], kept);
    await show.open();
    await show.wait();
    await show.step(3);
    expect(kept.asked, isNotEmpty, reason: "Setup: it looked for one");
    expect(kept.pictures, isEmpty, reason: "A built app has nowhere to put it");
  }, timeout: roomTime);

  testWidgets("what goes wrong is told once the talk goes on", (tester) async {
    addTearDown(() => CardWatch.patience = 20.seconds);
    CardWatch.patience = 1.seconds;
    final kept = _Kept()..always = await tester.runAsync(() => _plain(_label));
    final report = FlutterError.onError;
    FlutterError.onError = (_) {};
    final fails = _Show(tester, [
      _Opens(_Room("room", loads: () async => throw StateError("gone"))),
    ], kept);
    await fails.open();
    await fails.step(10);
    FlutterError.onError = report;
    expect(
      fails.at(3, 3),
      looksLike(Color.alphaBlend(const Color(0xe6402020), fails.at(250, 20))),
      reason: "The message lies over the slide, as the picture is of before",
    );
    expect(
      fails.at(100, 100),
      isNot(looksLike(_label, within: 20)),
      reason: "The slide says what is wrong",
    );
    expect(fails.presentor.held.value, isFalse, reason: "The talk goes on");

    final never = _Show(tester, [
      _Opens(_Room("room", loads: () => Completer<void>().future)),
    ], kept);
    await never.open();
    await never.step(10);
    expect(never.presentor.held.value, isTrue, reason: "It may still come");
    expect(never.at(100, 100), looksLike(_label), reason: "Nothing is wrong");
    await tester.runAsync(() => Future<void>.delayed(1200.ms));
    await never.step(3);
    expect(never.presentor.held.value, isFalse, reason: "The talk goes on");
    expect(
      never.at(100, 100),
      isNot(looksLike(_label, within: 20)),
      reason: "The slide says that it is still loading",
    );
    expect(
      never.space.waitsFor,
      allOf(startsWith("the scene to load"), endsWith('in 3D scene "room"')),
      reason: "Who waits for it should read what is missing, and where",
    );
  }, timeout: roomTime);

  testWidgets("a film and a still wait for the space itself", (tester) async {
    final kept = _Kept()..always = await tester.runAsync(() => _plain(_label));
    await tester.runAsync(Engine.load);
    final deck = Deck(
      title: "Talk",
      slides: [_Opens(_Room("room"))],
      designSize: _size,
    );
    for (final use in [DrawnFor.still, DrawnFor.film]) {
      final key = GlobalKey();
      await tester.pumpWidget(
        FirstPictureScope(
          kept,
          child: RepaintBoundary(
            key: key,
            child: deck.still(
              0,
              stage: 0,
              brightness: Brightness.light,
              use: use,
            ),
          ),
        ),
      );
      await tester.waitUntilReady(tester.renderObject(find.byType(World)));
      expect(kept.asked, isEmpty, reason: "$use looks for no picture");
      await tester.pumpWidget(const SizedBox());
    }
  }, timeout: roomTime);

  testWidgets("a build makes the picture that the talk then opens with", (
    tester,
  ) async {
    final root = Directory.systemTemp.createTempSync("opening");
    addTearDown(() => root.deleteSync(recursive: true));
    final file = FirstPictureFile.of(root.path, "talk");
    await tester.runAsync(Engine.load);
    final show = _Show(tester, [_Opens(_Room("room"))], _Kept());
    Future<MadeFirstPicture> make(String stamp, [Deck? deck]) =>
        tester.makeFirstPicture(
          deck ?? show.deck,
          file,
          stamp: stamp,
          width: _size.width,
        );

    for (final (what, why, deck) in [
      ("keeps secrets", "secrets", show.deck.copyWith(secrets: true)),
      (
        "opens without 3D",
        "3D scene",
        _Show(tester, [const _Title(), _Opens(_Room("room"))], _Kept()).deck,
      ),
    ]) {
      final none = await make("old", deck);
      expect(none.has, isFalse, reason: "The talk $what");
      expect(none.said, contains(why), reason: "It says why");
      expect(file.read(), isNull, reason: "The talk $what");
    }

    Future<void> makesNew(String stamp, String why) async {
      final made = await make(stamp);
      expect(made.has, isTrue, reason: made.said);
      expect(made.said, "It is new.", reason: why);
      expect(file.read()?.stamp, stamp, reason: "It is that of this app");
    }

    await makesNew("old", "There was none");
    final old = file.file.readAsBytesSync();
    final again = await make("old");
    expect(again.has, isTrue, reason: again.said);
    expect(again.said, "It is up to date.", reason: "It is there");
    expect(file.file.readAsBytesSync(), old, reason: "Nothing is made anew");
    file.file.writeAsBytesSync(old.sublist(0, old.length ~/ 2));
    await makesNew("old", "The file was broken");
    file.file.deleteSync();
    await makesNew("old", "The file was gone");
    await makesNew("new", "The talk has changed");

    await show.open();
    final kept = file.read()!;
    expect(
      show.kept.asked.last,
      kept.look,
      reason: "The talk should look for that picture",
    );
    await show.wait();
    show.kept.pictures[kept.look] = (await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(kept.png);
      return (await codec.getNextFrame()).image;
    }))!;
    await show.open();
    expect(
      _gapOf(await show.wait(), show.dots),
      lessThanOrEqualTo(2),
      reason: "The talk goes on from the picture of the build",
    );
  }, timeout: roomTime);
}
