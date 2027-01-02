import "dart:collection";
import "dart:io";
import "dart:math";
import "dart:typed_data";

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_test/src/deck/contact_sheet.dart";
import "package:presentor_test/src/deck/deck_session.dart";
import "package:presentor_test/src/moment.dart";
import "package:presentor_test/src/take.dart";

/// How wide a picture of a slide is when nobody says so, as a share of it.
const _usualShare = 0.5;

/// `presentor shoot`.
extension DeckShoot on DeckSession {
  /// A contact sheet per slide and theme: rows of moments, or with a setting
  /// of several values, one row per moment and one column per value. A row holds the
  /// same moment for every value, and where each value brings the stage to
  /// rest when no moments were asked for. A value whose take does not reach
  /// a moment has a cell without a picture there.
  Future<ToolReport?> shoot() async {
    final results = await bySlide(_shootSlide);
    if (results == null) return null;
    final files = results.joined<Map<String, Object?>>("files");
    return ToolReport(
      [
        ...results.joined<String>("lines"),
        for (final file in files) "  ${file["path"]}",
      ].join("\n"),
      {"files": files},
    );
  }

  double get _scale => scaleOf(request.width) ?? _usualShare;

  /// The contact sheets of [slide], a line on each and the files.
  Future<Map<String, Object?>> _shootSlide(int slide) async {
    final lines = <String>[];
    final files = <Map<String, Object?>>[];
    final vary = varied;
    final sampled = request.every != null || request.at.isNotEmpty;
    for (final theme in themes) {
      final columns = <Map<Moment, SheetCell>>[];
      try {
        for (var value = 0; value < (vary?.values.length ?? 1); value++) {
          final playthrough = vary == null ? play : playWith(vary, value);
          final asked = moments(slide, scriptOf(slide, playthrough));
          final take = await tester.take(
            deck,
            slide,
            brightness: theme,
            playthrough: playthrough,
            scale: _scale,
            first: asked.firstOrNull ?? const Moment(0),
          );
          final cells = <Moment, SheetCell>{};
          columns.add(cells);
          for (final moment in asked) {
            final row = sampled ? moment : Moment(moment.stage);
            if (cells.containsKey(row)) continue;
            await take.seek(stage: moment.stage, time: moment.time);
            final label = [
              ?vary?.labelAt(value),
              "${places.placeOf(slide, moment.stage)} +${moment.seconds}",
            ].join("  ");
            cells[row] = SheetCell(label, await take.image(scale: _scale));
            work.reach(FilmProgress.showed);
          }
          noteKnobs(take);
        }
        final shown = SplayTreeSet.of(columns.expand((cells) => cells.keys));
        final only = [...columns.first.values];
        final rows = vary == null
            ? [
                for (var row = 0; row < only.length; row += sheetColumns)
                  only.sublist(row, min(row + sheetColumns, only.length)),
              ]
            : [
                for (final moment in shown)
                  [
                    for (final (index, cells) in columns.indexed)
                      cells[moment] ??
                          SheetCell.blank("${vary.labelAt(index)}  no picture"),
                  ],
              ];
        final name = [
          stillName(slide, theme),
          if (vary != null)
            vary.cell.key.replaceAll(RegExp("[^A-Za-z0-9_]+"), "_"),
        ].join("_");
        files.add(
          _write(
            "$name.png",
            await tester.contactSheet(rows, theme),
            slide: slide,
            theme: theme,
          ),
        );
        lines.add(
          "${slide + 1}  ${places.nameOf(slide)} ${theme.name}: "
          "${shown.length} ${shown.length == 1 ? "moment" : "moments"}"
          "${vary == null ? "" : ", ${vary.text}"}",
        );
      } finally {
        for (final cells in columns) {
          for (final cell in cells.values) {
            cell.image?.dispose();
          }
        }
      }
    }
    return {"lines": lines, "files": files};
  }

  Map<String, Object?> _write(
    String name,
    Uint8List png, {
    required int slide,
    required Brightness theme,
  }) {
    final file = File("${out.path}/$name")..writeAsBytesSync(png);
    return {"path": file.path, "slide": slide + 1, "theme": theme.name};
  }
}
