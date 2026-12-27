import "dart:convert";
import "dart:io";
import "dart:math";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:clock/clock.dart";
import "package:flutter/rendering.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_cli/presentor_cli.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_test/src/film_audio.dart";
import "package:presentor_test/src/film_encoder.dart";
import "package:presentor_test/src/film_frames.dart";
import "package:presentor_test/src/fonts.dart";
import "package:presentor_test/src/lint.dart";
import "package:presentor_test/src/moment.dart";
import "package:presentor_test/src/probe.dart";
import "package:presentor_test/src/shared_work.dart";
import "package:presentor_test/src/take.dart";
import "package:presentor_test/src/take_film.dart";

/// The Flutter side of the `deck` command: renders and inspects the slides
/// of [decks] headless, as one request asks, and writes what it found into
/// the request's output folder.
///
/// The command line front, `presentor deck`, writes the request as JSON to
/// the file at [request], generates a test file per [worker] that calls this
/// with every deck it can show, and runs them with one `flutter test`. The
/// workers share the run ([SharedWork]), and the first writes `report.txt`,
/// for people and agents to read, and `report.json`, next to the pictures
/// they made.
///
/// Call it from the `main` of a test file.
void runDeckTool(
  Map<String, Deck> decks, {
  required String request,
  int worker = 0,
}) {
  setUpAll(loadAppFonts);
  testWidgets("deck tool", timeout: Timeout.none, (tester) async {
    final asked = DeckRequest.fromJson(
      jsonDecode(File(request).readAsStringSync()) as Map<String, Object?>,
    );
    final shared = Directory("${asked.out}/${FilmProgress.shared}");
    await _runShared(tester, decks, asked, SharedWork(shared, worker));
  });
}

/// Runs one [request] of the deck tool ([runDeckTool]) on its deck of
/// [decks] with [tester], and writes `report.txt` and `report.json` into
/// its output folder. The deck plays what the request's studio file gives
/// it, read once ([StudioLayer]).
Future<void> runDeckRequest(
  WidgetTester tester,
  Map<String, Deck> decks,
  DeckRequest request,
) async {
  final folder = Directory("${request.out}/${FilmProgress.shared}")
    ..createSync(recursive: true);
  try {
    await _runShared(tester, decks, request, SharedWork(folder, 0));
  } finally {
    folder.deleteSync(recursive: true);
  }
}

/// Does this worker's part of [request] in [work], and writes the report when
/// it leads.
Future<void> _runShared(
  WidgetTester tester,
  Map<String, Deck> decks,
  DeckRequest request,
  SharedWork work,
) async {
  try {
    await _runWorker(tester, decks, request, work);
  } on Object catch (error) {
    work.fail(error);
    rethrow;
  } finally {
    work.close();
  }
}

Future<void> _runWorker(
  WidgetTester tester,
  Map<String, Deck> decks,
  DeckRequest request,
  SharedWork work,
) async {
  final library = switch (request.libraryFile) {
    final path? => StudioStore.read(
      path,
      (store) => store.library,
      schema: StudioSchema.library,
    ),
    null => SoundLibrary.none,
  };
  StudioLayer studioOf(String? file) =>
      (file == null
              ? StudioLayer.none
              : StudioStore.read(file, (store) => store.layer))
          .withLibrary(library);
  final out = Directory(request.out!)..createSync(recursive: true);
  Future<_Report?> reportOf(Deck deck, String? studioFile) => _DeckTool(
    tester,
    deck
        .withStudio(studioOf(studioFile))
        .copyWith(secrets: request.reveal ? false : null),
    request,
    out,
    work,
  ).run();
  final _Report? report;
  if (request.deck == null && request.command.playsEveryTalk) {
    final reports = {
      for (final MapEntry(key: id, value: deck) in decks.entries)
        id: (await reportOf(deck, request.studioFiles?[id]))!,
    };
    report = _Report(
      [
        for (final MapEntry(key: id, value: report) in reports.entries)
          "$id\n${report.text}",
      ].join("\n\n"),
      {
        "talks": {
          for (final MapEntry(key: id, value: report) in reports.entries)
            id: report.json,
        },
      },
    );
  } else {
    final deck =
        decks[request.deck!] ??
        (throw ArgumentError(
          'No deck "${request.deck}"; known decks: ${decks.keys.join(", ")}',
        ));
    report = await reportOf(
      deck,
      request.take == null ? request.studioFile : null,
    );
  }
  if (report == null) return;
  File("${out.path}/report.txt").writeAsStringSync("${report.text}\n");
  File(
    "${out.path}/report.json",
  ).writeAsStringSync(const JsonEncoder.withIndent("  ").convert(report.json));
}

/// A deck made of whatever a sketch file declares as its `sketch`: a [Deck],
/// a [Slide] or a list of slides, for `deck <command> --sketch <file>`.
Deck sketchDeck(Object? sketch) => switch (sketch) {
  final Deck deck => deck,
  final Slide slide => Deck(title: "Sketch", slides: [slide]),
  final List<Slide> slides => Deck(title: "Sketch", slides: slides),
  _ => throw ArgumentError(
    "A sketch file declares `sketch` as a Deck, a Slide or a List<Slide>, "
    "not ${sketch.runtimeType}",
  ),
};

class _Report {
  _Report(this.text, this.json);

  final String text;
  final Map<String, Object?> json;
}

class _DeckTool {
  _DeckTool(this.tester, this.deck, this.request, this.out, this.work);

  final WidgetTester tester;

  /// The deck, with what the talk's studio file plays as its studio layer
  /// ([Deck.withStudio]).
  final Deck deck;
  final DeckRequest request;
  final Directory out;

  /// The run this tester shares with others.
  final SharedWork work;

