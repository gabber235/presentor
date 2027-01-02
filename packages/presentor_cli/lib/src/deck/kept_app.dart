import "dart:async";
import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/deck/deck_failure.dart";
import "package:presentor_cli/src/deck/graphics_card.dart";
import "package:presentor_cli/src/deck/hidden_app.dart";
import "package:presentor_cli/src/deck/kept_home.dart";
import "package:presentor_cli/src/deck/open_app.dart";
import "package:presentor_cli/src/deck/running_code.dart";
import "package:presentor_timing/presentor_timing.dart";

/// How many apps are left after [KeptApp.closeAll]: those that are still
/// [drawing], and those that were told to end and did not ([stuck]).
typedef LeftApps = ({int drawing, int stuck});

/// An app on the graphics card that stays open after a run, so the next one
/// draws sooner.
///
/// A process of its own keeps it, as the command that started it ends. That
/// process listens on a port of this computer, and lets in who knows the key in
/// its [KeptHome]. One command at a time has the app, for as long as it stays
/// connected, and the command that started it is the first. Every run starts the
/// code anew, so nothing of an earlier one is left in it.
///
/// The app ends when nobody asked for it for a while, when its command is
/// stopped halfway, when something went wrong with it, when its home is removed
/// and with [closeAll].
class KeptApp {
  KeptApp._(this._home, this._line, this._lines);

  final KeptHome _home;
  final Socket _line;
  final StreamIterator<String> _lines;

  /// How long an app stays open that nobody asks for.
  static final patience = 5.minutes;

  /// How long one stays that was started as others were busy.
  static final _patienceOfMore = 1.minutes;

  /// An app of [built] that is free, or a new one, which starts with [code]. Call
  /// it while no other command can be in here or in [closeAll].
  ///
  /// Throws a [NoCard] when it does not start.
  static Future<KeptApp> of(BuiltApp built, {required String code}) async {
    var hasOthers = false;
    for (final home in KeptHome.allIn(built.place)) {
      if (home.isLeft) {
        home.remove();
        continue;
      }
      final app = await _taken(home);
      if (app == null) {
        hasOthers = true;
        continue;
      }
      if (home.hasSamePath) return app;
      await app._end();
    }
    final home = KeptHome.make(
      built,
      code: code,
      patience: hasOthers ? _patienceOfMore : patience,
    );
    try {
      await _startKeeper(home.folder);
      if (await _taken(home, isMaker: true, within: 1.minutes)
          case final app?) {
        return app;
      }
    } on Object {
      home.remove();
      rethrow;
    }
    home.remove();
    throw const NoCard("the app that draws did not answer");
  }

  /// Starts this program once more, to keep the app of [folder]. It is on its
  /// own, so it lives on when this one ends, and holds none of its output.
  static Future<void> _startKeeper(Directory folder) {
    final program = Platform.resolvedExecutable;
    final isDart = p.basenameWithoutExtension(program).startsWith("dart");
    final packages = Platform.packageConfig;
    return Process.start(
      program,
      [
        if (isDart) ...[
          if (packages != null)
            "--packages=${packages.startsWith("file:") ? packages : p.absolute(packages)}",
          Platform.script.toFilePath(),
        ],
        ...["deck", command, folder.path],
      ],
      workingDirectory: Directory.systemTemp.path,
      environment: const {"PRESENTOR_NO_UPDATE_CHECK": "true"},
      mode: ProcessStartMode.detached,
    );
  }

  /// The word after `deck` with which this program keeps an app ([keep]).
  static const command = "keep-app";

  /// The app of [home], or null when another has it or it does not open [within]
  /// that time. Only the one that made the home gets it the first time.
  static Future<KeptApp?> _taken(
    KeptHome home, {
    bool isMaker = false,
    Duration within = Duration.zero,
  }) async {
    final waited = Stopwatch()..start();
    while (true) {
      if (await _at(home, isMaker: isMaker) case final app?) return app;
      if (waited.elapsed >= within) return null;
      await Future<void>.delayed(20.ms);
    }
  }

  static Future<KeptApp?> _at(KeptHome home, {required bool isMaker}) async {
    final Socket line;
    final KeptDoor door;
    try {
      final open = home.door;
      if (open == null) return null;
      door = open;
      line = await Socket.connect(InternetAddress.loopbackIPv4, door.port);
    } on SocketException {
      return null;
    } on FileSystemException {
      return null;
    }
    line.done.ignore();
    final app = KeptApp._(
      home,
      line,
      StreamIterator(line.lines.handleError((_) {})),
    );
    final answer = await app._ask({
      "key": door.key,
      "isMaker": isMaker,
    }, within: 10.seconds);
    if (answer case {
      "sign": final sign,
      "isFree": true,
    } when sign == door.sign) {
      return app;
    }
    app.leave();
    return null;
  }

  Future<Object?> _ask(
    Map<String, Object?> question, {
    Duration? within,
  }) async {
    _line.writeln(jsonEncode(question));
    final isThere = _lines.moveNext();
    final hasAnswer = within == null
        ? await isThere
        : await isThere.timeout(within, onTimeout: () => false);
    return hasAnswer ? jsonDecode(_lines.current) : null;
  }

