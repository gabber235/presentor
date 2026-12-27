// Plain Dart without Flutter: the command line front, `presentor deck`, runs
// on the Dart VM and imports this file too.

/// What the `deck` command can do, and which options each command takes.
enum DeckCommand {
  /// Lists every slide of a talk with its stage count.
  list("the slides of a talk and how many stages each has", {DeckOption.knob}),

  /// Renders contact sheets of chosen moments, and optionally a film.
  shoot(
    "a contact sheet of moments per slide; with --film also an mp4; with "
    "--knob name=a,b,c one column per value",
    {
      DeckOption.slide,
      DeckOption.stage,
      DeckOption.at,
      DeckOption.every,
      DeckOption.hold,
      DeckOption.theme,
      DeckOption.knob,
      DeckOption.film,
      DeckOption.fps,
      DeckOption.resume,
      DeckOption.scale,
      DeckOption.jobs,
    },
  ),

  /// Looks for layout problems such as covered, cut off or unreadable text.
  lint("layout problems at rest, such as covered, cut off or unreadable text", {
    DeckOption.slide,
    DeckOption.stage,
    DeckOption.theme,
    DeckOption.knob,
    DeckOption.during,
    DeckOption.jobs,
  }),

  /// Records how every named signal changes over each stage.
  probe("a timeline of every named signal per stage, and the knobs", {
    DeckOption.slide,
    DeckOption.stage,
    DeckOption.at,
    DeckOption.hold,
    DeckOption.knob,
    DeckOption.jobs,
  }),

  /// Prints the talk as a table of what each slide says and does.
  script("the talk as a table: says, moves, animates, plan, rehearsed", {
    DeckOption.slide,
    DeckOption.knob,
  }),

  /// Exports a handout PDF and one PNG per page.
  handout(
    "a PDF with one page per break point, and a PNG per page, as the "
    "launcher's Export handout saves it",
    {DeckOption.theme, DeckOption.scale},
  ),

  /// Lists every stage, beat and mark with its times and where each value
  /// comes from, as `presentor studio show` prints it.
  timeline(
    "every stage, beat and mark with its start, length and hold, and "
    "whether each comes from the code or the studio; without a talk, the "
    "timeline of every talk in one run",
    {DeckOption.slide, DeckOption.hold},
  ),

  /// Films an autoplay loop or an edited recording as an MP4 or MKV.
  film(
    "one autoplay loop or an edited recording, every frame piped to "
    "ffmpeg into an mp4 (default 60 fps)",
    {
      DeckOption.theme,
      DeckOption.fps,
      DeckOption.output,
      DeckOption.audio,
      DeckOption.captions,
      DeckOption.range,
      DeckOption.take,
      DeckOption.takeRevision,
      DeckOption.frames,
      DeckOption.jobs,
    },
  );

  const DeckCommand(this.summary, this.options);

  /// Whether the command, given no talk, plays every talk of the folder
  /// in one run: the timeline, from which `presentor doctor` reads the
  /// sound kinds of every talk.
  bool get playsEveryTalk => this == timeline;

  /// Whether several processes can share a run of the command.
  bool get shares => options.contains(DeckOption.jobs);

  /// One line on what the command does, for `deck help`.
  final String summary;

  /// The options this command takes besides [DeckOption.everywhere].
  final Set<DeckOption> options;

  /// Whether this command takes [option].
  bool takes(DeckOption option) =>
      DeckOption.everywhere.contains(option) || options.contains(option);
}

/// An option of the `deck` command line.
enum DeckOption {
  /// Picks which slides to look at.
  slide(
    '3 | 3,5 | 3..5 | "head drop"',
    "slides, from 1, or by label or id (default: all)",
  ),

  /// Picks which stages to look at.
  stage("2 | 1..3", "stages, from 1 (default: every stage)"),

  /// Picks moments within each stage.
  at("0.5s,1200ms", "moments within each stage (default: once it animated)"),

  /// Takes a moment at a fixed step through each stage.
  every("250ms", "a moment every step, from the start to --hold after"),

  /// Sets how long past each stage's animation to keep looking.
  hold(
    "1s",
    "how long past a stage's animation to look before next (default 1s)",
  ),