  /// What the talk's studio file gives the deck: its settings and clips,
  /// and the holds its voices give.
  StudioLayer get studio => deck.studio ?? StudioLayer.none;

  late final List<int> _slides = switch (request.slides) {
    null => List.generate(deck.slides.length, (index) => index),
    final slides => [for (final slide in slides) ..._find(slide)],
  };

  Iterable<int> _find(Object slide) {
    if (slide case final int index) {
      if (index < 0 || index >= deck.slides.length) {
        throw ArgumentError(
          "Slide ${index + 1} is not in ${deck.title}, "
          "which has ${deck.slides.length} slides",
        );
      }
      return [index];
    }
    final wanted = "$slide".toLowerCase();
    final found = [
      for (var index = 0; index < deck.slides.length; index++)
        if (_slideName(index).toLowerCase().contains(wanted)) index,
    ];
    if (found.isEmpty) {
      throw ArgumentError('No slide of ${deck.title} is called "$slide"');
    }
    return found;
  }

  /// Does this worker's part of the request and returns the report of the
  /// whole run, or `null` when another worker leads it.
  Future<_Report?> run() async {
    if (request.command == DeckCommand.film && request.take != null) {
      return _filmTake();
    }
    final report = switch (request.command) {
      DeckCommand.list => _list(),
      DeckCommand.shoot => await _shoot(),
      DeckCommand.lint => await _lint(),
      DeckCommand.probe => await _probe(),
      DeckCommand.script => await _script(),
      DeckCommand.handout => await _handout(),
      DeckCommand.timeline => _timeline(),
      DeckCommand.film => await _filmLoop(),
    };
    return report == null ? null : _withUnreached(report);
  }

  /// Shares the slides asked for among the workers: does [part] for each one
  /// this worker claims, and returns what it gave for every slide, in their
  /// order, or `null` when another worker leads.
  ///
  /// Each slide starts on an empty screen, so nothing of the slides this
  /// worker showed before it, such as their signals, is in what it reports.
  ///
  /// [andThen] is more to share, done once no slide is left to claim.
  Future<List<Map<String, Object?>>?> _bySlide(
    Future<Map<String, Object?>> Function(int slide) part, {
    Future<void> Function()? andThen,
  }) async {
    final items = [
      for (final index in Iterable<int>.generate(_slides.length))
        "slide_$index",
    ];
    for (final (index, slide) in _slides.indexed) {
      if (!work.claim(items[index])) continue;
      _knobsRead.clear();
      await tester.pumpWidget(const SizedBox());
      final result = await part(slide);
      work.finish(
        items[index],
        jsonEncode({...result, "knobsRead": _knobsRead.toList()}),
      );
    }
    await andThen?.call();
    if (!work.leads) return null;
    final results = [
      for (final item in items)
        jsonDecode(await _resultOf(item)) as Map<String, Object?>,
    ];
    _knobsRead.addAll([
      for (final result in results)
        ...(result["knobsRead"]! as List).cast<String>(),
    ]);
    return results;
  }

  /// The result of [item], once its worker has it, calling [waiting] in the
  /// meantime.
  Future<String> _resultOf(String item, {void Function()? waiting}) async {
    while (true) {
      if (work.result(item) case final result?) return result;
      waiting?.call();
      await _really(() => Future<void>.delayed(10.ms));
    }
  }

  /// Runs [body] in real time and throws what it throws, which
  /// [WidgetTester.runAsync] only reports.
  Future<T> _really<T>(Future<T> Function() body) async {
    late final T result;
    (Object, StackTrace)? failed;
    await tester.runAsync(() async {
      try {
        result = await body();
      } on Object catch (error, stack) {
        failed = (error, stack);
      }
    });
    if (failed case (final error, final stack)) {
      Error.throwWithStackTrace(error, stack);
    }
    return result;
  }

  /// The names of the knobs the slides read while they were shown, to tell
  /// a knob that was set but means nothing to these slides.
  final _knobsRead = <String>{};

  /// Whether this run can tell which knobs the slides read: commands that
  /// show slides can, the ones that only play their scripts cannot.
  bool get _knowsKnobs => switch (request.command) {
    DeckCommand.shoot || DeckCommand.lint || DeckCommand.probe => true,
    DeckCommand.list ||
    DeckCommand.script ||
    DeckCommand.handout ||
    DeckCommand.timeline ||
    DeckCommand.film => false,
  };

  void _noteKnobs(Take take) => _knobsRead.addAll(take.knobsRead);

  /// Adds a warning for every cell of the deck's own overrides (the
  /// studio's are the timeline's to report, once) that nothing reaches
  /// ([OverridesReach.unreachedIn]): a hold, beat or mark key no stage,
  /// beat or mark of the play has, such as a misspelled one, and a knob of
  /// the request that no slide shown read, where the
  /// command shows slides. A knob that no slide reads does not look like a
  /// knob that changes nothing; a shoot that compares the values of such a
  /// knob fails, since its columns would all be the same picture.
  _Report _withUnreached(_Report report) {
    if (request.vary case (
      :final knob,
      values: _,
    ) when _knowsKnobs && !_knobsRead.contains(knob)) {
      throw ArgumentError(
        'No slide shown reads the knob "$knob", so all its values look the '
        "same; knobs read: ${_knobsRead.isEmpty ? "none" : _knobsRead.join(", ")}",
      );
    }
    final found = Overrides({
      for (final MapEntry(key: cell, :value) in deck.overrides.cells.entries)
        if (cell.setting.kind.scripted) cell: value,
      ..._knobs(request.knobs).cells,
    }).unreachedIn(_play, knobsRead: _knowsKnobs ? _knobsRead : null);
    if (found.isEmpty) return report;
    final read = _knobsRead.isEmpty ? "none" : _knobsRead.join(", ");
    final warnings = [
      for (final line in found.describe())
        if (line.startsWith("no slide shown reads"))
          "warning: $line; knobs read: $read"
        else
          "warning: $line",
    ];
    return _Report("${warnings.join("\n")}\n${report.text}", {
      ...report.json,
      "unreachedOverrides": found.toJson(),
    });
  }

