import "dart:math" as math;
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/rendering.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_banner/banner_view.dart";
import "package:presentor_banner/timeline.dart";

// These tests draw the banner's real frames, as the film does, and look at
// the pixels.

/// Frames per second of the film.
const fps = 30;

/// Room drawn around the banner, so a part that leaves it is still seen.
const around = 80;

/// How far from the banner's edges every moving part and the glow stay.
const margin = 6;

final _key = GlobalKey();

/// Shows [picture] and returns a function that draws it at a second.
Future<Future<Uint8List> Function(double time)> _drawer(
  WidgetTester tester,
  Brightness brightness, {
  required bool castOnly,
  double room = 0,
}) async {
  tester.view
    ..physicalSize = Size(
      bannerSize.width + 2 * room,
      bannerSize.height + 2 * room,
    )
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final time = ValueNotifier(0.0);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(brightness),
      home: RepaintBoundary(
        key: _key,
        child: Padding(
          padding: EdgeInsets.all(room),
          child: ValueListenableBuilder(
            valueListenable: time,
            builder: (context, at, _) =>
                BannerPicture(time: at, castOnly: castOnly),
          ),
        ),
      ),
    ),
  );
  return (at) async {
    time.value = at;
    await tester.pump();
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(_key),
    );
    return (await tester.runAsync(() async {
      final image = await boundary.toImage();
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        return data!.buffer.asUint8List();
      } finally {
        image.dispose();
      }
    }))!;
  };
}

void main() {
  for (final brightness in Brightness.values) {
    testWidgets(
      "nothing that moves or glows reaches the ${brightness.name} banner's edges",
      (tester) async {
        final draw = await _drawer(
          tester,
          brightness,
          castOnly: true,
          room: around.toDouble(),
        );
        final width = (bannerSize.width + 2 * around).round();
        final inside = Rect.fromLTRB(
          around + margin.toDouble(),
          around + margin.toDouble(),
          around + bannerSize.width - margin,
          around + bannerSize.height - margin,
        );
        final outside = <String>[];
        final frames = (Acts.loop * fps).floor();
        for (var frame = 0; frame < frames; frame++) {
          final pixels = await draw(frame / fps);
          for (var i = 3; i < pixels.length; i += 4) {
            if (pixels[i] == 0) continue;
            final x = (i ~/ 4) % width;
            final y = (i ~/ 4) ~/ width;
            if (!inside.contains(Offset(x + 0.5, y + 0.5))) {
              outside.add(
                "frame $frame (${(frame / fps).toStringAsFixed(2)}s) at "
                "${x - around}, ${y - around}",
              );
              break;
            }
          }
        }
        expect(outside, isEmpty, reason: outside.take(20).join("\n"));
      },
    );

    testWidgets("the ${brightness.name} banner wraps without a seam", (
      tester,
    ) async {
      final draw = await _drawer(tester, brightness, castOnly: false);
      final first = await draw(0);
      // The film's last frame, and the one before the wrap of a 60 fps film.
      for (final last in [Acts.loop - 1 / fps, Acts.loop - 1 / 60]) {
        final end = await draw(last);
        var most = 0;
        for (var i = 0; i < first.length; i++) {
          most = math.max(most, (first[i] - end[i]).abs());
        }
        expect(most, 0, reason: "the frame at ${last}s differs by $most");
      }
    });
  }
}
