import "package:a_light_on_the_water/a_light_on_the_water.dart";
import "package:a_light_on_the_water/film.dart";
import "package:a_light_on_the_water/stock.dart";
import "package:flutter/foundation.dart";
import "package:flutter/rendering.dart";
import "package:flutter/services.dart";
import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";

const _still = PresentationPosition.start;
const _dial = PresentationPosition(2, 1);

void main() {
  setUpAll(() => loadAppFonts(package: "a_light_on_the_water"));

  test("Every move runs evenly", () {
    for (final stretch in chapters.values.expand((all) => all)) {
      for (final move in stretch.moves) {
        final places = [
          for (var i = 0; i <= 600; i++) move.curve.transform(i / 600),
        ];
        for (var i = 1; i < 600; i++) {
          final change = places[i + 1] - 2 * places[i] + places[i - 1];
          expect(
            change.abs(),
            lessThan(1e-4),
            reason: "${move.name} should not jerk at step $i of 600",
          );
        }
      }
    }
  });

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