  /// Waits until the app runs.
  ///
  /// Throws a [NoCard] when it does not.
  Future<void> ready() async {
    switch (await _ask({"do": "start"})) {
      case {"noCard": final String reason}:
        throw NoCard(reason);
      case null:
        throw const NoCard("the app that draws ended while it started");
    }
  }

  /// Runs [code] in the app, which makes the file [start] before anything else,
  /// and writes the file [end] once it is done ([FilmProgress.endOf]).
  Future<HiddenRun> run(
    String code, {
    required File start,
    required File end,
  }) async {
    _home.code.writeAsStringSync(code);
    final question = {"do": "run", "start": start.path, "end": end.path};
    return switch (await _ask(question)) {
      {"succeeded": final bool succeeded, "said": final String said} => (
        succeeded: succeeded,
        said: said,
      ),
      _ => (succeeded: false, said: "Error: The app that draws ended."),
    };
  }

  /// Leaves the app to the next one.
  void leave() => _line.destroy();

  /// Ends the app. False when it is still there after a while.
  Future<bool> _end() async {
    final waited = Stopwatch()..start();
    await _ask({"do": "close"}, within: 10.seconds);
    leave();
    while (_home.folder.existsSync()) {
      if (waited.elapsed > 30.seconds) return false;
      await Future<void>.delayed(20.ms);
    }
    return true;
  }

  /// Ends the apps of [place] that are free, and says how many are left. Call it
  /// while no other command can be in here or in [of], so an app that still waits
  /// for the one that made it has nobody to wait for.
  static Future<LeftApps> closeAll(Directory place) async {
    var (drawing, stuck) = (0, 0);
    for (final home in KeptHome.allIn(place)) {
      final app =
          await _taken(home) ??
          await _taken(home, isMaker: true, within: 2.seconds);
      if (app != null) {
        if (!await app._end()) stuck++;
      } else if (home.isLeft) {
        home.remove();
      } else if (home.door == null) {
        stuck++;
      } else {
        drawing++;
      }
    }
    return (drawing: drawing, stuck: stuck);
  }

  /// Keeps the app of [folder] on the card that [find] finds, until it has to
  /// end: what the process does that [of] starts.
  static Future<void> keep(
    Directory folder, {
    FindCard find = GraphicsCard.find,
    Duration? patience,
  }) => _Keeper(KeptHome(folder), find, patience ?? 1.minutes).work();
}

/// The other side of a [KeptApp].
class _Keeper {
  _Keeper(this._home, this._find, this._patience);

  final KeptHome _home;
  final FindCard _find;

  /// How long the code of a run may take to start. What it does after that takes
  /// as long as it takes.
  final Duration _patience;
  final _isOver = Completer<void>();
  late final _keys = _home.keys!;
  late Future<void> _starting;

  GraphicsCard? _card;
  OpenApp? _app;
  String? _noCard;
  Socket? _guest;

  /// Whether the one that made the home has still to come.
  var _isPromised = true;

  /// Since when nobody has the app, by the clock: a computer that slept counts
  /// as time that passed.
  var _freeSince = DateTime.now();

  /// The code that the app has, which is null when it does not say. There is none
  /// until its first run.
  Future<RunningCode?>? _code;

  bool get _isForgotten =>
      _guest == null &&
      DateTime.now().difference(_freeSince) >
          (_isPromised ? 1.minutes : _home.patience);

