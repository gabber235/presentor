import "package:presentor_cli/src/deck_options.dart";
import "package:presentor_cli/src/deck_request.dart";

/// Parses the arguments after `deck`; see [DeckRequest.parse].
DeckRequest parseDeckRequest(List<String> arguments) {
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
  var audio = DeckRequest.allAudio;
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
          "all" => DeckRequest.allAudio,
          "none" => <String>{},
          _ => text.split(",").toSet(),
        };
        if (!DeckRequest.allAudio.containsAll(audio)) {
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
        if (!_isFilm(text)) {
          throw FormatException(
            "--output needs a name that ends in .mp4 or .mkv, not $text",
          );
        }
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
  if (!(scale > 0 && scale.isFinite)) {
    throw const FormatException("--scale needs more than 0");
  }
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

/// Whether ffmpeg can tell from [path] what film to make, and the lossless
/// kind from the small one.
bool _isFilm(String path) {
  final name = path.toLowerCase();
  return name.endsWith(".mp4") || name.endsWith(".mkv");
}

/// Slides from 1 as numbers, lists and ranges, kept from 0; anything else
/// is a title or type for the Flutter side to find.
List<Object> _slides(String text) => RegExp(r"^[0-9.,]+$").hasMatch(text)
    ? [for (final slide in _numbers(text)) slide - 1]
    : [text];

/// Numbers from 1, as lists and ranges such as `3,5..6`.
List<int> _numbers(String text) {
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

T _number<T>(String text, T? Function(String) parse) =>
    parse(text) ?? (throw FormatException('"$text" is not a number'));

/// A knob value as JSON would give it: a number, true, false, or text.
Object? _jsonish(String text) => switch (text) {
  "true" => true,
  "false" => false,
  _ => num.tryParse(text) ?? text,
};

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
