import "package:presentor_cli/src/deck_options.dart";
import "package:presentor_cli/src/deck_parser.dart";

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
    this.today,
    this.hasDepth = false,
  });

  /// Parses the arguments after `deck`, such as `shoot intro --slide 3`.
  ///
  /// Throws a [FormatException] for anything it does not know, and for an
  /// option the command does not take, since an ignored option would give a
  /// result that looks like an answer to a different question.
  factory DeckRequest.parse(List<String> arguments) =>
      parseDeckRequest(arguments);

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
    today: switch (json["today"]) {
      final String day => DateTime.parse(day),
      _ => null,
    },
    hasDepth: json["hasDepth"] as bool? ?? false,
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

  /// The day a film for an audience shows as today, or `null` for the fixed
  /// day of every other picture, which comes out the same whenever it is
  /// made. Set by the command line front, so all workers show one day.
  final DateTime? today;

  /// Whether the talk can hold 3D. Its light goes on from picture to picture,
  /// so workers that share a film all have to play every frame of it.
  final bool hasDepth;

  /// This request as the run that shows [deck] with the settings of the
  /// [studioFile] and the sounds of [libraryFile] on the day [today], and
  /// writes into [out].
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
    DateTime? today,
    bool hasDepth = false,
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
    today: today,
    hasDepth: hasDepth,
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
    "at": [for (final time in at) time.inMicroseconds / 1000],
    "every": switch (every) {
      final every? => every.inMicroseconds / 1000,
      null => null,
    },
    "hold": hold.inMicroseconds / 1000,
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
    "today": today?.toIso8601String(),
    if (hasDepth) "hasDepth": true,
  };

  static Duration _duration(Object? ms) =>
      Duration(microseconds: ((ms! as num) * 1000).round());
}