  Future<void> work() async {
    final life = _home.keep();
    ServerSocket? server;
    Timer? watch;
    _starting = Future.value();
    try {
      server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0)
        ..listen((line) => _receive(line).whenComplete(line.destroy).ignore());
      _home.openAt(server.port);
      _starting = _start();
      watch = Timer.periodic(2.seconds, (_) {
        if (!_home.isThere || _isForgotten) _end();
      });
      await _isOver.future;
    } finally {
      watch?.cancel();
      try {
        await _letGo();
        await _starting;
        await _letGo();
      } finally {
        await server?.close();
        life.closeSync();
        _home.remove();
      }
    }
  }

  void _end() {
    if (!_isOver.isCompleted) _isOver.complete();
  }

  /// Starts the app. When it does not start on the desktop, which can refuse it,
  /// it gets a screen of its own once.
  Future<void> _start() async {
    _noCard = null;
    try {
      if (await _opensOn(await _find())) return;
      _noCard = "the app did not start, see ${_home.app.log(_app!.said).path}";
      if (!_card!.isOfDesktop) return;
      await _letGo();
      if (await _opensOn(await _find(onDesktop: false))) _noCard = null;
    } on NoCard catch (error) {
      _noCard ??= error.reason;
    } on Object catch (error) {
      _noCard = "the app did not start: $error";
    }
  }

  /// Whether the app starts on [card]. It counts as started when only its code is
  /// wrong, as another card would not help.
  Future<bool> _opensOn(GraphicsCard card) async {
    _card = card;
    final app = _app = await _home.app.open(_home.code, card: card);
    app.ended.then((_) {
      if (_guest == null && !_isPromised) _end();
    }).ignore();
    return await app.started || DeckFailure.isInCode(app.said);
  }

  /// Ends the app and gives the card back.
  Future<void> _letGo() async {
    try {
      await _app?.close();
    } finally {
      await _card?.close();
    }
  }

  /// Starts the app once more, with nothing of what it was.
  Future<void> _startAgain() => _starting = () async {
    if (_isOver.isCompleted) return;
    await _letGo();
    _code = null;
    await _start();
  }();

  /// Talks with who comes in over [line], when that has the key. Who has not
  /// gets no answer and keeps nobody from the app.
  Future<void> _receive(Socket line) async {
    line.done.ignore();
    var hasKey = false;
    var heard = 0;
    final lines = StreamIterator(
      line
          .takeWhile((part) => hasKey || (heard += part.length) < 1000)
          .lines
          .handleError((_) {}),
    );
    final hasSpoken = await lines.moveNext().timeout(
      5.seconds,
      onTimeout: () => false,
    );
    if (!hasSpoken) return;
    final asked = jsonDecode(lines.current);
    if (asked is! Map || asked["key"] != _keys.key) return;
    hasKey = true;
    final isGone = _isOver.isCompleted || _isForgotten;
    final isFree = !isGone && _guest == null && asked["isMaker"] == _isPromised;
    if (isFree) _guest = line;
    line.writeln(jsonEncode({"sign": _keys.sign, "isFree": isFree}));
    if (!isFree) {
      await line.flush();
      return;
    }
    _isPromised = false;
    try {
      await _serve(line, lines);
    } finally {
      _guest = null;
      _freeSince = DateTime.now();
      if (_noCard != null || (_app?.hasEnded ?? false)) _end();
    }
  }

  /// Answers every question that comes in over [lines]. The app ends with a
  /// guest that leaves before it has its answer.
  Future<void> _serve(Socket line, StreamIterator<String> lines) async {
    var hasNext = lines.moveNext();
    while (await hasNext) {
      final question = lines.current;
      hasNext = lines.moveNext();
      final answer = await Future.any([
        _answer(question),
        hasNext.then((_) => null),
      ]);
      if (answer == null) return _end();
      line.writeln(jsonEncode(answer));
    }
  }

  /// The answer to [question]. An error is one too, and ends the app.
  Future<Map<String, Object?>?> _answer(String question) async {
    try {
      switch (jsonDecode(question)) {
        case {"do": "start"}:
          await _starting;
          return {"noCard": ?_noCard};
        case {
          "do": "run",
          "start": final String start,
          "end": final String end,
        }:
          final run = await _run(start: File(start), end: File(end));
          return {"succeeded": run.succeeded, "said": run.said};
        case {"do": "close"}:
          _end();
      }
      return const {};
    } on Object catch (error) {
      _end();
      return {
        "succeeded": false,
        "said": "Error: The app that draws failed: $error",
      };
    }
  }

  Future<HiddenRun> _run({required File start, required File end}) async {
    if (_code case final code? when !((await code)?.isFollowed ?? false)) {
      await _startAgain();
    }
    final isFirst = _code == null;
    var begun = await _begins(start);
    if (!isFirst && begun == _Begun.not) {
      await _startAgain();
      begun = await _begins(start);
    }
    if (_noCard case final reason?) {
      return (succeeded: false, said: "Error: There is no app: $reason.");
    }
    if (begun == _Begun.isWrong) return (succeeded: false, said: _app!.said);
    if (begun == _Begun.not) {
      final reason = _app!.hasEnded
          ? ""
          : "\nError: The app did not start the code.";
      _end();
      return (succeeded: false, said: "${_app!.said}$reason");
    }
    return _app!.done(
      () => switch (end.existsSync() ? end.readAsStringSync() : "") {
        "" => null,
        final said => said,
      },
    );
  }

  /// Starts the code of the home in the app, which makes the file [start] then.
  Future<_Begun> _begins(File start) async {
    final app = _app!;
    final since = DateTime.now();
    if (!await app.restart()) {
      return app.hasEnded ? _Begun.not : _Begun.isWrong;
    }
    _code = Future.value();
    final waited = Stopwatch()..start();
    while (!start.existsSync()) {
      if (app.hasEnded || waited.elapsed > _patience) return _Begun.not;
      await Future<void>.delayed(20.ms);
    }
    _code = _codeOf(app, since: since);
    return _Begun.runs;
  }
}

Future<RunningCode?> _codeOf(OpenApp app, {required DateTime since}) async {
  final service = app.service;
  if (service == null) return null;
  try {
    return await RunningCode.of(service, since: since);
  } on Object {
    return null;
  }
}

/// What came of starting the code of a run.
enum _Begun {
  /// It runs.
  runs,

  /// It does not compile.
  isWrong,

  /// Nothing is known to run: the app ended or did not say that it started.
  not,
}

extension on Stream<List<int>> {
  Stream<String> get lines => cast<List<int>>()
      .transform(const Utf8Decoder(allowMalformed: true))
      .transform(const LineSplitter());
}
