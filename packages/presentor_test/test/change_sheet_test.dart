import "dart:io";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor_test/presentor_test.dart";
import "package:presentor_test/src/deck/change_sheet.dart";

const _old = Color(0xFFFF0000);
const _new = Color(0xFF0000FF);

void main() {
  setUpAll(loadAppFonts);

  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync("change_sheet"));
  tearDown(() => folder.deleteSync(recursive: true));

  /// A picture of only [color] on disk.
  Future<File> plain(Color color) async {
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawPaint(Paint()..color = color);
    final image = await recorder.endRecording().toImage(320, 180);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    return File("${folder.path}/${color.toARGB32()}.png")
      ..writeAsBytesSync(bytes!.buffer.asUint8List());
  }

  /// Where the first and last column of pixels with [color] are in [sheet].
  (int, int)? columnsOf(Color color, ByteData sheet, int width) {
    int? first;
    var last = 0;
    for (var pixel = 0; pixel < sheet.lengthInBytes ~/ 4; pixel++) {
      final red = sheet.getUint8(pixel * 4);
      final green = sheet.getUint8(pixel * 4 + 1);
      final blue = sheet.getUint8(pixel * 4 + 2);
      if (Color.fromARGB(255, red, green, blue) != color) continue;
      final column = pixel % width;
      first = first == null || column < first ? column : first;
      last = column > last ? column : last;
    }
    return first == null ? null : (first, last);
  }

  testWidgets("a stage stands beside how it was", (tester) async {
    final (before, after) = (await tester.runAsync(
      () async => (await plain(_old), await plain(_new)),
    ))!;
    final paths = await tester.changeSheets(
      [StageChange("7/3 drops", before: before, after: after)],
      Brightness.light,
      folder,
    );
    final (sheet, pixels) = (await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(
        File(paths.single).readAsBytesSync(),
      );
      final sheet = (await codec.getNextFrame()).image;
      return (sheet, (await sheet.toByteData())!);
    }))!;
    final old = columnsOf(_old, pixels, sheet.width)!;
    final now = columnsOf(_new, pixels, sheet.width)!;

    expect(
      old.$2,
      lessThan(now.$1),
      reason: "As it was stands left of as it is",
    );
    expect(
      old.$2 - old.$1,
      closeTo(now.$2 - now.$1, 1),
      reason: "Both are as large",
    );
  });

  testWidgets("many new stages take several sheets", (tester) async {
    final picture = (await tester.runAsync(() => plain(_new)))!;
    final paths = await tester.changeSheets(
      [
        for (var stage = 1; stage <= 20; stage++)
          StageChange("1/$stage", before: null, after: picture),
      ],
      Brightness.light,
      folder,
    );

    expect(paths.map((path) => path.split("/").last), [
      "changed.png",
      "changed-2.png",
    ], reason: "A sheet holds sixteen");
  });
}