  /// The deck played through with the knobs of the request, for every
  /// command and take that shows it with those knobs.
  late final Playthrough _play = _playWith(request.knobs);

  /// The deck played through with the deck's overrides and [knobs], with
  /// next pressed [DeckRequest.hold] after every stage came to rest, the time every
  /// command looks past it. So a stage starts from the last moment of the
  /// stage before that a film or a sheet shows, with every clock and loop
  /// where it was.
  Playthrough _playWith(Map<String, Object?> knobs) => Playthrough(
    deck.slides,
    overrides: deck.playedOverrides.merge(_knobs(knobs)),
    pacing: StagePacing.afterRest(request.hold),
  );

  /// [knobs], by name, as overrides; a knob without a value is left out.
  static Overrides _knobs(Map<String, Object?> knobs) => Overrides({
    for (final MapEntry(:key, :value) in knobs.entries)
      StudioSetting.knob.on(key): ?value,
  });

  _Report _list() {
    final lines = ["${deck.title}: ${deck.slides.length} slides"];
    final slides = <Map<String, Object?>>[];
    for (var index = 0; index < deck.slides.length; index++) {
      final steps = _play.steps(index);
      final name = _slideName(index);
      final stages = steps.length == 1 ? "1 stage" : "${steps.length} stages";
      lines.add("${"${index + 1}".padLeft(3)}  $name  ($stages)");
      slides.add({"slide": index + 1, "name": name, "stages": steps.length});
    }
    return _Report(lines.join("\n"), {"deck": deck.title, "slides": slides});
  }

  /// Every stage, beat and mark with its times and where each value comes
  /// from, paced as the film and the launcher's studio pace it
  /// ([StudioTimeline.filmed]).
  _Report _timeline() {
    final timeline = StudioTimeline.filmed(
      deck,
      knobs: _knobs(request.knobs),
      slides: request.slides == null ? null : _slides,
    );
    if (request.deck != null) return _Report(timeline.text, timeline.json);
    final sounds = LiveSounds.of(
      deck,
      timeline.play,
      overrides: deck.playedOverrides,
    );
    return _Report(timeline.text, {
      ...timeline.json,
      "repeatedEffects": sounds.repetitions(timeline.clips),
    });
  }

  String _slideName(int index) {
    final slide = deck.slides[index];
    return switch (slide.label) {
      final label? => "$label [${slide.id}]",
      null => slide.id,
    };
  }

  List<Brightness> get _themes => [
    for (final theme in request.themes) Brightness.values.byName(theme),
  ];

  /// The selected stages of [take] that it has.
  List<int> _stages(Take take) =>
      request.stages?.where((stage) => stage < take.script.length).toList() ??
      List.generate(take.script.length, (stage) => stage);

  /// The moments to show of each selected stage of [take].
  List<Moment> _moments(Take take, {bool film = false}) => [
    for (final stage in _stages(take))
      for (final time in _momentsOf(take.script[stage].duration, film: film))
        Moment(stage, time),
  ];

  List<Duration> _momentsOf(Duration end, {required bool film}) {
    final until = end + request.hold;
    if (film) return filmFramesUntil(until, request.fps);
    if (request.every case final every?) {
      return [
        for (var count = 0; every * count <= until; count++)
          (every * count).onFrame,
      ];
    }
    if (request.at.isNotEmpty) return request.at;
    return [end];
  }

  /// The line a slide gets when it has none of the selected stages.
  String _noStages(int slide, Take take) =>
      "${_slideName(slide)}: none of the stages asked for; it has "
      "${take.script.length}";

  /// A contact sheet per slide and theme: rows of moments, or with a knob
  /// to vary, one row per moment and one column per value.
  Future<_Report?> _shoot() async {
    final results = await _bySlide(
      _shootSlide,
      andThen: request.film ? _drawFilms : null,
    );
    if (results == null) return null;
    final files = _joined<Map<String, Object?>>(results, "files");
    return _Report(
      [
        ..._joined<String>(results, "lines"),
        for (final file in files)
          if (file["path"] case final path?) "  $path",
      ].join("\n"),
      {"files": files},
    );
  }

  /// The lists the [results] of every slide hold under [key], in one.
  static List<T> _joined<T>(List<Map<String, Object?>> results, String key) => [
    for (final result in results) ...(result[key]! as List).cast<T>(),
  ];