  /// Picks the light theme, the dark theme or both.
  theme(
    "light|dark|both",
    "the theme to draw in (default light); a handout takes one",
  ),

  /// Sets a knob to a value, or to several values side by side.
  knob("name=value", "set a knob (repeatable); shoot takes name=a,b,c"),

  /// Also renders a film of every frame.
  film(null, "also render every frame into an mp4"),

  /// Sets the frame rate of a film.
  fps(
    "30",
    "frames per second of a film, a divisor of 60 (default 30; deck film 60)",
  ),

  /// Also writes what the film says as captions.
  captions(
    null,
    "also write what the talk says, timed to the film, beside it as .srt "
    "and .vtt",
  ),

  /// Which audio lanes to mix.
  audio("voice,sounds,music", "mix selected lanes, all (default) or none"),

  /// The part of the presentation to encode.
  range("2s..12s", "encode the frames within a time range, end excluded"),

  /// Renders a saved recording with its edits.
  take(
    "folder",
    "film a local folder containing take.jsonl and optional edits.json",
  ),

  /// Requires the edits seen by the presenter.
  takeRevision("3", "fail if the saved revision of --take differs"),

  /// Also saves the frames of a film as pictures to look through.
  frames(
    "folder",
    "also write each frame of deck film as a numbered JPEG in this folder, at "
        "most 1280 pixels wide",
  ),

  /// Sets where `deck film` writes its mp4, or a lossless mkv.
  output(
    "path.mp4",
    "where deck film writes the mp4 (default "
        "build/deck/<talk>/film/<talk>-<theme>.mp4); a .mkv keeps every "
        "frame lossless, to encode again",
  ),

  /// Reuses the frames of an interrupted film.
  resume(
    null,
    "keep the frames of an interrupted film with the same request; only "
    "when the slide's code did not change since",
  ),

  /// Sets how large the pictures are relative to the canvas.
  scale(
    "0.5",
    "size of pictures relative to the canvas (default 0.5; handout 1)",
  ),

  /// Also checks for overflow while stages animate.
  during(null, "also look for overflow while stages animate"),

  /// Sets how many processes share the run.
  jobs(
    "4",
    "how many processes share the work (default: by the cores of this "
        "computer); fewer take less memory",
  ),

  /// Shows a sketch file in place of a talk.
  sketch("file.dart", "a sketch file in place of a talk"),

  /// Draws the secrets of a deck with secrets as they are.
  reveal(
    null,
    "draw the secrets (Secret) of a deck with secrets; hidden by default",
  ),

  /// Prints the report as JSON instead of text.
  json(null, "print report.json instead of report.txt");

  const DeckOption(this.value, this.help);

  /// An example of the value it takes, or `null` for a switch.
  final String? value;

  /// What it does, for `deck help`.
  final String help;

  /// The options every command takes.
  static const everywhere = {sketch, reveal, json};

  /// The option as typed on the command line, such as `--slide`.
  String get flag => this == takeRevision ? "--take-revision" : "--$name";
}

/// The usage text of the `deck` command, built from [DeckCommand] and
/// [DeckOption], so it always lists what the parser takes.
String deckUsage() {
  final buffer = StringBuffer()
    ..writeln("presentor deck <command> <talk> [options]")
    ..writeln("presentor deck timeline [options]   (every talk)")
    ..writeln("presentor deck <command> --sketch <file.dart> [options]")
    ..writeln()
    ..writeln("Commands");
  for (final command in DeckCommand.values) {
    buffer
      ..writeln("  ${command.name.padRight(7)} ${command.summary}")
      ..writeln(
        "  ${"".padRight(7)} takes ${[for (final option in DeckOption.values)
          if (command.options.contains(option)) option.flag].join(" ")}",
      );
  }
  buffer
    ..writeln()
    ..writeln("Options");
  for (final option in DeckOption.values) {
    final usage = "${option.flag} ${option.value ?? ""}".trimRight();
    buffer.writeln("  ${usage.padRight(36)} ${option.help}");
  }
  buffer
    ..writeln()
    ..writeln(
      "Slides and stages count from 1, as in the slide footer. A sketch file",
    )
    ..writeln(
      "declares `sketch` as a Slide, a List<Slide> or a Deck, and may import",
    )
    ..writeln(
      "presentor and any talk package. Draft a scene there before it moves",
    )
    ..writeln("into a deck.");
  return buffer.toString();
}

