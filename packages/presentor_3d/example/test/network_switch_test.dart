import "dart:math";
import "dart:ui" as ui;

import "package:flutter/rendering.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart" hide Switch;
import "package:network_switch/network_switch.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";
import "package:presentor_3d/src/render/space_view.dart";
import "package:vector_math/vector_math.dart" show Vector3;

const _size = Size(960, 540);

/// How long a test may take that waits for the light of the room. Without a
/// card that takes minutes, and longer when tests run side by side.
const _roomTime = Timeout(Duration(minutes: 30));

/// The talk, played a frame at a time.
class _Show {
  _Show(this.tester, {Map<String, double> speeds = const {}})
    : presentor = Presentor(
        signals: Signals(
          overrides: Overrides({
            for (final MapEntry(:key, :value) in speeds.entries)
              StudioSetting.speed.on(key): value,
          }),
        ),
        slides: networkSwitchDeck.slides,
      ) {
    addTearDown(presentor.dispose);
    presentor.tick(Duration.zero);
  }

  final WidgetTester tester;
  final Presentor presentor;
  final _key = GlobalKey();
  int _frames = 0;

  RenderSpace get space =>
      RenderSpace.of(tester.renderObject(find.byType(SpaceView)))!;

  Future<void> show() => tester.runAsync(() async {
    tester.view
      ..physicalSize = _size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: RepaintBoundary(
          key: _key,
          child: PresentationData(
            presentor: presentor,
            signals: presentor.signals,
            child: const LiveMode(
              enabled: false,
              child: FittedBox(
                child: SizedBox(width: 1920, height: 1080, child: World()),
              ),
            ),
          ),
        ),
      ),
    );
  });

  void step() => presentor.tick((++_frames).frames);

  Future<void> settle() => tester.runAsync(() async {
    do {
      await tester.pump(const Duration(milliseconds: 16));
      await Future<void>.delayed(const Duration(milliseconds: 1));
    } while (!space.isReady);
  });

  /// The colour at [at] on the screen.
  Future<Color> look(Offset at) async => (await tester.runAsync(() async {
    final boundary =
        _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage();
    final dots = (await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    ))!;
    final i = (at.dy.round() * image.width + at.dx.round()) * 4;
    image.dispose();
    return Color.fromARGB(
      255,
      dots.getUint8(i),
      dots.getUint8(i + 1),
      dots.getUint8(i + 2),
    );
  }))!;
}

void main() {
  for (final speed in [1.0, .8]) {
    for (final wait in [.4, 1.5, 3.0]) {
      testWidgets("the camera flies on at a press after $wait s, "
          "with the stage at $speed times its speed", (tester) async {
        final show = _Show(
          tester,
          speeds: {"room/low": speed, "room/past": speed},
        );
        await show.show();
        show.presentor.nextStage();
        for (var frame = 0; frame < 300; frame++) {
          show.step();
        }
        show.presentor.nextStage();
        expect(
          show.presentor.position.value.slide,
          1,
          reason: "The room comes after the diagram",
        );

        final seen = <Vector3>[];
        final speeds = <double>[];
        void fly(int frames) {
          for (var frame = 0; frame < frames; frame++) {
            show.step();
            seen.add(show.space.sight.eye);
          }
        }

        final presses = <int>[];
        for (final frames in [(wait * 60).round(), 150, 400]) {
          fly(frames);
          presses.add(seen.length - 1);
          show.presentor.nextStage();
        }

        var roughest = 0.0;
        Vector3? before;
        for (var at = 1; at < seen.length; at++) {
          final move = seen[at] - seen[at - 1];
          speeds.add(move.length);
          if (before != null) {
            roughest = max(roughest, move.distanceTo(before));
          }
          before = move;
        }
        final top = speeds.reduce(max);
        final atPresses = [
          for (final press in presses.take(2))
            "${(speeds[press - 1] / top * 100).round()} percent of top speed, "
                "change ${((seen[press + 1] - seen[press]).distanceTo(seen[press] - seen[press - 1]) / top * 100).toStringAsFixed(1)}",
        ];
        debugPrint(
          "EVEN wait $wait speed $speed: "
          "${(roughest / top * 100).toStringAsFixed(1)} percent; $atPresses",
        );
        expect(
          roughest / top,
          lessThan(.06),
          reason: "No press should show in how the camera moves",
        );
        expect(
          speeds[presses.first - 1],
          greaterThan(0),
          reason: "The first press comes while the camera flies",
        );
        for (final press in presses.take(2)) {
          expect(
            speeds.sublist(press, press + 12).reduce(min),
            greaterThan(speeds[press - 1] * .6),
            reason: "It should not stop at a press",
          );
        }
      });
    }
  }

  testWidgets("a port lights up when it is clicked while the switch turns", (
    tester,
  ) async {
    final show = _Show(tester);
    await show.show();
    show.presentor.nextStage();
    for (var frame = 0; frame < 110; frame++) {
      show.step();
    }
    await show.settle();
    final port = show.presentor.signals
        .read(Cast.onStage)
        .actors
        .whereType<Solid>()
        .singleWhere((it) => it.name == "port 3");
    Offset at() => show.space.localToGlobal(
      show.space.project(port, Vector3(10, 6, 3))!.at,
    );
    final before = await show.look(at());
    expect(before.r, lessThan(.3), reason: "The port is dark");
    final place = at();
    await tester.tapAt(place);
    for (var frame = 0; frame < 6; frame++) {
      show.step();
    }
    await show.settle();
    expect(
      (at() - place).distance,
      greaterThan(.5),
      reason: "The switch is still turning",
    );
    expect(
      (await show.look(at())).r,
      greaterThan(.7),
      reason: "The port that was clicked should light up",
    );
  }, timeout: _roomTime);
}