  Future<Map<String, Object?>> _shootSlide(int slide) async {
    final lines = <String>[];
    final files = <Map<String, Object?>>[];
    final vary = request.vary;
    final values = vary?.values ?? const [null];
    for (final theme in _themes) {
      final columns = <List<_Cell>>[];
      try {
        Take? take;
        for (final value in values) {
          take = await tester.take(
            deck,
            slide,
            brightness: theme,
            playthrough: vary == null
                ? _play
                : _playWith({...request.knobs, vary.knob: value}),
          );
          final cells = <_Cell>[];
          columns.add(cells);
          for (final moment in _moments(take)) {
            await take.seek(stage: moment.stage, time: moment.time);
            final label = vary == null
                ? "$moment"
                : "${vary.knob}=$value  $moment";
            cells.add(_Cell(label, await take.image(scale: request.scale)));
          }
          _noteKnobs(take);
        }
        if (columns.first.isEmpty) {
          lines.add(_noStages(slide, take!));
          continue;
        }
        final rows = vary == null
            ? [
                for (
                  var row = 0;
                  row < columns.single.length;
                  row += _sheetColumns
                )
                  columns.single.sublist(
                    row,
                    min(row + _sheetColumns, columns.single.length),
                  ),
              ]
            : [
                for (var row = 0; row < columns.first.length; row++)
                  [for (final column in columns) column[row]],
              ];
        final name = [
          _still(slide, theme),
          if (vary != null) vary.knob,
        ].join("_");
        files.add(
          _write(
            "$name.png",
            await _sheet(rows, theme),
            slide: slide,
            theme: theme,
          ),
        );
        lines.add(
          "${_slideName(slide)} ${theme.name}: ${columns.first.length} moments"
          "${vary == null ? "" : ", ${vary.knob} = ${vary.values.join(", ")}"}",
        );
        if (request.film && vary == null) {
          files.add({
            "frames": _frames(slide, theme).path,
            "slide": slide + 1,
            "theme": theme.name,
          });
        }
      } finally {
        for (final column in columns) {
          for (final cell in column) {
            cell.image.dispose();
          }
        }
      }
    }
    return {"lines": lines, "files": files};
  }

  /// The name of the picture of [slide] in [theme], without its extension.
  String _still(int slide, Brightness theme) => "${_file(slide)}_${theme.name}";

  /// The folder of the film frames of [slide] in [theme].
  Directory _frames(int slide, Brightness theme) =>
      Directory("${out.path}/${_still(slide, theme)}.frames");

  /// Renders every frame of the selected stages of every slide into its
  /// folder ([_frames]), a stage at a time shared among the workers, and
  /// skips frames that are already there, which only a resumed run keeps.
  Future<void> _drawFilms() async {
    final items = <String>[];
    for (final (index, slide) in _slides.indexed) {
      for (final theme in _themes) {
        final take = await tester.take(
          deck,
          slide,
          brightness: theme,
          playthrough: _play,
        );
        final dir = _frames(slide, theme);
        final stages = <int, List<(int, Moment)>>{};
        for (final frame in _moments(take, film: true).indexed) {
          (stages[frame.$2.stage] ??= []).add(frame);
        }
        for (final MapEntry(key: stage, value: frames) in stages.entries) {
          final item = "film_${index}_${theme.name}_$stage";
          items.add(item);
          if (!work.claim(item)) continue;
          dir.createSync(recursive: true);
          for (final (count, moment) in frames) {
            work.check();
            await _drawFrame(take, moment, dir, count);
          }
          work.finish(item, "");
        }
      }
    }
    if (!work.leads) return;
    for (final item in items) {
      await _resultOf(item);
    }
  }

  Future<void> _drawFrame(
    Take take,
    Moment moment,
    Directory dir,
    int count,
  ) async {
    final file = File("${dir.path}/f${"$count".padLeft(5, "0")}.png");
    if (file.existsSync()) return;
    await take.seek(stage: moment.stage, time: moment.time);
    final png = await take.png(scale: request.scale);
    // Written under a temporary name first, so an interrupted run never
    // leaves a half written frame that a resumed run would keep.
    File("${file.path}.part")
      ..writeAsBytesSync(png)
      ..renameSync(file.path);
  }

  Future<_Report?> _lint() async {
    final results = await _bySlide(_lintSlide);
    if (results == null) return null;
    final problems = results.fold(
      0,
      (sum, result) => sum + (result["problems"]! as int),
    );
    return _Report(
      [..._joined<String>(results, "lines"), "$problems problems"].join("\n"),
      {
        "slides": _joined<Map<String, Object?>>(results, "slides"),
        "problems": problems,
      },
    );
  }

  Future<Map<String, Object?>> _lintSlide(int slide) async {
    final lines = <String>[];
    final json = <Map<String, Object?>>[];
    var problems = 0;
    for (final theme in _themes) {
      final take = await tester.take(
        deck,
        slide,
        brightness: theme,
        playthrough: _play,
      );
      final themed = _themes.length > 1 ? " ${theme.name}" : "";
      if (_stages(take).isEmpty) {
        lines.add("${"${slide + 1}".padLeft(3)}  ${_noStages(slide, take)}");
        continue;
      }
      final findings = await take.lint(
        during: request.during,
        stages: request.stages,
      );
      _noteKnobs(take);
      problems += findings
          .where((finding) => finding.level == LintLevel.problem)
          .length;
      lines.add(
        "${"${slide + 1}".padLeft(3)}  ${_slideName(slide)}$themed: "
        "${findings.isEmpty ? "clean" : "${findings.length} findings"}",
      );
      for (final finding in findings) {
        lines.add("       $finding");
      }
      json.add({
        "slide": slide + 1,
        "theme": theme.name,
        "findings": [for (final finding in findings) finding.toJson()],
      });
    }
    return {"lines": lines, "slides": json, "problems": problems};
  }

  Future<_Report?> _probe() async {
    final results = await _bySlide(_probeSlide);
    if (results == null) return null;
    return _Report(_joined<String>(results, "lines").join("\n"), {
      "slides": _joined<Map<String, Object?>>(results, "slides"),
    });
  }

