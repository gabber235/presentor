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

  /// Looks at everything an agent checks after a change, in one run.
  check(
    "all of it after a change: lint, words on the slide, notes against their "
    "plan, and a picture of every stage",
    {
      DeckOption.slide,
      DeckOption.theme,
      DeckOption.knob,
      DeckOption.scale,
      DeckOption.jobs,
    },
  ),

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
  script(
    "the talk as a table: says, read aloud, moves, animates, plan, "
    "rehearsed",
    {DeckOption.slide, DeckOption.knob},
  ),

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

  /// Whether the command shows the slides, where the others only play them.
  bool get draws => switch (this) {
    shoot || lint || check || probe || handout || film => true,
    list || script || timeline => false,
  };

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
  knob(
    "name=value",
    "try a value (repeatable). Use name=a,b,c with shoot to compare values",
  ),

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
        "computer, and 1 for a film with 3D, where each process has to draw "
        "every frame for the light to go on, so more take longer); fewer take "
        "less memory",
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
    ..writeln(
      "presentor deck close   (the app that stays open for 3D; it also ends "
      "by itself)",
    )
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
