import "package:presentor_cli/src/deck/deck_place.dart";
import "package:presentor_cli/src/deck/moment_text.dart";
import "package:presentor_cli/src/deck/tried_setting.dart";
import "package:presentor_cli/src/deck_options.dart";
import "package:presentor_cli/src/deck_request.dart";
import "package:presentor_timing/presentor_timing.dart";

/// Parses a command and what follows it; see [DeckRequest.parse].
DeckRequest parseDeckRequest(List<String> arguments) {
  if (arguments.isEmpty) throw const FormatException("Which command?");
  final command = DeckCommand.values
      .where((command) => command.name == arguments.first)
      .firstOrNull;
  if (command == null) {
    throw FormatException('Unknown command "${arguments.first}"');
  }
  return _Arguments(command).read(arguments.skip(1).toList());
}

class _Arguments {
  _Arguments(this.command);

  final DeckCommand command;
  final _names = <String>[];
  final _given = <DeckOption, List<String>>{};

  DeckRequest read(List<String> rest) {
    for (var index = 0; index < rest.length; index++) {
      final argument = rest[index];
      if (!argument.startsWith("--")) {
        _names.add(argument);
        continue;
      }
      final option = _optionOf(argument);
      if (option.value == null) {
        _given[option] = const [];
        continue;
      }
      if (index + 1 >= rest.length) {
        throw FormatException("$argument needs a value");
      }
      (_given[option] ??= []).add(rest[++index]);
    }
    _checkTogether();
    final first = _names.firstOrNull;
    final sketch = first != null && first.endsWith(".dart") ? first : null;
    final places = _names.skip(1).toList();
    final read = [for (final place in places) ...DeckPlace.parse(place)];
    final range = command == DeckCommand.film ? _rangeOf(read) : null;
    final tries = [
      for (final text in _given[DeckOption.tried] ?? const <String>[])
        TriedSetting.parse(text),
    ];
    _checkTries(tries);
    return DeckRequest(
      command: command,
      deck: sketch == null ? first : null,
      sketch: sketch,
      places: range == null ? places : const [],
      range: range,
      at: [
        for (final text in _given[DeckOption.at] ?? const <String>[])
          ...text.split(",").map(parseMoment),
      ],
      every: _every,
      after: switch (_last(DeckOption.after)) {
        final text? => parseMoment(text),
        null => null,
      },
      themes: _themes,
      tries: [for (final tried in tries) tried.text],
      all: _given.containsKey(DeckOption.all),
      fps: _fps,
      audio: _audio,
      captions: _given.containsKey(DeckOption.captions),
      take: _take,
      takeRevision: _number(DeckOption.takeRevision, least: 0),
      frames: _folder(DeckOption.frames),
      width: _number(DeckOption.width, least: 16),
      reveal: _given.containsKey(DeckOption.reveal),
      json: _given.containsKey(DeckOption.json),
      jobs: _number(DeckOption.jobs, least: 1),
      output: _output,
    );
  }

