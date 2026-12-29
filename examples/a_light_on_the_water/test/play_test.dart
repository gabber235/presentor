import "dart:math";

import "package:a_light_on_the_water/a_light_on_the_water.dart";
import "package:a_light_on_the_water/camera.dart";
import "package:a_light_on_the_water/film.dart";
import "package:a_light_on_the_water/flight.dart";
import "package:a_light_on_the_water/pace.dart";
import "package:a_light_on_the_water/space.dart";
import "package:a_light_on_the_water/stock.dart";
import "package:a_light_on_the_water/view.dart";
import "package:flutter/foundation.dart";
import "package:flutter/rendering.dart";
import "package:flutter/services.dart";
import "package:flutter/widgets.dart" hide View;
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

const _still = PresentationPosition.start;
const _dial = PresentationPosition(2, 1);

void main() {
  setUpAll(() => loadAppFonts(package: "a_light_on_the_water"));

  test("The camera runs evenly through the whole film", () {
    _expectEven([for (var i = 0; i <= 97 * 60; i++) (3 + i / 60, i / 60)]);
  });

  for (final waits in [.1, .4, 1.0, 2.5, 7.0]) {
    test("The camera runs evenly when every click is $waits s late", () {
      final moments = <(double, double)>[];
      var clock = 0.0;
      var carried = 0.0;
      for (final stretch in story.stretches.skip(1)) {
        final frames = (stretch.seconds * 60).round();
        for (var i = 0; i < frames; i++, clock += 1 / 60) {
          final t = i / 60;
          final ahead = Coast(carried).ahead(t, stretch.seconds);
          moments.add((stretch.start + t + ahead, clock));
        }
        for (var i = 0; i < waits * 60; i++, clock += 1 / 60) {
          final t = i / 60;
          final end = stretch.start + stretch.seconds;
          moments.add((end + Coast(t).passed, clock));
        }
        carried = (waits * 60).ceil() / 60;
      }
      for (var i = 1; i < moments.length; i++) {
        expect(
          moments[i].$1 - moments[i - 1].$1,
          inInclusiveRange(-1e-3, 1.45 / 60),
          reason: "The story should not run back or rush at step $i",
        );
      }
      _expectEven(moments);
    });
  }

  testWidgets("The talk opens on the still and waits there", (tester) async {
    final talk = await tester.open();
    final opened = await talk.picture();
    expect(
      talk.show.position.value,
      _still,
      reason: "The talk should open on its first picture",
    );
    expect(
      opened.toSet().length,
      greaterThan(8),
      reason: "The first picture should be drawn, not an empty screen",
    );
    await talk.run(40);
    expect(
      await talk.picture(),
      opened,
      reason: "Nothing should move before the first click",
    );
  });

  testWidgets("Back from the first move restores the still", (tester) async {
    final talk = await tester.open();
    final opened = await talk.picture();
    talk.show.nextStage();
    await talk.run(30);
    expect(
      listEquals(await talk.picture(), opened),
      isFalse,
      reason: "The first click should set the picture in motion",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await talk.run(3);
    expect(
      talk.show.position.value,
      _still,
      reason: "Back should return to the first picture",
    );
    expect(
      await talk.picture(),
      opened,
      reason: "Back should restore exactly the picture the talk opened on",
    );
  });

  testWidgets("The sea keeps passing behind the needle", (tester) async {
    final talk = await tester.open();
    talk.show.jumpTo(_dial);
    await talk.run(110);
    final rested = await talk.picture();
    await talk.run(5);
    expect(
      listEquals(await talk.picture(), rested),
      isFalse,
      reason: "The last picture should stay alive while it waits",
    );
  });

  testWidgets("Every move fits in its stretch", (tester) async {
    for (var slide = 0; slide < aLightOnTheWaterDeck.slides.length; slide++) {
      final take = await tester.take(aLightOnTheWaterDeck, slide);
      for (final step in take.script) {
        expect(
          step.duration,
          lessThanOrEqualTo(step.planned!),
          reason: "Every move of slide $slide should fit in its stretch",
        );
      }
    }
  });

  testWidgets("Every stretch opens forwards, backwards and by a jump", (
    tester,
  ) async {
    final talk = await tester.open();
    final playthrough = talk.show.playthrough;
    final stops = [
      for (var slide = 0; slide < aLightOnTheWaterDeck.slides.length; slide++)
        for (var stage = 0; stage < playthrough.stageCount(slide); stage++)
          PresentationPosition(slide, stage),
    ];
    Future<void> check(PresentationPosition stop, String way) async {
      await talk.run(3);
      expect(
        talk.show.position.value,
        stop,
        reason: "Going $way should reach $stop",
      );
      expect(
        tester.takeException(),
        isNull,
        reason: "The picture at $stop should draw when going $way",
      );
    }

    await check(stops.first, "forwards");
    for (final stop in stops.skip(1)) {
      talk.show.nextStage();
      if (talk.show.position.value != stop) talk.show.nextStage();
      await check(stop, "forwards");
    }
    for (final stop in stops.reversed.skip(1)) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await check(stop, "backwards");
    }
    for (final stop in stops.reversed) {
      talk.show.jumpTo(stop);
      await check(stop, "by a jump");
    }
  });
}

