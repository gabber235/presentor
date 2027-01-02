// Plain Dart without Flutter: the command line runs on the Dart VM and imports
// this file too.

/// What a run can do with the slides of a talk, and which options each takes.
enum DeckCommand {
  /// What there is, in words.
  list(
    "[talk] [where]",
    "what there is, in words: the talks, the stages of one, or everything "
        "about one slide",
    {DeckOption.at, DeckOption.after, DeckOption.tried, DeckOption.jobs},
  ),

  /// Everything that can be wrong.
  check(
    "[talk] [where]",
    "everything that can be wrong, in one run, looking only at what changed",
    {DeckOption.theme, DeckOption.tried, DeckOption.all, DeckOption.jobs},
  ),

  /// Pictures of chosen moments.
  shoot("<talk> [where]", "pictures of a talk, one sheet per slide", {
    DeckOption.at,
    DeckOption.every,
    DeckOption.after,
    DeckOption.theme,
    DeckOption.tried,
    DeckOption.width,
    DeckOption.jobs,
  }),

  /// A film of the talk as it plays by itself, or of an edited recording.
  film("<talk> [where]", "a film of it, and what is wrong with its motion", {
    DeckOption.after,
    DeckOption.theme,
    DeckOption.tried,
    DeckOption.width,
    DeckOption.fps,
    DeckOption.output,
    DeckOption.audio,
    DeckOption.captions,
    DeckOption.frames,
    DeckOption.take,
    DeckOption.takeRevision,
    DeckOption.jobs,
  }),

  /// The handout, which `presentor build <talk> pdf` makes.
  handout("<talk> pdf", "a PDF with a page per break point", {
    DeckOption.theme,
    DeckOption.width,
  }),

  /// Every stage, beat and mark with its times, for the commands that change
  /// them.
  timeline("<talk>", "the keys and times of a talk", {});

  const DeckCommand(this.arguments, this.summary, this.options);

  /// What follows the name of the command.
  final String arguments;

  /// One line on what the command does.
  final String summary;

  /// The options this command takes besides [DeckOption.everywhere].
  final Set<DeckOption> options;

  /// The commands a person types by this name.
  static const typed = [list, check, shoot, film];

  /// Whether the command shows the slides, where the others only play them.
  bool get draws => this != timeline;

  /// Whether several processes can share a run of the command.
  bool get shares => options.contains(DeckOption.jobs);

  /// Whether this command takes [option].
  bool takes(DeckOption option) =>
      DeckOption.everywhere.contains(option) || options.contains(option);

  /// How a person calls it.
  String get typedName =>
      this == handout ? "presentor build <talk> pdf" : "presentor $name";

  /// The usage of the command, which always lists what the parser takes.
  String get usage {
    final buffer = StringBuffer()
      ..writeln("presentor $name $arguments [options]")
      ..writeln()
      ..writeln("${summary[0].toUpperCase()}${summary.substring(1)}.")
      ..write(_more[this] ?? "")
      ..writeln()
      ..writeln("Where")
      ..write(_where)
      ..writeln()
      ..writeln("Options");
    for (final option in DeckOption.values) {
      if (!takes(option) || option == DeckOption.takeRevision) continue;
      final usage = "${option.flag} ${option.value ?? ""}".trimRight();
      buffer.writeln("  ${usage.padRight(28)} ${option.help}");
    }
    return buffer.toString();
  }

  static const _more = {
    list: """
Without a talk it lists the talks. With a talk it gives a line per stage: its
place, the first words, how long it moves, its plan and the time it usually
takes in rehearsals. With a place it gives all of it: the notes, the beats, the
settings and which values move.
""",
    check: """
It looks at the folder, whether the talk builds, its settings and sounds, the
layout at rest and in motion in both themes, the words and their time, and the
motion: light that flickers, jumps, pictures that stand still and uneven motion.
It draws only the stages that changed since the last time, and says what it
skipped and why. Without a talk it checks the folder and every talk in it.
It ends with exit code 1 when it finds a problem. What is only worth a look does
not count as one.
""",
    film: """
It plays as the talk plays by itself, with its sound. A film that was stopped
goes on where it was when neither the talk nor the question changed.
""",
  };

  static const _where = """
  7   7,9   7..9               slides, by number
  7/2   7/2..4                 stages of a slide
  TcpSlide/drops               a stage or beat, by key
  "head drop"                  the slide with that in its title
  122.8s   96s..128s           a moment or a stretch of the whole talk
  burst.dart                   in place of the talk: a file that declares
                               `sketch` as a Slide, a List<Slide> or a Deck
""";
}

/// An option of the commands that look at slides.
enum DeckOption {
  /// Picks moments within each stage.
  at("0.5s,1.2s", "moments within a stage, from when next is pressed"),

  /// Takes a moment at a fixed step through each stage.
  every("250ms", "a moment every step, from the start of the stage"),

  /// Sets how long past each stage's motion to go on.
  after("2s", "how long to go on after the motion"),

  /// Plays with other settings.
  tried(
    "gap=4",
    "play with another setting without writing it; a key has its settings "
        "after a colon, as in TcpSlide/drops:hold=6s. Shoot takes several "
        "values, as in gap=4,8,12, and gives each a column",
  ),

  /// Picks the light theme, the dark theme or both.
  theme("light|dark|both", "check starts with both, the others with light"),

  /// Sets how wide the pictures are.
  width("1280", "how wide a picture is, in dots"),

  /// Also checks what did not change.
  all(null, "also what did not change, and 3D without a graphics card"),

  /// Sets the frame rate of a film.
  fps("60", "frames per second: 60, 30, 20, 15, 12 or 10"),

  /// Sets where the film goes.
  output(
    "talk.mp4",
    "where the film goes (default build/film/<talk>); a .mkv keeps every "
        "frame lossless, to encode again",
  ),

  /// Which audio lanes to mix.
  audio("voice,sounds,music", "what to hear: some of these, all or none"),

  /// Also writes what the film says as captions.
  captions(null, "also write what is said beside the film, as .srt and .vtt"),

  /// Also saves the frames of a film as pictures to look through.
  frames(
    "folder",
    "also write each frame as a numbered JPEG, at most 1280 dots wide",
  ),

  /// Renders a saved recording with its edits.
  take("folder", "film the recording in this folder, with its edits"),

  /// Requires the edits seen by the presenter.
  takeRevision("3", "fail if the saved revision of --take differs"),

  /// Sets how many processes share the run.
  jobs("4", "how many processes share the work; fewer take less memory"),

  /// Draws the secrets of a deck with secrets as they are.
  reveal(null, "show the secrets of a talk that hides them"),

  /// Prints the report as JSON instead of text.
  json(null, "print the report as JSON");

  const DeckOption(this.value, this.help);

  /// An example of the value it takes, or `null` for a switch.
  final String? value;

  /// What it does, for the help of a command.
  final String help;

  /// The options every command takes.
  static const everywhere = {reveal, json};

  /// The option as typed on the command line, such as `--theme`.
  String get flag => switch (this) {
    takeRevision => "--take-revision",
    tried => "--try",
    _ => "--$name",
  };
}
