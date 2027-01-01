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

/// A space that loads for as long as [ready] says, on the left of the slide.
class _Room {
  _Room(String name, {Future<void> Function()? loads, bool hasBehind = false})
    : space = Space(
        name,
        place: const Place.rect(Rect.fromLTWH(0, 0, 200, 180)),
        light: _evening,
        loads: loads,
        behind: hasBehind
            ? (read) =>
                  (canvas, view) =>
                      canvas.drawPaint(Paint()..color = const Color(0xff203050))
            : null,
      );

  final Space space;

  late final box = Solid(
    "box",
    const Spot(60, 90, z: 20),
    (read) => const Shape.box(60, 60, 40, surface: Surface(brick)),
    space: space,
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
        room.box.to(const Spot(150, 90, z: 20), 1.seconds),
      ];
    });
    yield ref.stage(
      "returns",
      (ref) => [room.box.to(const Spot(60, 90, z: 20), 1.seconds)],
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
class _Kept implements FirstPictures {
  final pictures = <FirstLook, ui.Image>{};
  final asked = <FirstLook>[];

  /// The colour that stands for every picture there is, or null for the
  /// pictures themselves.
  ui.Image? always;

  @override
  ui.Image? find(FirstLook look) {
    asked.add(look);
    return (always ?? pictures[look])?.clone();
  }

  @override
  void expect(Set<String> moments) {}

  @override
  void keep(FirstLook look, ui.Image picture) => pictures[look] = picture;
}

/// A talk in a window of [_size], with what it kept from before.
class _Show {
  _Show(this.tester, List<Slide> slides, this.kept, {Overrides? overrides})
    : deck = Deck(
        title: "Talk",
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
          child: FirstPicturesScope(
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
    await first.step(40);
    await first.open(start: const PresentationPosition(0, 1));
    expect(kept.asked.last, isNot(look), reason: "Another stage");
  }, timeout: roomTime);

  testWidgets("a slide later in the talk shows its picture at once", (
    tester,
  ) async {
    final kept = _Kept();
    final first = _Show(tester, [const _Title(), _Opens(_Room("room"))], kept);
    await first.open();
    await first.step(5);
    first.presentor.nextStage();
    await first.step();
    await first.wait();
    final box = first.at(60, 90);
    await first.step(3);
    expect(kept.pictures, hasLength(1), reason: "It is for the next time");

    final show = _Show(tester, [
      const _Title(),
      _Opens(_Room("room", loads: () => Completer<void>().future)),
    ], kept);
    await show.open();
    await show.step(5);
    show.presentor.nextStage();
    await show.step();
    expect(
      show.at(60, 90),
      looksLike(box),
      reason: "The very first frame of the slide shows the red box",
    );
  }, timeout: roomTime);

  testWidgets("what goes wrong is told over the picture", (tester) async {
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
      looksLike(Color.alphaBlend(const Color(0xe6402020), _label)),
      reason: "The message lies over the picture, which stays",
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
      reason: "The slide says that it takes too long",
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
        FirstPicturesScope(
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

  testWidgets("a build makes the pictures that the talk then opens with", (
    tester,
  ) async {
    final folder = FirstPictureFolder(
      Directory.systemTemp.createTempSync("opening").path,
    );
    addTearDown(() => Directory(folder.path).deleteSync(recursive: true));
    await tester.runAsync(Engine.load);
    final show = _Show(tester, [
      const _Title(),
      _Opens(_Room("room")),
    ], _Kept());
    Future<MadeFirstPictures> make(String stamp) => tester.makeFirstPictures(
      show.deck,
      folder,
      stamp: stamp,
      width: _size.width,
    );

    final late = await tester.makeFirstPictures(
      show.deck,
      folder,
      stamp: "old",
      width: _size.width,
      within: Duration.zero,
    );
    expect(late.made, 0, reason: "There was no time for any");
    expect(
      late.problems,
      contains(contains("too long")),
      reason: "The presenter should hear why one is missing",
    );

    final made = await make("old");
    expect(made.problems, isEmpty, reason: "All can be drawn");
    expect(made.looks, hasLength(1), reason: "Light and dark show the same");
    expect(made.made, 1, reason: "There were none");
    expect((await make("old")).made, 0, reason: "They are all there");
    expect((await make("new")).made, 1, reason: "The talk has changed");

    Future<void> comeToTheRoom() async {
      await show.open();
      await show.step(5);
      show.presentor.nextStage();
      await show.step();
    }

    await comeToTheRoom();
    final look = show.kept.asked.last;
    final file = folder.find("$look", stamp: "new");
    expect(file, isNotNull, reason: "The talk should look for that picture");
    final still = await show.wait();
    expect(still, isNotNull, reason: "Setup: it shows itself");
    show.kept.pictures[look] = (await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(file!.readAsBytesSync());
      return (await codec.getNextFrame()).image;
    }))!;
    await comeToTheRoom();
    expect(
      _gapOf(await show.wait(), show.dots),
      lessThanOrEqualTo(2),
      reason: "The talk goes on from the picture of the build",
    );
  }, timeout: roomTime);
}
