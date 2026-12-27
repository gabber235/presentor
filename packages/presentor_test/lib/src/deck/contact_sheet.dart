import "dart:math";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";

/// How many moments a contact sheet shows side by side.
const sheetColumns = 4;

/// One picture of a contact sheet and what it shows.
class SheetCell {
  /// The [image], which the caller disposes, below its [label].
  const SheetCell(this.label, this.image);

  /// What the picture shows, such as its stage and time.
  final String label;

  /// The picture.
  final ui.Image image;
}

/// Draws contact sheets.
extension ContactSheet on WidgetTester {
  /// Lays [rows] of pictures out in a grid, each with its label above it,
  /// on the background of [theme].
  Future<Uint8List> contactSheet(
    List<List<SheetCell>> rows,
    Brightness theme,
  ) async {
    final result = await runAsync(() async {
      final cells = rows.expand((row) => row);
      final cellWidth = cells.map((cell) => cell.image.width).reduce(max);
      final cellHeight = cells.map((cell) => cell.image.height).reduce(max);
      const gap = 16.0;
      const label = 28.0;
      final columns = rows.map((row) => row.length).reduce(max);
      final width = columns * (cellWidth + gap) + gap;
      final height = rows.length * (cellHeight + label + gap) + gap;
      final dark = theme == Brightness.dark;
      final recorder = ui.PictureRecorder();
      final text = TextPainter(textDirection: TextDirection.ltr);
      final style = TextStyle(
        fontFamily: "AtkinsonHyperlegibleMono",
        package: "presentor",
        fontSize: 16,
        color: dark ? const Color(0xFFDDE1E8) : const Color(0xFF30343C),
      );
      ui.Picture? picture;
      ui.Image? image;
      try {
        final canvas = Canvas(recorder)
          ..drawRect(
            Rect.fromLTWH(0, 0, width, height),
            Paint()
              ..color = dark
                  ? const Color(0xFF15171C)
                  : const Color(0xFFE9EBF0),
          );
        for (final (r, row) in rows.indexed) {
          for (final (c, cell) in row.indexed) {
            final left = gap + c * (cellWidth + gap);
            final top = gap + r * (cellHeight + label + gap);
            text
              ..text = TextSpan(text: cell.label, style: style)
              ..layout(maxWidth: cellWidth.toDouble())
              ..paint(canvas, Offset(left, top + 4));
            canvas.drawImage(cell.image, Offset(left, top + label), Paint());
          }
        }
        picture = recorder.endRecording();
        image = await picture.toImage(width.round(), height.round());
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        return data!.buffer.asUint8List();
      } finally {
        text.dispose();
        image?.dispose();
        picture?.dispose();
        if (recorder.isRecording) recorder.endRecording().dispose();
      }
    });
    return result!;
  }
}