  Future<Map<String, Object?>> _probeSlide(int slide) async {
    final lines = <String>[];
    final json = <Map<String, Object?>>[];
    final take = await tester.take(deck, slide, playthrough: _play);
    lines.add("${slide + 1}  ${_slideName(slide)}");
    if (_stages(take).isEmpty) {
      lines.add("  ${_noStages(slide, take)}");
      return {"lines": lines, "slides": json};
    }
    if (request.at.isNotEmpty) {
      final moments = <Map<String, Object?>>[];
      for (final moment in _moments(take)) {
        await take.seek(stage: moment.stage, time: moment.time);
        final values = {
          for (final MapEntry(:key, :value) in take.values.entries)
            key: _jsonValue(value),
        };
        lines.add("  $moment: ${jsonEncode(values)}");
        moments.add({...moment.toJson(), "values": values});
      }
      _noteKnobs(take);
      json.add({"slide": slide + 1, "moments": moments});
      return {"lines": lines, "slides": json};
    }
    final timeline = await take.timeline(
      hold: request.hold,
      stages: request.stages,
    );
    _noteKnobs(take);
    final knobs = take.knobSettings;
    lines
      ..add(_indent(timeline.toText()))
      ..addAll([for (final knob in knobs) "  knob $knob"]);
    json.add({
      "slide": slide + 1,
      ...timeline.toJson(),
      "knobs": [for (final knob in knobs) knob.toJson()],
    });
    return {"lines": lines, "slides": json};
  }

  Future<_Report> _script() async {
    final history = switch (request.rehearsals) {
      final path? when File(path).existsSync() => await tester.runAsync(
        () => RehearsalFile(path).load(),
      ),
      _ => null,
    };
    final lines = <String>[
      "| Step | Slide | Says | Moves | Animates | Plan | Rehearsed | Flags |",
      "|---|---|---|---|---|---|---|---|",
    ];
    final steps = <Map<String, Object?>>[];
    var planned = Duration.zero;
    var animates = Duration.zero;
    for (var index = 0; index < deck.slides.length; index++) {
      if (!_slides.contains(index)) continue;
      final script = _play.steps(index);
      for (final (stage, step) in script.indexed) {
        final usually = history?.usually(_play.stageKey(index, stage));
        final flags = [
          if (step.planned == null) "no plan",
          if (step.planned case final plan? when step.duration > plan)
            "animates past plan",
          if (step.notes.isEmpty) "says nothing",
          if (step.moves.isEmpty) "moves nothing",
        ];
        planned += step.planned ?? Duration.zero;
        animates += step.duration;
        final says = [
          for (final note in step.notes)
            (request.reveal ? note : note.covered).text,
        ].join(" ");
        lines.add(
          "| ${index + 1}.${stage + 1} | ${deck.slides[index].label ?? deck.slides[index].id} "
          "| ${_short(says, 60)} | ${_short(step.moves.join(", "), 40)} "
          "| ${formatSeconds(step.duration)} "
          "| ${_clock(step.planned)} | ${_clock(usually)} | ${flags.join("; ")} |",
        );
        steps.add({
          "step": "${index + 1}.${stage + 1}",
          "says": says,
          "moves": step.moves,
          "animatesMs": step.duration.inMilliseconds,
          "plannedMs": ?step.planned?.inMilliseconds,
          "rehearsedMs": ?usually?.inMilliseconds,
          "flags": flags,
        });
      }
    }
    lines.add(
      "\nPlanned ${_clock(planned)} of ${_clock(deck.plannedDuration)}; "
      "animation alone ${_clock(animates)}",
    );
    return _Report(lines.join("\n"), {
      "steps": steps,
      "plannedMs": planned.inMilliseconds,
    });
  }