/// One run of the `deck` command: what the command line asked for, and
/// where the run writes.
///
/// The command line counts slides and stages from 1; a request counts them
/// from 0, like the code. The command line front parses it with [parse],
/// sends it to the Flutter side as JSON with [toJson], and the Flutter side
/// reads it back with [DeckRequest.fromJson].
class DeckRequest {
  /// Creates a request; most callers use [parse] or [DeckRequest.fromJson] instead.
  const DeckRequest({
    required this.command,
    this.deck,
    this.sketch,
    this.slides,
    this.stages,
    this.at = const [],
    this.every,
    this.hold = const Duration(seconds: 1),
    this.themes = const ["light"],
    this.knobs = const {},
    this.vary,
    this.film = false,
    this.fps = 30,
    this.audio = allAudio,
    this.captions = false,
    this.range,
    this.take,
    this.takeRevision,
    this.frames,
    this.resume = false,
    this.scale = 0.5,
    this.during = false,
    this.reveal = false,
    this.json = false,
    this.jobs,
    this.out,
    this.output,
    this.rehearsals,
    this.studioFile,
    this.studioFiles,
    this.libraryFile,
  });

  /// Parses the arguments after `deck`, such as `shoot intro --slide 3`.
  ///
  /// Throws a [FormatException] for anything it does not know, and for an
  /// option the command does not take, since an ignored option would give a
  /// result that looks like an answer to a different question.
  factory DeckRequest.parse(List<String> arguments) {
    if (arguments.isEmpty) throw const FormatException("Which command?");
    final command = DeckCommand.values
        .where((command) => command.name == arguments.first)
        .firstOrNull;
    if (command == null) {
      throw FormatException('Unknown command "${arguments.first}"');
    }
    String? deck;
    String? sketch;
    final slides = <Object>[];
    final stages = <int>[];
    final at = <Duration>[];
    Duration? every;
    var hold = const Duration(seconds: 1);
    var themes = const ["light"];
    final knobs = <String, Object?>{};
    ({String knob, List<Object?> values})? vary;
    var film = false;
    var audio = allAudio;
    var captions = false;
    ({Duration start, Duration end})? range;
    var fps = command == DeckCommand.film ? 60 : 30;
    var resume = false;
    // A handout is for reading, so its pages are full size.
    var scale = command == DeckCommand.handout ? 1.0 : 0.5;
    var during = false;
    var reveal = false;
    var json = false;
    int? jobs;
    String? output;
    String? take;
    int? takeRevision;
    String? frames;

    final seen = <DeckOption>{};
    final rest = arguments.skip(1).toList();
    for (var index = 0; index < rest.length; index++) {
      final argument = rest[index];
      if (!argument.startsWith("--")) {
        if (deck != null) {
          throw FormatException('Unknown argument "$argument"');
        }
        deck = argument;
        continue;
      }
      final option = DeckOption.values
          .where((option) => option.flag == argument)
          .firstOrNull;
      if (option == null) {
        throw FormatException('Unknown option "$argument"');
      }
      if (!command.takes(option)) {
        throw FormatException(
          "deck ${command.name} does not take $argument; it takes "
          "${[for (final option in DeckOption.values)
            if (command.takes(option)) option.flag].join(" ")}",
        );
      }
      String value() {
        if (option.value == null) return "";
        if (index + 1 >= rest.length) {
          throw FormatException("$argument needs a value");
        }
        return rest[++index];
      }