  DeckOption _optionOf(String argument) {
    final option = DeckOption.values
        .where((option) => option.flag == argument)
        .firstOrNull;
    if (option == null) throw FormatException('Unknown option "$argument"');
    if (command.takes(option)) return option;
    throw FormatException(
      "${command.typedName} does not take $argument; it takes "
      "${[for (final option in DeckOption.values)
        if (command.takes(option) && option != DeckOption.takeRevision) option.flag].join(" ")}",
    );
  }

  String? _last(DeckOption option) => _given[option]?.lastOrNull;

  int? _number(DeckOption option, {required int least}) {
    final text = _last(option);
    if (text == null) return null;
    final number = int.tryParse(text);
    if (number == null) throw FormatException('"$text" is not a number');
    if (number >= least) return number;
    throw FormatException("${option.flag} needs at least $least");
  }

  String? _folder(DeckOption option) {
    final text = _last(option);
    if (text == null || text.trim().isNotEmpty) return text;
    throw FormatException("${option.flag} needs a folder");
  }

  Duration? get _every {
    final text = _last(DeckOption.every);
    if (text == null) return null;
    final every = parseMoment(text);
    if (every > Duration.zero) return every;
    throw const FormatException("--every needs a step longer than 0");
  }

  List<String> get _themes {
    final themes = switch (_last(DeckOption.theme)) {
      null when command == DeckCommand.check => const ["light", "dark"],
      null => const ["light"],
      "both" => const ["light", "dark"],
      final text && ("light" || "dark") => [text],
      final text => throw FormatException('Unknown theme "$text"'),
    };
    final isOne = command == DeckCommand.film || command == DeckCommand.handout;
    if (themes.length == 1 || !isOne) return themes;
    throw FormatException(
      "${command.typedName} draws one theme: give --theme light or dark",
    );
  }

  int get _fps {
    final fps = _number(DeckOption.fps, least: 1) ?? framesPerSecond;
    if (framesPerSecond % fps == 0) return fps;
    throw FormatException(
      "--fps $fps does not divide the talk's $framesPerSecond frames a "
      "second, so its frames would fall between the frames a presentation "
      "presses next on; use 60, 30, 20, 15, 12 or 10",
    );
  }

  Set<String> get _audio {
    final audio = switch (_last(DeckOption.audio)) {
      null || "all" => DeckRequest.allAudio,
      "none" => <String>{},
      final text => text.split(",").toSet(),
    };
    if (DeckRequest.allAudio.containsAll(audio)) return audio;
    throw const FormatException(
      "--audio takes all, none or a list of voice,sounds,music",
    );
  }

  String? get _output {
    final path = _last(DeckOption.output);
    if (path == null || _isFilm(path)) return path;
    throw FormatException(
      "--output needs a name that ends in .mp4 or .mkv, not $path",
    );
  }

  String? get _take {
    final take = _folder(DeckOption.take);
    final hasRevision = _given.containsKey(DeckOption.takeRevision);
    if (take == null) {
      if (!hasRevision) return null;
      throw const FormatException("--take-revision needs --take");
    }
    final talk = _names.firstOrNull;
    if (talk == null || talk.endsWith(".dart")) {
      throw const FormatException("Give --take a named talk");
    }
    for (final option in const [
      DeckOption.after,
      DeckOption.tried,
      DeckOption.width,
    ]) {
      if (!_given.containsKey(option)) continue;
      throw FormatException(
        "A recording is filmed as it was made, so --take and ${option.flag} "
        "do not go together",
      );
    }
    final isPrivate = _given.containsKey(DeckOption.reveal);
    final isComplete =
        hasRevision &&
        _given.containsKey(DeckOption.output) &&
        !_given.containsKey(DeckOption.frames);
    if (!isPrivate || isComplete) return take;
    throw const FormatException(
      "A private take film needs --take-revision and --output and cannot save --frames",
    );
  }

  ({Duration start, Duration end})? _rangeOf(List<DeckPlace> places) {
    final times = places.whereType<PlaceInTime>();
    if (times.isEmpty) {
      if (places.isEmpty || !_given.containsKey(DeckOption.take)) return null;
      throw const FormatException(
        "A recording has its own times: give a stretch, such as 2s..12s",
      );
    }
    if (places case [PlaceInTime(:final start, :final end?)]) {
      return (start: start, end: end);
    }
    throw const FormatException(
      "A film is one piece: give one stretch, such as 96s..128s",
    );
  }

  void _checkTries(List<TriedSetting> tries) {
    final varied = [
      for (final tried in tries)
        if (tried.varies) tried,
    ];
    if (varied.isEmpty) return;
    if (command != DeckCommand.shoot) {
      throw FormatException(
        "Only presentor shoot compares several values, not "
        "${command.typedName}: ${varied.first.text}",
      );
    }
    if (varied.length == 1) return;
    throw FormatException(
      "presentor shoot compares the values of one setting at a time, not both "
      "${varied.first.text} and ${varied[1].text}",
    );
  }

  /// Refuses options that would otherwise be dropped without a word.
  void _checkTogether() {
    final hasMoments = _given.containsKey(DeckOption.at);
    final hasStep = _given.containsKey(DeckOption.every);
    if (hasMoments && hasStep) {
      throw const FormatException(
        "--at and --every both choose the moments; give one",
      );
    }
    if (!_given.containsKey(DeckOption.after)) return;
    if (command == DeckCommand.shoot && !hasStep) {
      throw const FormatException(
        "--after says how long --every goes on after the motion: add --every",
      );
    }
    if (command == DeckCommand.list && hasMoments) {
      throw const FormatException(
        "--after says how long to follow the values; --at shows exact moments",
      );
    }
  }
}

/// Whether ffmpeg can tell from [path] what film to make, and the lossless
/// kind from the small one.
bool _isFilm(String path) {
  final name = path.toLowerCase();
  return name.endsWith(".mp4") || name.endsWith(".mkv");
}
