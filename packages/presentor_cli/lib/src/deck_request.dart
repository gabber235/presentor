import "package:presentor_cli/src/deck_options.dart";
import "package:presentor_cli/src/deck_parser.dart";

/// One run of a command that looks at slides: what the command line asked for,
/// and where the run writes.
///
/// The command line parses it with [parse] and sends it to the Flutter side as
/// JSON with [toJson], which reads it back with [DeckRequest.fromJson].
class DeckRequest {
  /// Creates a request; most callers use [parse] or [DeckRequest.fromJson] instead.
  const DeckRequest({
    required this.command,
    this.deck,
    this.sketch,
    this.places = const [],
    this.at = const [],
    this.every,
    this.after,
    this.themes = const ["light"],
    this.tries = const [],
    this.all = false,
    this.fps = 60,
    this.audio = allAudio,
    this.captions = false,
    this.range,
    this.take,
    this.takeRevision,
    this.frames,
    this.width,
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
    this.before,
  });

  /// Parses a command and what follows it, such as `shoot intro 3`.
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
    places: [...?(json["places"] as List?)?.cast<String>()],
    at: [for (final ms in json["at"]! as List) _duration(ms)],
    every: _optional(json["every"]),
    after: _optional(json["after"]),
    themes: (json["themes"]! as List).cast<String>(),
    tries: [...?(json["tries"] as List?)?.cast<String>()],
    all: json["all"] as bool? ?? false,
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
    width: json["width"] as int?,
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
    before: json["before"] as String?,
  );

  /// What the run does.
  final DeckCommand command;

  /// The talk, or `null` with a [sketch] or for every talk.
  final String? deck;

  /// The path of a file with slides to show in place of a talk.
  final String? sketch;

  /// The places to look at, as written ([DeckPlace]); none for all of it.
  final List<String> places;

  /// Moments within each stage to show; without them, each stage is shown
  /// once it has animated.
  final List<Duration> at;

  /// Shows each stage every this long, from its start to [after] past its
  /// motion.
  final Duration? every;

  /// How long past a stage's motion to go on, or null for what the command
  /// does by itself.
  final Duration? after;

  /// `light`, `dark` or both.
  final List<String> themes;

  /// The settings to play with in place of those of the talk, as written
  /// ([TriedSetting]).
  final List<String> tries;

  /// For [DeckCommand.check]: also looks at what did not change.
  final bool all;

  /// Frames per second of a film.
  final int fps;

  /// Audio choices match the three visible Studio lanes.
  static const allAudio = {"voice", "sounds", "music"};

  /// Lanes included in this film. An empty set makes a silent video.
  final Set<String> audio;

  /// Whether what the film says is written beside it as captions.
  final bool captions;

  /// The interval to film, or null for a full loop or the [places].
  final ({Duration start, Duration end})? range;

  /// The local recording folder to film in place of autoplay.
  final String? take;

  /// The revision of the edits to require when opening [take].
  final int? takeRevision;

  /// The folder the command line front writes the frames of a finished film
  /// into as pictures. The Flutter side, which may be the archived one of a
  /// recording, does not know it.
  final String? frames;

  /// How many dots wide a picture is, or null for what the command does by
  /// itself.
  final int? width;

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

  /// The talk's rehearsal file; set by the command line front.
  final String? rehearsals;

  /// The path of the talk's studio file, whose settings the deck plays
  /// with over its own overrides, read by the Flutter side itself. Set by
  /// the command line front.
  final String? studioFile;

  /// The path of each talk's studio file, by talk id, for a timeline of every
  /// talk, which has no one [studioFile]. Set by the command line front.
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

  /// For [DeckCommand.check]: the folder with what the last check saw and what
  /// the talk is made of now. Set by the command line front.
  final String? before;

  /// This request for the talk [deck].
  DeckRequest about(String deck) =>
      DeckRequest.fromJson({...toJson(), "deck": deck});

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
    String? before,
  }) => DeckRequest.fromJson({
    ...toJson(),
    "deck": deck,
    "out": out,
    "sketch": ?sketch,
    "output": ?output,
    "take": ?take,
    "rehearsals": rehearsals,
    "studioFile": studioFile,
    "studioFiles": studioFiles,
    "libraryFile": libraryFile,
    "today": today?.toIso8601String(),
    "hasDepth": hasDepth,
    "before": before,
  });

  /// What a recording of an earlier Presentor reads besides: it films with the
  /// code it was made with, which asks for these and has no other names for
  /// them. None of them means anything to a film.
  static const _forOldRecordings = <String, Object?>{
    "hold": 1000,
    "knobs": <String, Object?>{},
    "film": false,
    "resume": false,
    "scale": 0.5,
    "during": false,
  };

  /// Everything that decides what a film shows, as JSON: not [json] or [jobs],
  /// which only decide how it runs and reports, so two runs of the same
  /// question compare equal.
  Map<String, Object?> get question => {
    "command": command.name,
    "deck": deck,
    "sketch": sketch,
    "places": places,
    "at": [for (final time in at) _milliseconds(time)],
    "every": _milliseconds(every),
    "after": _milliseconds(after),
    "themes": themes,
    "tries": tries,
    "fps": fps,
    if (audio.length != allAudio.length) "audio": audio.toList(),
    if (captions) "captions": true,
    if (range case final r?)
      "range": [r.start.inMicroseconds, r.end.inMicroseconds],
    "take": ?take,
    "takeRevision": ?takeRevision,
    "width": width,
    "reveal": reveal,
    "output": output,
  };

  /// The [question] of a run that works in [folder], without where that is, so
  /// it equals that of a run with the same question somewhere else.
  Map<String, Object?> questionIn(String folder) => {
    ...question,
    "output": output?.replaceFirst(folder, ""),
  };

  /// The request as JSON, for [DeckRequest.fromJson] on the Flutter side.
  Map<String, Object?> toJson() => {
    ..._forOldRecordings,
    ...question,
    "all": all,
    "json": json,
    "jobs": jobs,
    "out": out,
    "rehearsals": rehearsals,
    "studioFile": studioFile,
    "studioFiles": studioFiles,
    "libraryFile": libraryFile,
    "today": today?.toIso8601String(),
    if (hasDepth) "hasDepth": true,
    "before": before,
  };

  static num? _milliseconds(Duration? time) =>
      time == null ? null : time.inMicroseconds / 1000;

  static Duration? _optional(Object? ms) => ms == null ? null : _duration(ms);

  static Duration _duration(Object? ms) =>
      Duration(microseconds: ((ms! as num) * 1000).round());
}
