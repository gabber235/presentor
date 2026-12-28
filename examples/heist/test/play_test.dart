import "dart:ui" as ui;

import "package:flutter/rendering.dart";
import "package:flutter/services.dart";
import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:heist/heist.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";
import "package:zxing2/qrcode.dart" as qr;

const _order = "When I reach for Send, yell STOP!";
const _watch = PresentationPosition(0, 4);
const _ask = PresentationPosition(6, 0);
const _code = 7;

void main() {
  setUpAll(loadAppFonts);

  for (final brightness in Brightness.values) {
    testWidgets("A phone reads the code in the ${brightness.name} theme", (
      tester,
    ) async {
      final take = await tester.take(heistDeck, _code, brightness: brightness);
      await take.seek(stage: 0);
      for (final scale in [1.0, .5]) {
        expect(
          await tester.decode(() => take.image(scale: scale)),
          _order,
          reason: "The projected code should scan at $scale of its size",
        );
      }
      final before = await take.png();
      await take.seek(stage: 0, time: 9.seconds);
      expect(
        await take.png(),
        before,
        reason: "Nothing should move while the room is scanning",
      );
    });
  }

  testWidgets("The film lasts two minutes and thirty two seconds", (
    tester,
  ) async {
    var length = Duration.zero;
    for (var slide = 0; slide < heistDeck.slides.length; slide++) {
      final take = await tester.take(heistDeck, slide);
      for (final step in take.script) {
        expect(
          step.duration,
          lessThanOrEqualTo(step.planned!),
          reason: "Every move of slide $slide should fit in its stretch",
        );
        length += step.planned!;
      }
    }
    expect(
      length,
      152.seconds,
      reason: "The stretches should add up to the film the script describes",
    );
  });

  testWidgets("The presenter stops the tape, turns it back and lets it run", (
    tester,
  ) async {
    final talk = await tester.open();
    talk.show.jumpTo(const PresentationPosition(0, 3));
    await talk.run(2);
    talk.show.nextStage();
    await talk.run(28);
    await tester.tapAt(const Offset(1680, 640));
    await talk.run(3);
    final held = await talk.picture();
    await talk.run(12);
    expect(
      held.differenceTo(await talk.picture()),
      lessThan(2),
      reason: "The tape should wait for as long as the presenter holds it",
    );
    await tester.dragFrom(const Offset(1700, 900), const Offset(-260, 0));
    await talk.run(2);
    expect(
      held.differenceTo(await talk.picture()),
      greaterThan(4),
      reason: "The wheel should turn the tape back to another frame",
    );
    await tester.tapAt(const Offset(1680, 640));
    await talk.run(2);
    expect(
      talk.show.position.value,
      _watch,
      reason: "Working the remote should not move the talk on",
    );
  });

  testWidgets("Both ways to lay the strip down work", (tester) async {
    final talk = await tester.open();
    talk.show.jumpTo(_ask);
    await talk.run(3);
    await tester.tapAt(const Offset(1500, 500));
    await talk.run(32);
    expect(
      await tester.decode(talk.image),
      isNot(_order),
      reason: "The strip the wrong way round should leave the code unread",
    );
    expect(
      talk.show.position.value,
      _ask,
      reason: "A wrong choice should leave the question open",
    );
    await talk.run(60);
    await tester.tapAt(const Offset(400, 500));
    await talk.run(70);
    expect(
      talk.show.position.value,
      const PresentationPosition(6, 1),
      reason: "The right choice should go on to the repair",
    );
    expect(
      await tester.decode(talk.image),
      _order,
      reason: "The strip in its place should bring the message back",
    );
  });

  testWidgets("Every stretch opens forwards, backwards and by a jump", (
    tester,
  ) async {
    final talk = await tester.open();
    final stops = [
      for (var slide = 0; slide < heistDeck.slides.length; slide++)
        for (
          var stage = 0;
          stage < talk.show.playthrough.stageCount(slide);
          stage++
        )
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
    view.physicalSize = const Size(1920, 1080);
    view.devicePixelRatio = 1;
    addTearDown(view.reset);
    final screen = GlobalKey();
    await pumpWidget(
      RepaintBoundary(
        key: screen,
        child: DeckApp(deck: heistDeck, themeMemory: ThemeModeMemory.none),
      ),
    );
    return _Talk(this, screen);
  }

  /// What a reader finds in a picture, or null when it finds nothing.
  Future<String?> decode(Future<ui.Image> Function() draw) async {
    final picture = await draw();
    final bytes = await runAsync(picture.toByteData);
    final sample = qr.RGBLuminanceSource(
      picture.width,
      picture.height,
      bytes!.buffer.asInt32List(),
    );
    picture.dispose();
    try {
      return qr.QRCodeReader()
          .decode(qr.BinaryBitmap(qr.HybridBinarizer(sample)))
          .text;
    } on qr.ReaderException {
      return null;
    }
  }
}

extension on Uint8List {
  /// How far two pictures lie apart, on average over their bytes.
  double differenceTo(Uint8List other) {
    var sum = 0;
    for (var i = 0; i < length; i++) {
      sum += (this[i] - other[i]).abs();
    }
    return sum / length;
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

  Future<ui.Image> image() async {
    final boundary =
        screen.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    return (await tester.runAsync(boundary.toImage))!;
  }

  Future<Uint8List> picture() async {
    final shown = await image();
    final bytes = await tester.runAsync(shown.toByteData);
    shown.dispose();
    return bytes!.buffer.asUint8List();
  }
}