  /// The handout the launcher's Export handout saves, made by the same
  /// [HandoutRenderer]: one page per break point, written into the output
  /// folder, with the PDF's path on the last line.
  Future<_Report> _handout() async {
    tester.view
      ..physicalSize = deck.canvasSize
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SavedHandout? saved;
    Object? failed;
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: HandoutRenderer(
          deck: deck,
          folder: out,
          brightness: _themes.single,
          pixelRatio: request.scale,
          onSaved: (handout) => saved = handout,
          onFailed: (error) => failed = error,
        ),
      ),
    );
    // The renderer writes files and compresses pages for real, so real time
    // passes between frames until it is done.
    while (saved == null) {
      if (failed case final error?) throw StateError("$error");
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    final (:pdf, :pages, :placeholders) = saved!;
    final missing = [for (final slide in placeholders) slide + 1];
    return _Report(
      [
        "${deck.title}: ${pages.length} pages, one per break point",
        if (missing.isNotEmpty)
          "placeholder pages (live content or a slide that failed to build): "
              "slides ${missing.join(", ")}",
        pdf.path,
      ].join("\n"),
      {
        "pdf": pdf.path,
        "pages": [for (final page in pages) page.path],
        "placeholders": missing,
      },
    );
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

  /// Writes how far the film is for whoever waits for it. The film goes on
  /// when that fails.
  void _tell(FilmProgress progress) {
    try {
      File(
        "${out.path}/${FilmProgress.file}",
      ).writeAsStringSync(jsonEncode(progress.toJson()));
    } on FileSystemException {
      return;
    }
  }

  static const _filmKey = ValueKey("film");

  AudioFolders get _folders => AudioFolders(
    talk: request.studioFile == null
        ? ""
        : File(request.studioFile!).parent.path,
    library: request.libraryFile == null
        ? ""
        : File(request.libraryFile!).parent.path,
  );

  Future<({int count, List<Map<String, Object?>> steps})?> _drawFilm({
    required int skip,
    required int stop,
    required File output,
    required PresentationPosition? Function(int) positionAt,
    Future<void> Function(int)? play,
    Future<void> Function(int)? draw,
  }) async {
    final size = deck.canvasSize;
    output.parent.createSync(recursive: true);
    final stretches = FilmStretches(skip: skip, stop: stop, fps: request.fps);
    final names = List.generate(stretches.count, stretches.name);
    if (!work.leads && work.allClaimed(names)) return null;

    File stretchFile(int stretch) => File(
      "${work.folder.path}/${stretches.name(stretch)}"
      "${isLosslessFilm(output.path) ? ".mkv" : ".mp4"}",
    );
    final steps = <Map<String, Object?>>[];
    var count = play == null ? skip : 0;
    var drawn = 0;
    FilmEncoder? encoder;
    // An encoder still has a second of frames to work through when its
    // stretch is drawn, which it does while the next one is.
    final finishing = <Future<void>>[];
    (Object, StackTrace)? failed;
    Future<void> finish(int stretch) => _really(() async {
      final done = encoder!;
      encoder = null;
      finishing.add(
        done.finish().then(
          (_) => work.finish(names[stretch], "${done.frames}"),
          onError: (Object error, StackTrace stack) =>
              failed ??= (error, stack),
        ),
      );
    });

    try {
      final since = Stopwatch()..start();
      void report(int current) {
        if (current != 0 && current != skip && since.elapsed < 250.ms) return;
        since.reset();
        work
          ..check()
          ..note(drawn);
        if (!work.leads) return;
        _tell(
          current < skip
              ? FilmProgress(FilmStep.seeking, frame: current, total: skip)
              : FilmProgress(
                  FilmStep.drawing,
                  frame: min(work.progress, stop - skip),
                  total: stop - skip,
                ),
        );
      }

      PresentationPosition? last;
      int? current;
      var mine = false;
      for (; count < stop; count++) {
        report(count);
        final position = positionAt(count);
        if (position == null) break;
        if (count < skip) {
          await _really(() => Future<void>.delayed(Duration.zero));
          await play?.call(count);
          continue;
        }
        final stretch = stretches.of(count);
        if (stretch != current) {
          current = stretch;
          mine = work.claim(names[stretch]);
          if (!mine && !work.leads && work.allClaimed(names.skip(stretch))) {
            break;
          }
        }
        if (position != last) {
          steps.add({
            "slide": position.slide + 1,
            "stage": position.stage + 1,
            "frame": count - skip,
            "seconds":
                filmFrameTime(count - skip, request.fps).inMilliseconds / 1000,
          });
          last = position;
        }
        if (mine && draw != null) await draw(count);
        if (mine || play != null) await tester.loadImages();
        if (!mine) {
          if (play == null) continue;
          await _really(() => Future<void>.delayed(Duration.zero));
          await play(count);
          continue;
        }
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(_filmKey),
        );
        await _really(() async {
          final encoding = encoder ??= await FilmEncoder.start(
            stretchFile(stretch),
            size: size,
            fps: request.fps,
          );
          final image = await boundary.toImage();
          try {
            final data = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            await encoding.add(data!.buffer.asUint8List());
          } finally {
            image.dispose();
          }
        });
        drawn++;
        if (stretches.endsAt(count)) {
          await finish(stretch);
        }
        await play?.call(count);
      }
      if (encoder != null) await finish(current!);
      await _really(() => finishing.wait);
      if (failed case (final error, final stack)) {
        Error.throwWithStackTrace(error, stack);
      }
      work.note(drawn);
      if (!work.leads) return null;
      if (count <= skip) throw StateError("No frames in the selected range");
      var encoded = 0;
      final files = <File>[];
      for (var stretch = 0; stretch <= stretches.of(count - 1); stretch++) {
        encoded += int.parse(
          await _resultOf(names[stretch], waiting: () => report(count)),
        );
        files.add(stretchFile(stretch));
      }
      if (encoded != count - skip) {
        throw StateError(
          "The workers drew $encoded frames of the ${count - skip} the film has",
        );
      }
      _tell(const FilmProgress(FilmStep.finishing));
      await _really(() => joinFilm(files, output));
      return (count: count, steps: steps);
    } finally {
      if (encoder case final left?) await _really(left.abandon);
      await _really(() => finishing.wait);
    }
  }

  /// Writes what the film in [output] says beside it, when asked to.
  Future<void> _writeCaptions(
    File output,
    Iterable<CaptionedStretch> stages, {
    required Duration from,
    required Duration until,
  }) async {
    if (!request.captions) return;
    final captions = stages
        .captions(includeSecrets: request.reveal)
        .within(from, until);
    final name = output.path.replaceFirst(RegExp(r"\.[^./\\]+$"), "");
    await _really(() async {
      await File("$name.srt").writeAsString(captions.toSrt());
      await File("$name.vtt").writeAsString(captions.toVtt());
    });
  }

  /// The stages an edited take shows in its first [frames], with their notes.
  List<CaptionedStretch> _visits(
    PresentationPosition Function(int count) positionAt, {
    required int frames,
  }) {
    final starts = <(int, PresentationPosition)>[];
    for (var count = 0; count < frames; count++) {
      final position = positionAt(count);
      if (position != starts.lastOrNull?.$2) starts.add((count, position));
    }
    return [
      for (final (index, (count, position)) in starts.indexed)
        (
          start: filmFrameTime(count, request.fps),
          end: filmFrameTime(
            index + 1 < starts.length ? starts[index + 1].$1 : frames,
            request.fps,
          ),
          notes: _play.steps(position.slide)[position.stage].notes,
        ),
    ];
  }

  Future<_Report?> _filmTake() async {
    if (work.leads) _tell(const FilmProgress(FilmStep.timing));
    final film = TakeFilm.open(deck, request);
    const revision = "take_revision";
    if (work.claim(revision)) {
      work.finish(revision, "${film.revision}");
    } else if (await _resultOf(revision) != "${film.revision}") {
      throw StateError("The take changed during export. Please try again");
    }
    final theme = _themes.single;
    final (:skip, :stop) = film.frames(request);
    final output = File(request.output!);
    final length = filmFrameTime(stop - skip, request.fps);
    Duration at(int count) => filmFrameTime(count, request.fps);
    final mix = work.leads
        ? film.mix(request, at(skip), at(stop))
        : const <ClipMix>[];
    final folders = film.audioFolders(request, mix, _folders);
    tester.view
      ..physicalSize = deck.canvasSize
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final drawn = await _drawFilm(
      skip: skip,
      stop: stop,
      output: output,
      positionAt: (count) => film.positionAt(at(count)),
      draw: (count) => withClock(
        Clock.fixed(Take.now),
        () => tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: film.deck.themeFor(theme),
            home: RepaintBoundary(
              key: _filmKey,
              child: film.pictureAt(at(count)),
            ),
          ),
        ),
      ),
    );
    if (drawn == null) return null;
    if (mix.isNotEmpty) {
      await _really(
        () => mixFilm(
          output,
          const [],
          folders: folders,
          length: length,
          beds: mix,
        ),
      );
    }
    await _writeCaptions(
      output,
      _visits((count) => film.positionAt(at(count)), frames: stop),
      from: at(skip),
      until: at(stop),
    );
    final frames = stop - skip;
    final seconds = length.inMicroseconds / Duration.microsecondsPerSecond;
    return _Report(
      "Edited take, $frames frames at ${request.fps} fps "
      "(${seconds.toStringAsFixed(2)}s), ${mix.length} audio clips\n${output.path}",
      {
        "film": output.path,
        "theme": theme.name,
        "fps": request.fps,
        "frames": frames,
        "seconds": seconds,
        "steps": drawn.steps,
        "audio": {"count": mix.length},
      },
    );
  }

  /// Films one loop of the deck as its [Deck.autoplay] plays it, through
  /// the real [Presentation] on a fixed frame grid, into the request's
  /// [DeckRequest.output]. Every worker plays the film from its start, so
  /// each frame is what one player shows, and draws and encodes only the
  /// stretches it claims ([FilmStretches]), since drawing a frame takes far
  /// longer than playing it. The one that leads plays all of it, joins the
  /// stretches and mixes the sound.
  ///
  /// The film starts on the deck's first frame and stops on the frame before
  /// the deck starts over, so a player that loops it makes the same cut the
  /// autoplay loop makes. A deck without autoplay plays with the default
  /// [Autoplay]; one that does not loop is filmed as if it did.
  ///
  /// Its sound mixes the clips of the deck's timeline
  /// ([StudioTimeline.filmed]), the ones the launcher's studio plays, on
  /// the film's clock ([filmedClips]). The stages and beats the film saw
  /// start only check them: the film fails when the two disagree by more
  /// than a frame ([checkFilmCues]).
  Future<_Report?> _filmLoop() async {
    final autoplay = deck.autoplay ?? const Autoplay();
    final looping = deck.copyWith(autoplay: Autoplay(step: autoplay.step));
    final theme = _themes.single;
    final size = deck.canvasSize;
    final range = request.range;
    if (work.leads) _tell(const FilmProgress(FilmStep.timing));
    final timeline = StudioTimeline.filmed(looping);
    final (:skip, :stop) = timeline.filmFrames(request.fps, range: range);
    final key = _filmKey;
    final folders = _folders;
    final output = File(request.output!);
    final cues = <StudioCue>[];
    Presentor? listening;
    VoidCallback? stopListening;
    late final Duration start;
    final frame = filmFrameTime(1, request.fps);
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late int count;
    late List<Map<String, Object?>> steps;
    try {
      await withClock(Clock.fixed(Take.now), () async {
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: looping.themeFor(theme),
            home: RepaintBoundary(
              key: key,
              child: Builder(builder: looping.build),
            ),
          ),
        );
        final presentor = listening = tester
            .widget<PresentationData>(find.byType(PresentationData))
            .presentor;
        stopListening = presentor.listen((event) {
          if (event case PresentationCue(:final cue)) cues.add(cue);
        });
        // The presentation starts ticking after its first frame, so that
        // frame is still empty; the film starts on the one after it, at the
        // same moment of the deck.
        await tester.pump();
      });
      final presentor = listening!;
      final filmed = tester
          .widget<PresentationData>(find.byType(PresentationData))
          .presentor;
      if (!identical(filmed, presentor)) {
        throw StateError("The presentation was made anew while it was filmed");
      }
      // A film at 30 frames a second still plays every one of the talk's 60:
      // an actor that waits for its world looks once a frame, so on fewer
      // frames it would act later than the timeline says.
      final each = talkFramesPerFilmFrame(request.fps);
      start = presentor.elapsed;
      Future<void> play(int count) =>
          withClock(Clock.fixed(Take.now), () async {
            for (var talk = count * each; talk < (count + 1) * each; talk++) {
              await tester.pump((talk + 1).frames - talk.frames);
            }
          });

      var left = false;
      final drawn = await _drawFilm(
        skip: skip,
        stop: stop,
        output: output,
        positionAt: (_) {
          final position = presentor.position.value;
          final atStart = position.slide == 0 && position.stage == 0;
          if (!atStart) left = true;
          return left && atStart ? null : position;
        },
        play: play,
      );
      if (drawn == null) return null;
      count = drawn.count;
      steps = drawn.steps;
    } finally {
      stopListening?.call();
    }
    final elapsed = filmFrameTime(count, request.fps);
    final offset = filmFrameTime(skip, request.fps);
    count -= skip;
    final length = filmFrameTime(count, request.fps);
    final seconds = length.inMicroseconds / 1000000;
    final observed = filmedClips(timeline.clips, start: start, length: elapsed);
    checkFilmCues(
      observed,
      [
        for (final (:key, :kind, :at) in cues)
          (key: key, kind: kind, at: at - start),
      ],
      studio.clips,
      start: start,
      kinds: timeline.kinds,
      library: studio.library,
      length: elapsed,
      tolerance: frame,
    );
    final candidates = range == null
        ? observed
        : timeline.clips.map((clip) => clip.movedBy(-start));
    final beds = TalkBeds(
      timeline.play.laneMoments.map((moment) => moment.movedBy(-start)),
      SoundBook(studio),
      playable: (source) =>
          File(folders.sourceOf(source.placedAt(Duration.zero))).existsSync(),
      voices: request.audio.contains("voice") ? observed : const [],
      includeSecrets: request.reveal,
    );
    final sounds = [
      for (final placed in beds.beside(candidates))
        if (request.audio.contains(switch (placed.clip.track) {
              ClipTrack.voice || ClipTrack.narration => "voice",
              ClipTrack.sound || ClipTrack.pick => "sounds",
              ClipTrack.music => "music",
            }) &&
            (range == null || (placed.end > offset && placed.start < elapsed)))
          placed.movedBy(-offset),
    ];
    final bedMix = beds.mixFrom(
      offset,
      until: elapsed,
      parts: {
        if (request.audio.contains("sounds")) LiveSoundPart.effects,
        if (request.audio.contains("music")) LiveSoundPart.music,
        if (request.audio.contains("voice")) LiveSoundPart.voice,
      },
    );
    final audio = sounds.isEmpty && bedMix.isEmpty
        ? null
        : await tester.runAsync(
            () => mixFilm(
              output,
              sounds,
              folders: folders,
              length: length,
              beds: bedMix,
            ),
          );
    await _writeCaptions(
      output,
      [
        for (final stage in timeline.stages)
          (
            start: stage.start - start,
            end: stage.end - start,
            notes: timeline.play.steps(stage.slide)[stage.index].notes,
          ),
      ],
      from: offset,
      until: elapsed,
    );
    final lines = [
      "${deck.title}: ${range == null ? "one loop" : "selection"}, ${theme.name}, $count frames at "
          "${request.fps} fps (${seconds.toStringAsFixed(2)}s)",
      for (final step in steps)
        "  ${"${step["seconds"]}s".padLeft(8)}  slide ${step["slide"]} "
            "stage ${step["stage"]}  (frame ${step["frame"]})",
      if (audio != null) ...[
        "  audio: ${sounds.length} clips mixed",
        for (final mix in bedMix)
          "  ${"${mix.delay.inMilliseconds / 1000}s".padLeft(8)}  "
              "bed ${mix.placed.sound.name} from "
              "${mix.seek.inMilliseconds / 1000}s",
        for (final track in beds.missing)
          "  missing: no sound with its file is called ${track.name}",
        for (final sound in sounds)
          "  ${"${sound.start.inMilliseconds / 1000}s".padLeft(8)}  "
              "${sound.clip.track.name} ${sound.clip.id} on ${sound.key}"
              "${sound.kind == null ? "" : " (${sound.kind!.name} ${sound.sound.name}, ${sound.level.toStringAsFixed(1)}dB${sound.cents == 0 ? "" : ", ${sound.cents} cents"})"}"
              "${sound.fadeAt == null ? "" : ", fades out at ${sound.fadeAt!.inMilliseconds / 1000}s"}",
        for (final (:sound, :cut, :where) in audio)
          if (where == "all")
            "  cut: ${sound.clip.id} on ${sound.key} is never heard: "
                "all ${cut.inMilliseconds}ms of it lie outside the film"
          else
            "  cut: ${sound.clip.id} on ${sound.key} loses "
                "${cut.inMilliseconds}ms at its $where, past the film",
      ],
      "  ${output.path}",
    ];
    return _Report(lines.join("\n"), {
      "film": output.path,
      "theme": theme.name,
      "fps": request.fps,
      "frames": count,
      "seconds": seconds,
      "steps": steps,
      if (audio != null)
        "audio": {
          "events": [for (final sound in sounds) sound.toJson()],
          "cut": [
            for (final (:sound, :cut, :where) in audio)
              {
                "clip": sound.clip.id,
                "key": sound.key,
                "cutMs": cut.inMilliseconds,
                "where": where,
              },
          ],
        },
    });
  }

  String _file(int slide) =>
      "${"${slide + 1}".padLeft(2, "0")}_${_snake(deck.slides[slide].id)}";

  /// Lays [rows] of pictures out in a grid, each with its label above it,
  /// on the background of [theme].
  Future<Uint8List> _sheet(List<List<_Cell>> rows, Brightness theme) async {
    final result = await tester.runAsync(() async {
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

/// How many moments a contact sheet shows side by side.
const _sheetColumns = 4;

class _Cell {
  const _Cell(this.label, this.image);

  final String label;
  final ui.Image image;
}

String _clock(Duration? time) {
  if (time == null) return "-";
  final seconds = time.inSeconds;
  return "${seconds ~/ 60}:${"${seconds % 60}".padLeft(2, "0")}";
}

String _short(String text, int length) {
  final line = text.replaceAll("\n", " ").replaceAll("|", "/");
  return line.length <= length ? line : "${line.substring(0, length - 3)}...";
}

String _snake(String id) => id
    .replaceAll(RegExp("^_"), "")
    .replaceAllMapped(RegExp("(?<=[a-z0-9])([A-Z])"), (match) => "_${match[0]}")
    .toLowerCase()
    .replaceAll(RegExp("[^a-z0-9_]"), "_");

String _indent(String text) =>
    text.split("\n").map((line) => "  $line").join("\n");

Object? _jsonValue(Object? value) => switch (value) {
  null || bool() || int() || String() => value,
  final double number => double.parse(number.toStringAsFixed(4)),
  _ => value.toString(),
};
