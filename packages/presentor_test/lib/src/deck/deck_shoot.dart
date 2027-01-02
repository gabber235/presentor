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
import "package:presentor_timing/host.dart";

/// `presentor deck shoot`.
extension DeckShoot on DeckSession {
  /// A contact sheet per slide and theme: rows of moments, or with a knob
  /// to vary, one row per moment and one column per value. A row holds the
  /// same moment for every value, and where each value brings the stage to
  /// rest when no moments were asked for. A value whose take does not reach
  /// a moment has a cell without a picture there.
  Future<ToolReport?> shoot() async {
    final results = await bySlide(
      shootSlide,
      andThen: request.film ? _drawFilms : null,
    );
    if (results == null) return null;
    final files = results.joined<Map<String, Object?>>("files");
    return ToolReport(
      [
        ...results.joined<String>("lines"),
        for (final file in files) "  ${file["path"] ?? file["film"]}",
      ].join("\n"),
      {"files": files},
    );
  }

  /// The contact sheets of [slide], a line on each and the files.
  Future<Map<String, Object?>> shootSlide(int slide) async {
    final lines = <String>[];
    final files = <Map<String, Object?>>[];
    final vary = request.vary;
    final values = vary?.values ?? const [null];
    final sampled = request.every != null || request.at.isNotEmpty;
    for (final theme in themes) {
      final columns = <Map<Moment, SheetCell>>[];
      try {
        late List<ScriptStep> script;
        for (final value in values) {
          final playthrough = vary == null
              ? play
              : playWith({...request.knobs, vary.knob: value});
          script = scriptOf(slide, playthrough);
          final asked = moments(script);
          final take = await tester.take(
            deck,
            slide,
            brightness: theme,
            playthrough: playthrough,
            scale: request.scale,
            first: asked.firstOrNull ?? const Moment(0),
          );
          final cells = <Moment, SheetCell>{};
          columns.add(cells);
          for (final moment in asked) {
            final row = sampled ? moment : Moment(moment.stage);
            if (cells.containsKey(row)) continue;
            await take.seek(stage: moment.stage, time: moment.time);
            final label = vary == null
                ? "$moment"
                : "${vary.knob}=$value  $moment";
            cells[row] = SheetCell(
              label,
              await take.image(scale: request.scale),
            );
            work.reach(FilmProgress.showed);
          }
          noteKnobs(take);
        }
        final shown = SplayTreeSet.of(columns.expand((cells) => cells.keys));
        if (shown.isEmpty) {
          lines.add(noStages(slide, script));
          continue;
        }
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
                          SheetCell.blank(
                            "${vary.knob}=${values[index]}  no picture",
                          ),
                  ],
              ];
        final name = [
          stillName(slide, theme),
          if (vary != null) vary.knob,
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
          "${slideName(slide)} ${theme.name}: ${shown.length} moments"
          "${vary == null ? "" : ", ${vary.knob} = ${vary.values.join(", ")}"}",
        );
        if (request.film && vary == null) {
          files.add({
            "film": "${out.path}/${stillName(slide, theme)}.mp4",
            "slide": slide + 1,
            "theme": theme.name,
          });
        }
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

  /// The folder of the film frames of [slide] in [theme], which the command
  /// line front makes the film of.
  Directory _frames(int slide, Brightness theme) =>
      Directory("${out.path}/${stillName(slide, theme)}.frames");

  /// Renders every frame of the selected stages of every slide into its
  /// folder ([_frames]), a stage at a time shared among the workers, and
  /// skips frames that are already there, which only a resumed run keeps.
  Future<void> _drawFilms() async {
    final items = <String>[];
    for (final (index, slide) in slides.indexed) {
      for (final theme in themes) {
        final take = await tester.take(
          deck,
          slide,
          brightness: theme,
          playthrough: play,
        );
        final dir = _frames(slide, theme);
        final stages = <int, List<(int, Moment)>>{};
        for (final frame in moments(take.script, film: true).indexed) {
          (stages[frame.$2.stage] ??= []).add(frame);
        }
        for (final MapEntry(key: stage, value: frames) in stages.entries) {
          final item = "film_${index}_${theme.name}_$stage";
          items.add(item);
          if (!work.claim(item)) continue;
          dir.createSync(recursive: true);
          final shown = request.hasDepth
              ? await _alone(slide, theme, frames.first.$2)
              : take;
          for (final (count, moment) in frames) {
            work.check();
            await _drawFrame(shown, moment, dir, count);
          }
          work.finish(item, "");
        }
      }
    }
    if (!work.leads) return;
    for (final item in items) {
      await resultOf(item);
    }
  }

  /// A take of [slide] that shows the frames of one stage as those of a film,
  /// from [first] on, and knows nothing of what was drawn before, so that its light is the same
  /// whoever draws the stage.
  Future<Take> _alone(int slide, Brightness theme, Moment first) async {
    await tester.pumpWidget(const SizedBox());
    return tester.take(
      deck,
      slide,
      brightness: theme,
      playthrough: play,
      use: DrawnFor.film,
      scale: request.scale,
      first: first,
    );
  }

  Future<void> _drawFrame(
    Take take,
    Moment moment,
    Directory dir,
    int count,
  ) async {
    final file = File("${dir.path}/f${"$count".padLeft(5, "0")}.png");
    final isThere = file.existsSync();
    if (isThere && !request.hasDepth) return;
    await take.seek(stage: moment.stage, time: moment.time);
    if (isThere) return tester.waitUntilReady(take.canvas);
    final png = await take.png(scale: request.scale);
    // An interrupted run leaves no half frame for a resumed one to keep.
    file.replaceWithBytes(png);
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