      final text = value();
      seen.add(option);
      switch (option) {
        case DeckOption.slide:
          slides.addAll(_slides(text));
        case DeckOption.stage:
          stages.addAll(_numbers(text).map((stage) => stage - 1));
        case DeckOption.at:
          at.addAll(text.split(",").map(parseMoment));
        case DeckOption.every:
          every = parseMoment(text);
        case DeckOption.hold:
          hold = parseMoment(text);
        case DeckOption.theme:
          themes = switch (text) {
            "both" => const ["light", "dark"],
            "light" || "dark" => [text],
            _ => throw FormatException('Unknown theme "$text"'),
          };
        case DeckOption.knob:
          final split = text.indexOf("=");
          if (split < 1) {
            throw FormatException("--knob takes name=value, not $text");
          }
          final name = text.substring(0, split);
          final values = text
              .substring(split + 1)
              .split(",")
              .map(_jsonish)
              .toList();
          if (values.length == 1) {
            knobs[name] = values.single;
          } else if (command != DeckCommand.shoot) {
            throw FormatException(
              "Only shoot compares several values of a knob, not "
              "${command.name}: $text",
            );
          } else if (vary != null) {
            throw FormatException(
              "shoot compares the values of one knob at a time, not both "
              "${vary.knob} and $name",
            );
          } else {
            vary = (knob: name, values: values);
          }
        case DeckOption.film:
          film = true;
        case DeckOption.fps:
          fps = _number(text, int.tryParse);
        case DeckOption.resume:
          resume = true;
        case DeckOption.scale:
          scale = _number(text, double.tryParse);
        case DeckOption.during:
          during = true;
        case DeckOption.jobs:
          final wanted = _number(text, int.tryParse);
          if (wanted < 1) {
            throw const FormatException("--jobs needs at least 1");
          }
          jobs = wanted;
        case DeckOption.sketch:
          sketch = text;
        case DeckOption.reveal:
          reveal = true;
        case DeckOption.json:
          json = true;
        case DeckOption.captions:
          captions = true;
        case DeckOption.audio:
          audio = switch (text) {
            "all" => allAudio,
            "none" => <String>{},
            _ => text.split(",").toSet(),
          };
          if (!allAudio.containsAll(audio)) {
            throw const FormatException(
              "--audio takes all, none or a list of voice,sounds,music",
            );
          }
        case DeckOption.range:
          final bounds = text.split("..");
          if (bounds.length != 2) {
            throw const FormatException(
              "Give --range a start and end like 2s..12s",
            );
          }
          final start = parseMoment(bounds.first);
          final end = parseMoment(bounds.last);
          if (start >= end) {
            throw const FormatException(
              "The end of --range must be after its start",
            );
          }
          range = (start: start, end: end);
        case DeckOption.take:
          if (text.trim().isEmpty) {
            throw const FormatException("--take needs a folder");
          }
          take = text;
        case DeckOption.takeRevision:
          final revision = _number<int>(text, int.tryParse);
          if (revision < 0) {
            throw const FormatException("A revision cannot be negative");
          }
          takeRevision = revision;
        case DeckOption.frames:
          if (text.trim().isEmpty) {
            throw const FormatException("--frames needs a folder");
          }
          frames = text;
        case DeckOption.output:
          output = text;
      }
    }
    // Options that only mean something next to another one would
    // otherwise be dropped without a word.
    for (final (option, needs, why) in [
      (DeckOption.resume, DeckOption.film, "resumes a film"),
      (DeckOption.fps, DeckOption.film, "sets the speed of a film"),
    ]) {
      if (seen.contains(option) &&
          !seen.contains(needs) &&
          command != DeckCommand.film) {
        throw FormatException("${option.flag} $why: add ${needs.flag}");
      }
    }
    if (takeRevision != null && take == null) {
      throw const FormatException("--take-revision needs --take");
    }
    if (take != null && (deck == null || sketch != null)) {
      throw const FormatException("Give --take a named talk");
    }
    if (take != null &&
        reveal &&
        (takeRevision == null || output == null || frames != null)) {
      throw const FormatException(
        "A private take film needs --take-revision and --output and cannot save --frames",
      );
    }
    if (command.playsEveryTalk && deck == null && sketch == null) {
      for (final option in [DeckOption.slide, DeckOption.hold]) {
        if (!seen.contains(option)) continue;
        throw FormatException(
          "deck ${command.name} without a talk plays every talk, and "
          "${option.flag} picks within one: give a talk",
        );
      }
    }
    if (seen.contains(DeckOption.at) && seen.contains(DeckOption.every)) {
      throw const FormatException(
        "--at and --every both choose the moments; give one",
      );
    }
    if (seen.contains(DeckOption.hold) &&
        switch (command) {
          DeckCommand.shoot => !film && every == null,
          DeckCommand.probe => at.isNotEmpty,
          _ => false,
        }) {
      throw FormatException(
        command == DeckCommand.shoot
            ? "--hold sets how far --every or --film look past a stage"
            : "--hold sets how far a timeline looks; --at shows exact moments",
      );
    }
    if (command == DeckCommand.handout && themes.length > 1) {
      throw const FormatException(
        "A handout is drawn in one theme: give --theme light or dark",
      );
    }
    if (command == DeckCommand.film && themes.length > 1) {
      throw const FormatException(
        "A film is drawn in one theme: give --theme light or dark",
      );
    }
    if (film && vary != null) {
      throw const FormatException(
        "A film shows one value of each knob; compare values without --film",
      );
    }
    if (every != null && every <= Duration.zero) {
      throw const FormatException("--every needs a step longer than 0");
    }
    if (fps <= 0) throw const FormatException("--fps needs at least 1");
    if (_talkFramesPerSecond % fps != 0) {
      throw FormatException(
        "--fps $fps does not divide the talk's $_talkFramesPerSecond frames "
        "a second, so its frames would fall between the frames a "
        "presentation presses next on; use 60, 30, 20, 15, 12 or 10",
      );
    }
    if (scale <= 0) throw const FormatException("--scale needs more than 0");
    if (sketch != null && deck != null) {
      throw FormatException("Give a talk or a sketch, not both: $deck");
    }
    return DeckRequest(
      command: command,
      deck: deck,
      sketch: sketch,
      slides: slides.isEmpty ? null : slides,
      stages: stages.isEmpty ? null : stages,
      at: at,
      every: every,
      hold: hold,
      themes: themes,
      knobs: knobs,
      vary: vary,
      film: film,
      fps: fps,
      audio: audio,
      captions: captions,
      range: range,
      take: take,
      takeRevision: takeRevision,
      frames: frames,
      resume: resume,
      scale: scale,
      during: during,
      reveal: reveal,
      json: json,
      jobs: jobs,
      output: output,
    );
  }

  /// Reads a request [toJson] wrote.
  factory DeckRequest.fromJson(Map<String, Object?> json) => DeckRequest(
    command: DeckCommand.values.byName(json["command"]! as String),
    deck: json["deck"] as String?,
    sketch: json["sketch"] as String?,
    slides: (json["slides"] as List?)?.cast<Object>(),
    stages: (json["stages"] as List?)?.cast<int>(),
    at: [for (final ms in json["at"]! as List) _duration(ms)],
    every: switch (json["every"]) {
      final Object ms => _duration(ms),
      null => null,
    },
    hold: _duration(json["hold"]),
    themes: (json["themes"]! as List).cast<String>(),
    knobs: (json["knobs"]! as Map).cast<String, Object?>(),
    vary: switch (json["vary"]) {
      {"knob": final String knob, "values": final List<Object?> values} => (
        knob: knob,
        values: values,
      ),
      _ => null,
    },
    film: json["film"]! as bool,
    fps: json["fps"]! as int,
    audio: (json["audio"] as List?)?.cast<String>().toSet() ?? allAudio,
    captions: json["captions"] as bool? ?? false,
    take: json["take"] as String?,
    takeRevision: json["takeRevision"] as int?,
    range: switch (json["range"]) {
      [final int start, final int end] => (
        start: Duration(microseconds: start),
        end: Duration(microseconds: end),
      ),
      _ => null,
    },
    resume: json["resume"]! as bool,
    scale: (json["scale"]! as num).toDouble(),
    during: json["during"]! as bool,
    reveal: json["reveal"] as bool? ?? false,
    json: json["json"]! as bool,
    jobs: json["jobs"] as int?,
    out: json["out"] as String?,
    output: json["output"] as String?,
    rehearsals: json["rehearsals"] as String?,
    studioFile: json["studioFile"] as String?,
    studioFiles: (json["studioFiles"] as Map?)?.cast<String, String>(),
    libraryFile: json["libraryFile"] as String?,
  );

  /// What the run does.
  final DeckCommand command;

  /// The talk, or `null` with a [sketch] or to list the talks.
  final String? deck;

  /// The path of a sketch file to show in place of a talk.
  final String? sketch;

  /// The slides to look at, by index from 0 or by part of their title or
  /// type, or `null` for all of them.
  final List<Object>? slides;

  /// The stages to look at, from 0, or `null` for all of them.
  final List<int>? stages;

  /// Moments within each stage to show; without them, each stage is shown
  /// once it has animated.
  final List<Duration> at;

  /// Shows each stage every this long, from its start to [hold] after its
  /// animation ends.
  final Duration? every;

  /// How long past a stage's animation to look.
  final Duration hold;

  /// `light`, `dark` or both.
  final List<String> themes;

  /// The value of each knob that is set.
  final Map<String, Object?> knobs;

  /// For [DeckCommand.shoot]: the values of one knob to show side by side.
  final ({String knob, List<Object?> values})? vary;

  /// For [DeckCommand.shoot]: also render every frame of each stage into a
  /// film.
  final bool film;

  /// Frames per second of a [film].
  final int fps;

  /// Audio choices match the three visible Studio lanes.
  static const allAudio = {"voice", "sounds", "music"};

  /// Lanes included in this film. An empty set makes a silent video.
  final Set<String> audio;

  /// Whether what the film says is written beside it as captions.
  final bool captions;

  /// The interval to render, or null for a full loop.
  final ({Duration start, Duration end})? range;

  /// The local recording folder to film in place of autoplay.
  final String? take;

  /// The revision of the edits to require when opening [take].
  final int? takeRevision;

  /// The folder the command line front writes the frames of a finished film
  /// into as pictures. The Flutter side, which may be the archived one of a
  /// recording, does not know it.
  final String? frames;

  /// Keep the frames an interrupted film with the same request rendered.
  final bool resume;

  /// The size of pictures relative to the canvas.
  final double scale;

  /// For [DeckCommand.lint]: also look for overflow while stages animate.
  final bool during;

  /// Draw the secrets of a deck with `Deck.secrets` as they are, in place
  /// of their stand-ins.
  final bool reveal;

  /// Print report.json instead of report.txt.
  final bool json;

  /// How many processes share the run, or `null` to go by the computer.
  final int? jobs;

  /// The folder the run writes its report and pictures into; set by the
  /// command line front.
  final String? out;

  /// For [DeckCommand.film]: the mp4 to write. The command line front makes
  /// it absolute, or puts it in [out] when the command line gave none.
  final String? output;

  /// The talk's rehearsal file, for [DeckCommand.script]; set by the
  /// command line front.
  final String? rehearsals;

  /// The path of the talk's studio file, whose settings the deck plays
  /// with over its own overrides, read by the Flutter side itself. Set by
  /// the command line front. Like the talk's code, what the file holds is
  /// not part of the [question] a resumed run is checked against.
  final String? studioFile;

  /// The path of each talk's studio file, by talk id, for a run of every
  /// talk ([DeckCommand.playsEveryTalk]), which has no one [studioFile].
  /// Set by the command line front.
  final Map<String, String>? studioFiles;

  /// The path of the talks folder's sound library, whose groups the sound
  /// kinds of the deck pick from (`sounds/library.db`), read by the Flutter
  /// side itself when it is there. Set by the command line front.
  final String? libraryFile;

  /// This request as the run that shows [deck] with the settings of the
  /// [studioFile] and the sounds of [libraryFile], and writes into [out].
  DeckRequest forRun({
    required String? deck,
    required String out,
    String? rehearsals,
    String? sketch,
    String? output,
    String? take,
    String? studioFile,
    Map<String, String>? studioFiles,
    String? libraryFile,
  }) => DeckRequest(
    command: command,
    deck: deck,
    sketch: sketch ?? this.sketch,
    slides: slides,
    stages: stages,
    at: at,
    every: every,
    hold: hold,
    themes: themes,
    knobs: knobs,
    vary: vary,
    film: film,
    fps: fps,
    audio: audio,
    captions: captions,
    range: range,
    take: take ?? this.take,
    takeRevision: takeRevision,
    resume: resume,
    scale: scale,
    during: during,
    reveal: reveal,
    json: json,
    jobs: jobs,
    out: out,
    output: output ?? this.output,
    rehearsals: rehearsals,
    studioFile: studioFile,
    studioFiles: studioFiles,
    libraryFile: libraryFile,
  );

  /// Everything that decides what a run renders, as JSON: not [resume],
  /// [json] or [jobs], which only decide how it runs and reports, so two runs of the
  /// same question compare equal.
  Map<String, Object?> get question => {
    "command": command.name,
    "deck": deck,
    "sketch": sketch,
    "slides": slides,
    "stages": stages,
    "at": [for (final time in at) time.inMilliseconds],
    "every": every?.inMilliseconds,
    "hold": hold.inMilliseconds,
    "themes": themes,
    "knobs": knobs,
    "vary": switch (vary) {
      (:final knob, :final values) => {"knob": knob, "values": values},
      null => null,
    },
    "film": film,
    "fps": fps,
    if (audio.length != allAudio.length) "audio": audio.toList(),
    if (captions) "captions": true,
    if (range case final r?)
      "range": [r.start.inMicroseconds, r.end.inMicroseconds],
    "take": ?take,
    "takeRevision": ?takeRevision,
    "scale": scale,
    "during": during,
    "reveal": reveal,
    "output": output,
  };

  /// The request as JSON, for [DeckRequest.fromJson] on the Flutter side.
  Map<String, Object?> toJson() => {
    ...question,
    "resume": resume,
    "json": json,
    "jobs": jobs,
    "out": out,
    "rehearsals": rehearsals,
    "studioFile": studioFile,
    "studioFiles": studioFiles,
    "libraryFile": libraryFile,
  };

  /// Slides from 1 as numbers, lists and ranges, kept from 0; anything else
  /// is a title or type for the Flutter side to find.
  static List<Object> _slides(String text) =>
      RegExp(r"^[0-9.,]+$").hasMatch(text)
      ? [for (final slide in _numbers(text)) slide - 1]
      : [text];

  /// Numbers from 1, as lists and ranges such as `3,5..6`.
  static List<int> _numbers(String text) {
    final numbers = [
      for (final part in text.split(","))
        if (part.split("..") case [final from, final to])
          for (var number = int.parse(from); number <= int.parse(to); number++)
            number
        else
          int.parse(part),
    ];
    if (numbers.isEmpty || numbers.any((number) => number < 1)) {
      throw FormatException("Slides and stages count from 1, not $text");
    }
    return numbers;
  }

  static T _number<T>(String text, T? Function(String) parse) =>
      parse(text) ?? (throw FormatException('"$text" is not a number'));

  /// A knob value as JSON would give it: a number, true, false, or text.
  static Object? _jsonish(String text) => switch (text) {
    "true" => true,
    "false" => false,
    _ => num.tryParse(text) ?? text,
  };

  static Duration _duration(Object? ms) =>
      Duration(microseconds: ((ms! as num) * 1000).round());
}

/// A moment such as `250ms`, `1.5s` or `2` (seconds).
///
/// Throws a [FormatException] for anything else.
Duration parseMoment(String text) {
  final match = RegExp(r"^([0-9.]+)(ms|s)?$").firstMatch(text.trim());
  final number = match == null ? null : num.tryParse(match[1]!);
  if (number == null) {
    throw FormatException('"$text" is not a moment like 250ms or 1.5s');
  }
  final ms = match![2] == "ms" ? number : number * 1000;
  return Duration(microseconds: (ms * 1000).round());
}

/// The frames a second a talk plays, `framesPerSecond` of the
/// framework, which this plain Dart file cannot import: a film's frame rate
/// divides it, so every film frame is a frame of the talk.
const _talkFramesPerSecond = 60;
