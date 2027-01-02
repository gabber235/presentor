import "dart:async";
import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/deck/deck_failure.dart";
import "package:presentor_cli/src/deck/graphics_card.dart";
import "package:presentor_cli/src/deck/hidden_app.dart";
import "package:presentor_cli/src/deck/kept_home.dart";
import "package:presentor_cli/src/deck/open_app.dart";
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
  /// it while nobody can take [built] away.
  ///
  /// Throws a [NoCard] when it does not start.
  static Future<KeptApp> of(BuiltApp built, {required String code}) async {
    var hasOthers = false;
    for (final home in KeptHome.allIn(built.place)) {
      final app = await _taken(home);
      if (app == null) {
        hasOthers |= home.folder.existsSync();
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
    await _startKeeper(home.folder);
    final waited = Stopwatch()..start();
    while (waited.elapsed < 1.minutes) {
      if (await _taken(home, isMaker: true) case final app?) return app;
      await Future<void>.delayed(20.ms);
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

  /// The app of [home], or null when another has it or it is not there, also when
  /// it goes away at this moment. Only the one that made the home gets it the
  /// first time.
  static Future<KeptApp?> _taken(KeptHome home, {bool isMaker = false}) async {
    final KeptDoor? door;
    try {
      if (home.isLeft) home.remove();
      door = home.door;
    } on FileSystemException {
      return null;
    }
    if (door == null) return null;
    final Socket line;
    try {
      line = await Socket.connect(InternetAddress.loopbackIPv4, door.port);
    } on SocketException {
      return null;
    }
    line.done.ignore();
    final app = KeptApp._(
      home,
      line,
      StreamIterator(line.lines.handleError((_) {})),
    );
    final answer = await app
        ._ask({"key": door.key, "isMaker": isMaker})
        .timeout(10.seconds, onTimeout: () => null);
    if (answer case {
      "sign": final sign,
      "isFree": true,
    } when sign == door.sign) {
      return app;
    }
    app.leave();
    return null;
  }

  Future<Object?> _ask(Map<String, Object?> question) async {
    _line.writeln(jsonEncode(question));
    return await _lines.moveNext() ? jsonDecode(_lines.current) : null;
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

  /// Runs [code] in the app until it writes the file [until], which then says
  /// whether that `succeeded`.
  ///
  /// The [sources] are the files that the code takes in, each with what stands
  /// for its text, as Flutter only looks at the time of a file to know whether it
  /// changed. Without them all code is read again, which takes longer.
  Future<HiddenRun> run(
    String code, {
    required File until,
    Map<String, String>? sources,
  }) async {
    _home.code.writeAsStringSync(code);
    final question = {"do": "run", "until": until.path, "sources": sources};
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
    await _ask({"do": "close"});
    leave();
    final waited = Stopwatch()..start();
    while (_home.folder.existsSync()) {
      if (waited.elapsed > 30.seconds) return false;
      await Future<void>.delayed(20.ms);
    }
    return true;
  }

  /// Ends the apps of [place] that are free, and says how many are left.
  static Future<LeftApps> closeAll(Directory place) async {
    var (drawing, stuck) = (0, 0);
    for (final home in KeptHome.allIn(place)) {
      final app = await _taken(home);
      if (app == null) {
        if (home.folder.existsSync()) drawing++;
        continue;
      }
      if (!await app._end()) stuck++;
    }
    return (drawing: drawing, stuck: stuck);
  }

  /// Keeps the app of [folder] on the card that [find] finds, until it has to
  /// end: what the process does that [of] starts.
  static Future<void> keep(
    Directory folder, {
    Future<GraphicsCard> Function() find = GraphicsCard.find,
  }) => _Keeper(KeptHome(folder), find).work();
}

/// The other side of a [KeptApp].
class _Keeper {
  _Keeper(this._home, this._find);

  final KeptHome _home;
  final Future<GraphicsCard> Function() _find;
  final _isOver = Completer<void>();
  late final _keys = _home.keys;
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

  /// The files of the code that the app has, each with what stood for its text,
  /// and when Flutter read them last. Null when it has none yet.
  ({Map<String, String> files, DateTime at})? _read;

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

  Future<void> _start() async {
    try {
      final card = _card = await _find();
      final app = _app = await _home.app.open(_home.code, card: card);
      app.ended.then((_) {
        if (_guest == null && !_isPromised) _end();
      }).ignore();
      if (await app.started || DeckFailure.isInCode(app.said)) return;
      _noCard = "the app did not start, see ${_home.app.log(app.said).path}";
    } on NoCard catch (error) {
      _noCard = error.reason;
    } on Object catch (error) {
      _noCard = "the app did not start: $error";
    }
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
    _read = null;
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
          "until": final String until,
          "sources": final Map<String, Object?>? sources,
        }:
          final run = await _run(File(until), sources?.cast<String, String>());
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

  Future<HiddenRun> _run(File until, Map<String, String>? sources) async {
    if (_overlooks(sources)) await _startAgain();
    var isNew = await _app!.restart();
    if (!isNew && _app!.hasEnded && _read != null) {
      await _startAgain();
      isNew = await _app!.restart();
    }
    if (_noCard case final reason?) {
      return (succeeded: false, said: "Error: There is no app: $reason.");
    }
    if (!isNew) return (succeeded: false, said: _app!.said);
    _read = (files: {...?_read?.files, ...?sources}, at: DateTime.now());
    return _app!.done(
      () => switch (until.existsSync() ? until.readAsStringSync() : "") {
        "" => null,
        final end => end == "succeeded",
      },
    );
  }

  /// Whether Flutter would go on with old code for one of [sources]. It reads a
  /// file again when that was written since the last time, and not when an older
  /// file took its place.
  bool _overlooks(Map<String, String>? sources) {
    final read = _read;
    if (read == null) return false;
    if (sources == null) return true;
    return sources.entries.any((source) {
      final known = read.files[source.key];
      if (known == null || known == source.value) return false;
      return !File(source.key).statSync().modified.isAfter(read.at);
    });
  }
}

extension on Stream<List<int>> {
  Stream<String> get lines => cast<List<int>>()
      .transform(const Utf8Decoder(allowMalformed: true))
      .transform(const LineSplitter());
}
