import "dart:async";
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
import "package:presentor_test/src/film_frames.dart";
import "package:presentor_test/src/fonts.dart";
import "package:presentor_test/src/lint.dart";
import "package:presentor_test/src/moment.dart";
import "package:presentor_test/src/probe.dart";
import "package:presentor_test/src/take.dart";

/// The Flutter side of the `deck` command: renders and inspects the slides
/// of [decks] headless, as one request asks, and writes what it found into
/// the request's output folder.
///
/// The command line front, `presentor deck`, writes the request as JSON,
/// generates a test file that calls this with every deck it can show, and
/// runs it with `flutter test`, passing the request's path as the
/// `DECK_TOOL_REQUEST` define. Each run writes `report.txt`, for people and
/// agents to read, and `report.json`, next to the pictures it made.
///
/// Call it from the `main` of a test file.
void runDeckTool(Map<String, Deck> decks) {
  // The request is chosen per run, by the command that starts the test.
  // ignore: do_not_use_environment
  const path = String.fromEnvironment("DECK_TOOL_REQUEST");
  setUpAll(loadAppFonts);
  testWidgets("deck tool", timeout: Timeout.none, (tester) async {
    if (path.isEmpty) {
      throw StateError("Run this with --dart-define=DECK_TOOL_REQUEST=<file>");
    }
    final request = DeckRequest.fromJson(
      jsonDecode(File(path).readAsStringSync()) as Map<String, Object?>,
    );
    await runDeckRequest(tester, decks, request);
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
  Future<_Report> reportOf(Deck deck, String? studioFile) => _DeckTool(
    tester,
    deck
        .withStudio(studioOf(studioFile))
        .copyWith(secrets: request.reveal ? false : null),
    request,
    out,
  ).run();
  final _Report report;
  if (request.deck == null && request.command.playsEveryTalk) {
    final reports = {
      for (final MapEntry(key: id, value: deck) in decks.entries)
        id: await reportOf(deck, request.studioFiles?[id]),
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
    report = await reportOf(deck, request.studioFile);
  }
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
  _DeckTool(this.tester, this.deck, this.request, this.out);

  final WidgetTester tester;

  /// The deck, with what the talk's studio file plays as its studio layer
  /// ([Deck.withStudio]).
  final Deck deck;
  final DeckRequest request;
  final Directory out;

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

  Future<_Report> run() async {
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
    return _withUnreached(report);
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
    return _Report(timeline.text, timeline.json);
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
          Animator.onFrame(every * count),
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
  Future<_Report> _shoot() async {
    final lines = <String>[];
    final files = <Map<String, Object?>>[];
    final vary = request.vary;
    final values = vary?.values ?? const [null];
    for (final slide in _slides) {
      for (final theme in _themes) {
        final columns = <List<_Cell>>[];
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
          for (final moment in _moments(take)) {
            await take.seek(stage: moment.stage, time: moment.time);
            final label = vary == null
                ? "$moment"
                : "${vary.knob}=$value  $moment";
            cells.add(_Cell(label, await take.png(scale: request.scale)));
          }
          _noteKnobs(take);
          columns.add(cells);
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
          _file(slide),
          theme.name,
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
          final frames = await _film(take!, "$name.frames");
          files.add({
            "frames": frames,
            "slide": slide + 1,
            "theme": theme.name,
          });
        }
      }
    }
    lines.addAll([
      for (final file in files)
        if (file["path"] case final path?) "  $path",
    ]);
    return _Report(lines.join("\n"), {"files": files});
  }

  /// Renders every frame of the selected stages of [take] into [folder],
  /// skipping frames that are already there, which only a resumed run
  /// keeps, and returns the folder's path.
  Future<String> _film(Take take, String folder) async {
    final dir = Directory("${out.path}/$folder")..createSync(recursive: true);
    for (final (index, moment) in _moments(take, film: true).indexed) {
      final file = File("${dir.path}/f${"$index".padLeft(5, "0")}.png");
      if (file.existsSync()) continue;
      await take.seek(stage: moment.stage, time: moment.time);
      final png = await take.png(scale: request.scale);
      // Written under a temporary name first, so an interrupted run never
      // leaves a half written frame that a resumed run would keep.
      File("${file.path}.part")
        ..writeAsBytesSync(png)
        ..renameSync(file.path);
    }
    return dir.path;
  }

  Future<_Report> _lint() async {
    final lines = <String>[];
    final json = <Map<String, Object?>>[];
    var problems = 0;
    for (final slide in _slides) {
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
    }
    lines.add("$problems problems");
    return _Report(lines.join("\n"), {"slides": json, "problems": problems});
  }

  Future<_Report> _probe() async {
    final lines = <String>[];
    final json = <Map<String, Object?>>[];
    for (final slide in _slides) {
      final take = await tester.take(deck, slide, playthrough: _play);
      lines.add("${slide + 1}  ${_slideName(slide)}");
      if (_stages(take).isEmpty) {
        lines.add("  ${_noStages(slide, take)}");
        continue;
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
        continue;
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
    }
    return _Report(lines.join("\n"), {"slides": json});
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
          if (step.plants.isNotEmpty) "plants ${step.plants.join(", ")}",
          if (step.payoffs.isNotEmpty) "pays ${step.payoffs.join(", ")}",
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
    final threads = deck.threads(playthrough: _play);
    if (threads.isNotEmpty) lines.add("\nThreads");
    for (final thread in threads) {
      final problem = switch (thread.problem) {
        ThreadProblem.neverPaidOff => "  NEVER PAID OFF",
        ThreadProblem.neverPlanted => "  NEVER PLANTED",
        ThreadProblem.paidOffFirst => "  PAID OFF BEFORE IT IS PLANTED",
        null => "",
      };
      lines.add(
        "  ${thread.name}: planted ${thread.plants.join(", ")}"
        "${thread.payoffs.isEmpty ? "" : ", paid off ${thread.payoffs.join(", ")}"}$problem",
      );
    }
    return _Report(lines.join("\n"), {
      "steps": steps,
      "plannedMs": planned.inMilliseconds,
      "threads": [
        for (final thread in threads)
          {
            "name": thread.name,
            "plants": [for (final place in thread.plants) "$place"],
            "payoffs": [for (final place in thread.payoffs) "$place"],
            "problem": ?thread.problem?.name,
          },
      ],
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

  /// Films one loop of the deck as its [Deck.autoplay] plays it, through
  /// the real [Presentation] on a fixed frame grid, and pipes every frame
  /// as raw RGBA to ffmpeg, which encodes the request's [DeckRequest.output].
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
  Future<_Report> _filmLoop() async {
    final autoplay = deck.autoplay ?? const Autoplay();
    final looping = deck.copyWith(autoplay: Autoplay(step: autoplay.step));
    final theme = _themes.single;
    final size = deck.canvasSize;
    final width = size.width.round();
    final height = size.height.round();
    final range = request.range;
    _tell(const FilmProgress(FilmStep.timing));
    final timeline = StudioTimeline.filmed(looping);
    final (:skip, :stop) = timeline.filmFrames(request.fps, range: range);
    final output = File(request.output!)..parent.createSync(recursive: true);
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // An .mkv keeps every frame exactly as drawn (FFV1, lossless), for a
    // film that is encoded again, such as an animated image; anything else
    // is a small mp4 to watch.
    final lossless = output.path.toLowerCase().endsWith(".mkv");
    final ffmpeg = (await tester.runAsync(
      () => Process.start("ffmpeg", [
        ...["-y", "-loglevel", "error"],
        ...["-f", "rawvideo", "-pix_fmt", "rgba", "-s", "${width}x$height"],
        ...["-framerate", "${request.fps}", "-i", "-"],
        if (lossless) ...[
          ...["-c:v", "ffv1", "-level", "3", "-pix_fmt", "bgr0"],
        ] else ...[
          ...["-vf", "pad=ceil(iw/2)*2:ceil(ih/2)*2"],
          ...["-c:v", "libx264", "-preset", "slow", "-tune", "animation"],
          ...["-crf", "18", "-pix_fmt", "yuv420p", "-movflags", "+faststart"],
        ],
        output.path,
      ]),
    ))!;
    final errors = StringBuffer();
    unawaited(ffmpeg.stderr.transform(utf8.decoder).forEach(errors.write));

    final folders = AudioFolders(
      talk: request.studioFile == null
          ? ""
          : File(request.studioFile!).parent.path,
      library: request.libraryFile == null
          ? ""
          : File(request.libraryFile!).parent.path,
    );
    const key = ValueKey("film");
    final cues = <StudioCue>[];
    void cue(StudioCue cue) => cues.add(cue);
    Presentor? listening;
    late final Duration start;
    final frame = filmFrameTime(1, request.fps);
    final steps = <Map<String, Object?>>[];
    var count = 0;
    var stopped = false;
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
        listening =
            tester
                .widget<PresentationData>(find.byType(PresentationData))
                .presentor
              ..addCueListener(cue);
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
      final since = Stopwatch()..start();
      void report(int current) {
        if (current != 0 && current != skip && since.elapsed < 250.ms) return;
        since.reset();
        _tell(
          current < skip
              ? FilmProgress(FilmStep.seeking, frame: current, total: skip)
              : FilmProgress(
                  FilmStep.drawing,
                  frame: current - skip,
                  total: stop - skip,
                ),
        );
      }

      // A film at 30 frames a second still plays every one of the talk's 60:
      // an actor that waits for its world looks once a frame, so on fewer
      // frames it would act later than the timeline says.
      final each = talkFramesPerFilmFrame(request.fps);
      start = presentor.elapsed;
      Future<void> play(int count) =>
          withClock(Clock.fixed(Take.now), () async {
            for (var talk = count * each; talk < (count + 1) * each; talk++) {
              await tester.pump(
                Animator.timeOf(talk + 1) - Animator.timeOf(talk),
              );
            }
          });

      var left = false;
      PresentationPosition? last;
      for (; count < stop; count++) {
        report(count);
        final position = presentor.position.value;
        final atStart = position.slide == 0 && position.stage == 0;
        if (!atStart) left = true;
        if (left && atStart) break;
        if (count < skip) {
          await play(count);
          continue;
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
        await tester.loadImages();
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(key),
        );
        final written = await tester.runAsync(() async {
          final image = await boundary.toImage();
          try {
            final data = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            ffmpeg.stdin.add(data!.buffer.asUint8List());
            await ffmpeg.stdin.flush();
            return true;
          } on SocketException {
            return false;
          } finally {
            image.dispose();
          }
        });
        if (written != true) break;
        await play(count);
      }
      if (count <= skip) throw StateError("No frames in the selected range");
      _tell(const FilmProgress(FilmStep.finishing));
      final code = await tester.runAsync(() async {
        await ffmpeg.stdin.close();
        return ffmpeg.exitCode;
      });
      stopped = true;
      if (code != 0) {
        throw StateError("ffmpeg exited with $code: $errors");
      }
    } finally {
      listening?.removeCueListener(cue);
      if (!stopped) {
        ffmpeg.kill();
        await tester.runAsync(() => ffmpeg.exitCode);
      }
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
      final images = [
        for (final row in rows)
          [for (final cell in row) await _decode(cell.png)],
      ];
      final cellWidth = images
          .expand((row) => row)
          .map((image) => image.width)
          .reduce(max);
      final cellHeight = images
          .expand((row) => row)
          .map((image) => image.height)
          .reduce(max);
      const gap = 16.0;
      const label = 28.0;
      final columns = rows.map((row) => row.length).reduce(max);
      final width = columns * (cellWidth + gap) + gap;
      final height = rows.length * (cellHeight + label + gap) + gap;
      final dark = theme == Brightness.dark;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)
        ..drawRect(
          Rect.fromLTWH(0, 0, width, height),
          Paint()
            ..color = dark ? const Color(0xFF15171C) : const Color(0xFFE9EBF0),
        );
      for (final (r, row) in images.indexed) {
        for (final (c, image) in row.indexed) {
          final left = gap + c * (cellWidth + gap);
          final top = gap + r * (cellHeight + label + gap);
          TextPainter(
              text: TextSpan(
                text: rows[r][c].label,
                style: TextStyle(
                  fontFamily: "AtkinsonHyperlegibleMono",
                  package: "presentor",
                  fontSize: 16,
                  color: dark
                      ? const Color(0xFFDDE1E8)
                      : const Color(0xFF30343C),
                ),
              ),
              textDirection: TextDirection.ltr,
            )
            ..layout(maxWidth: cellWidth.toDouble())
            ..paint(canvas, Offset(left, top + 4));
          canvas.drawImage(image, Offset(left, top + label), Paint());
        }
      }
      final picture = recorder.endRecording();
      final image = await picture.toImage(width.round(), height.round());
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    });
    return result!;
  }

  static Future<ui.Image> _decode(Uint8List png) async {
    final codec = await ui.instantiateImageCodec(png);
    return (await codec.getNextFrame()).image;
  }
}

/// How many moments a contact sheet shows side by side.
const _sheetColumns = 4;

class _Cell {
  const _Cell(this.label, this.png);

  final String label;
  final Uint8List png;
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
