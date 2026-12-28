import "dart:ui" as ui;

import "package:flutter/rendering.dart";
import "package:flutter/services.dart";
import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:heist/heist.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/presentor_test.dart";
import "package:zxing2/qrcode.dart" as qr;

void main() {
  setUpAll(loadAppFonts);

  testWidgets("The crew can stop, jog back and still read the final message", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final screen = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: screen,
        child: DeckApp(deck: heistDeck, themeMemory: ThemeModeMemory.none),
      ),
    );
    final player = tester
        .widget<PresentationData>(find.byType(PresentationData).first)
        .presentor;
    double tape() => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((w) => w.painter)
        .whereType<HeistOpening>()
        .first
        .t;
    Future<void> run(int ticks) async {
      for (var i = 0; i < ticks; i++) {
        await tester.pump(100.ms);
      }
    }

    final stops = [
      for (var i = 0; i < 7; i++) PresentationPosition(0, i),
      for (var i = 1; i <= 9; i++) PresentationPosition(i, 0),
    ];
    for (final stop in stops) {
      if (player.position.value != stop) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      }
      if (stop == const PresentationPosition(0, 4)) {
        await run(36);
        final before = tape();
        expect(
          before,
          inInclusiveRange(35, 36),
          reason: "The brake should be reachable during the first pass",
        );
        await tester.tapAt(const Offset(1580, 799));
        await run(11);
        expect(
          tape(),
          before,
          reason:
              "The remote should hold the frame while the presenter takes answers",
        );
        await tester.dragFrom(const Offset(1610, 963), const Offset(-110, 0));
        await tester.pump();
        expect(
          tape(),
          lessThan(before),
          reason: "Turning the thumbwheel back should reveal an earlier frame",
        );
        await tester.tapAt(const Offset(1580, 799));
        await run(5);
        expect(
          tape(),
          greaterThan(before),
          reason: "Release should return to the running tape",
        );
      }
      await run(stop.slide == 0 ? 110 : 5);
      expect(
        player.position.value,
        stop,
        reason: "The right arrow should reach $stop",
      );
      expect(
        tester.takeException(),
        isNull,
        reason: "The picture at $stop should render cleanly",
      );
      if (stop == const PresentationPosition(7, 0)) {
        final boundary =
            screen.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final order = await tester.runAsync(() async {
          final picture = await boundary.toImage();
          final bytes = await picture.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          final sample = qr.RGBLuminanceSource(
            picture.width,
            picture.height,
            bytes!.buffer.asInt32List(),
          );
          picture.dispose();
          return qr.QRCodeReader()
              .decode(qr.BinaryBitmap(qr.HybridBinarizer(sample)))
              .text;
        });
        expect(
          order,
          "When I reach for Send, yell STOP!",
          reason:
              "Reading the projected paper should give the room only its private line",
        );
      }
    }
    for (final stop in stops.reversed.skip(1)) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await run(15);
      expect(
        player.position.value,
        stop,
        reason: "The left arrow should revisit $stop",
      );
      expect(
        tester.takeException(),
        isNull,
        reason: "Going back to $stop should preserve its artwork",
      );
    }
  });
}
