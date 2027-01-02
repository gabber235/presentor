import "dart:io";
import "dart:ui" as ui;

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor_test/src/deck/contact_sheet.dart";

/// A stage that looks different: its picture [before], if there is one, and
/// [after].
class StageChange {
  /// The change of the stage called [place].
  const StageChange(this.place, {required this.before, required this.after});

  /// How a report calls the stage.
  final String place;

  /// How it looked the last time, or null when nobody looked at it.
  final File? before;

  /// How it looks now.
  final File after;
}

/// The most pictures on one sheet, so each can still be seen.
const _mostPictures = 16;

/// Puts the pictures of changes beside each other.
extension ChangeSheets on WidgetTester {
  /// Writes sheets of [changes] in [folder], `changed.png` and on, on the
  /// background of [theme], and gives their paths.
  ///
  /// A stage that was there before has two pictures beside each other, as it
  /// was and as it is. New ones stand alone, one after the other.
  Future<List<String>> changeSheets(
    List<StageChange> changes,
    Brightness theme,
    Directory folder,
  ) async {
    final rows = <List<(String, File)>>[];
    void fill(List<List<(String, File)>> cells, int perRow) {
      for (var index = 0; index < cells.length; index += perRow) {
        rows.add([...cells.skip(index).take(perRow).expand((cell) => cell)]);
      }
    }

    fill([
      for (final StageChange(:place, :before, :after) in changes)
        if (before != null)
          [("$place  before", before), ("$place  now", after)],
    ], sheetColumns ~/ 2);
    fill([
      for (final StageChange(:place, :before, :after) in changes)
        if (before == null) [(place, after)],
    ], sheetColumns);

    const rowsPerSheet = _mostPictures ~/ sheetColumns;
    final paths = <String>[];
    for (var first = 0; first < rows.length; first += rowsPerSheet) {
      final number = first ~/ rowsPerSheet + 1;
      final file = File(
        "${folder.path}/changed${number == 1 ? "" : "-$number"}.png",
      );
      final shown = <List<SheetCell>>[];
      try {
        for (final row in rows.skip(first).take(rowsPerSheet)) {
          final cells = <SheetCell>[];
          shown.add(cells);
          for (final (label, picture) in row) {
            cells.add(SheetCell(label, await _decoded(picture)));
          }
        }
        file.writeAsBytesSync(await contactSheet(shown, theme));
      } finally {
        for (final cell in shown.expand((row) => row)) {
          cell.image?.dispose();
        }
      }
      paths.add(file.path);
    }
    return paths;
  }

  Future<ui.Image> _decoded(File picture) async => (await runAsync(() async {
    final codec = await ui.instantiateImageCodec(picture.readAsBytesSync());
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }))!;
}