/// Neither the look nor the place of the camera may change its speed at once.
/// How far it moves is counted in the distance to what passes by: the plane it
/// is in or, once it is above the chart, the chart.
void _expectEven(List<(double, double)> moments) {
  final views = [
    for (final (now, clock) in moments) Camera.path.at(now, clock),
  ];
  V3 own(int i) {
    final now = moments[i].$1;
    if (now > 58) return views[i].eye;
    return Flight(now).together.inside(views[i].eye);
  }

  final reach = [
    for (final (now, clock) in moments) exp(Camera.path.aim(now, clock).reach),
  ];
  double eye(int i) {
    final push = (own(i + 1) - own(i) * 2 + own(i - 1)).length * 3600;
    return push / max(reach[i], moments[i].$1 > 58 ? views[i].eye.z : 0);
  }

  double look(int i, double Function(View) of) =>
      (of(views[i + 1]) - 2 * of(views[i]) + of(views[i - 1])) * 3600;

  var before = <double>[];
  for (var i = 1; i + 1 < views.length; i++) {
    final push = [
      eye(i) * 57,
      look(i, (view) => view.bearing),
      look(i, (view) => view.tilt),
      look(i, (view) => view.roll),
      look(i, (view) => view.field),
    ];
    for (final (k, name) in [
      "eye",
      "bearing",
      "tilt",
      "roll",
      "field",
    ].indexed) {
      if (before.isEmpty || (moments[i].$1 - 58).abs() < .1) continue;
      expect(
        push[k],
        closeTo(before[k], 6),
        reason:
            "The $name should not jolt at second "
            "${moments[i].$1.toStringAsFixed(2)} of the story",
      );
    }
    before = push;
  }
}

extension on WidgetTester {
  Future<_Talk> open() async {
    view.physicalSize = const Size(960, 540);
    view.devicePixelRatio = .5;
    addTearDown(view.reset);
    final screen = GlobalKey();
    await pumpWidget(
      RepaintBoundary(
        key: screen,
        child: DeckApp(
          deck: aLightOnTheWaterDeck,
          themeMemory: ThemeModeMemory.none,
        ),
      ),
    );
    await runAsync(
      () => precacheImage(const StockImage(), element(find.byType(DeckApp))),
    );
    final talk = _Talk(this, screen);
    await talk.run(5);
    return talk;
  }
}

/// The deck as it runs in front of a room.
class _Talk {
  _Talk(this.tester, this.screen);

  final WidgetTester tester;
  final GlobalKey screen;

  Presentor get show => tester
      .widget<PresentationData>(find.byType(PresentationData).first)
      .presentor;

  /// Lets [ticks] tenths of a second pass.
  Future<void> run(int ticks) async {
    for (var i = 0; i < ticks; i++) {
      await tester.pump(100.ms);
    }
  }

  Future<Uint8List> picture() async {
    final boundary =
        screen.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final bytes = await tester.runAsync(() async {
      final shown = await boundary.toImage(pixelRatio: .25);
      final data = await shown.toByteData();
      shown.dispose();
      return data;
    });
    return bytes!.buffer.asUint8List();
  }
}
