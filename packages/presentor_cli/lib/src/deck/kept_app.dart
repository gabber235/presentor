import "dart:async";
import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/deck/deck_failure.dart";
import "package:presentor_cli/src/deck/graphics_card.dart";
import "package:presentor_cli/src/deck/hidden_app.dart";
import "package:presentor_cli/src/deck/open_app.dart";
import "package:presentor_timing/host.dart";
import "package:presentor_timing/presentor_timing.dart";

/// An app on the graphics card that stays open after a run, so the next one
/// draws at once.
///
/// A process of its own keeps it, as the command that started it ends. That
/// process has a folder with the code to run ([code]) and with the port on this
/// computer where it listens. One command at a time has the app, for as long as
/// it stays connected. The app ends when nobody asked for it for a while, when
/// its command is stopped halfway, when its folder is removed and with
/// [closeAll].
class KeptApp {
  KeptApp._(this._folder, this._line, this._lines);

  final Directory _folder;
  final Socket _line;
  final StreamIterator<String> _lines;

  static const _code = "main.dart";
  static const _port = "port";
  static const _settings = "app.json";

  /// How long an app stays open that nobody asks for.
  static final patience = 5.minutes;

  /// How long one stays that was started as others were busy.
  static final _patienceOfMore = 1.minutes;

  /// An app of [built] that is free, or a new one, which starts with [code].
  ///
  /// Throws a [NoCard] when it does not start.
  static Future<KeptApp> of(BuiltApp built, {required String code}) async {
    final others = _foldersIn(built.place);
    for (final folder in others) {
      if (await _taken(folder) case final app?) return app;
    }
    final folder = Directory(
      p.join(
        built.place.path,
        open,
        "$pid-${DateTime.now().microsecondsSinceEpoch}",
      ),
    )..createSync(recursive: true);
    File(p.join(folder.path, _code)).writeAsStringSync(code);
    File(p.join(folder.path, _settings)).writeAsStringSync(
      jsonEncode({
        "app": built.toJson(),
        "patience":
            (others.isEmpty ? patience : _patienceOfMore).inMilliseconds,
      }),
    );
    await _startKeeper(folder);
    final waited = Stopwatch()..start();
    while (waited.elapsed < 1.minutes) {
      if (await _taken(folder) case final app?) return app;
      await Future<void>.delayed(20.ms);
    }
    folder._remove();
    throw const NoCard("the app that draws did not answer");
  }

  /// The name of the folder in the place of an app with those that are open.
  static const open = "open";

  static List<Directory> _foldersIn(Directory place) {
    final folder = Directory(p.join(place.path, open));
    if (!folder.existsSync()) return const [];
    return folder.listSync().whereType<Directory>().toList();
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

  /// The app of [folder], or null when another has it or it is not there.
  static Future<KeptApp?> _taken(Directory folder) async {
    final file = File(p.join(folder.path, _port));
    if (!file.existsSync()) {
      final age = DateTime.now().difference(folder.statSync().changed);
      if (age > 2.minutes) folder._remove();
      return null;
    }
    final port = int.tryParse(file.readAsStringSync());
    if (port == null) return null;
    final Socket line;
    try {
      line = await Socket.connect(InternetAddress.loopbackIPv4, port);
    } on SocketException {
      folder._remove();
      return null;
    }
    final lines = StreamIterator(line.lines);
    final greeting = await lines
        .moveNext()
        .timeout(10.seconds, onTimeout: () => false)
        .then((has) => has ? lines.current : null);
    if (greeting == _greeting(folder)) return KeptApp._(folder, line, lines);
    line.destroy();
    if (greeting != _busy) folder._remove();
    return null;
  }

  static const _busy = "busy";

  static String _greeting(Directory folder) =>
      "presentor ${p.basename(folder.path)}";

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
  /// When the app runs a [version] already and the last run of it went well, it
  /// gets only what is [next] for it, as the code would say the same. Without a
  /// version the code is always new.
  Future<HiddenRun> run(
    String code, {
    required File until,
    String? version,
    Map<String, Object?> next = const {},
  }) async {
    File(p.join(_folder.path, _code)).writeAsStringSync(code);
    final question = {
      "do": "run",
      "until": until.path,
      "version": version,
      "next": next,
    };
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

  /// Ends the apps of [place] that are free, and returns how many others are
  /// still drawing.
  static Future<int> closeAll(Directory place) async {
    var busy = 0;
    for (final folder in _foldersIn(place)) {
      final app = await _taken(folder);
      if (app == null) {
        if (folder.existsSync()) busy++;
        continue;
      }
      await app._ask({"do": "close"});
      app.leave();
      final waited = Stopwatch()..start();
      while (folder.existsSync() && waited.elapsed < 15.seconds) {
        await Future<void>.delayed(20.ms);
      }
    }
    return busy;
  }

  /// Keeps the app of [folder] on the card that [find] finds, until it has to
  /// end: what the process does that [of] starts.
  static Future<void> keep(
    Directory folder, {
    Future<GraphicsCard> Function() find = GraphicsCard.find,
  }) async {
    final settings =
        jsonDecode(File(p.join(folder.path, _settings)).readAsStringSync())
            as Map<String, Object?>;
    final keeper = _Keeper(
      folder,
      BuiltApp.fromJson(settings["app"]! as Map<String, Object?>),
      (settings["patience"]! as int).ms,
      find,
    );
    await keeper.work();
  }
}

/// The other side of a [KeptApp].
class _Keeper {
  _Keeper(this._folder, this._built, this._patience, this._find);

  final Directory _folder;
  final BuiltApp _built;
  final Duration _patience;
  final Future<GraphicsCard> Function() _find;
  final _isOver = Completer<void>();
  final _idle = Stopwatch()..start();

  GraphicsCard? _card;
  OpenApp? _app;
  String? _noCard;
  String? _version;
  Socket? _guest;

  Future<void> work() async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = File(p.join(_folder.path, KeptApp._port));
    final starting = _start();
    server.listen((line) => _receive(line, starting).ignore());
    port.replaceWithString("${server.port}");
    final watch = Timer.periodic(2.seconds, (_) {
      if (!port.existsSync()) _end();
      if (_guest == null && _idle.elapsed > _patience) _end();
    });
    await _isOver.future;
    watch.cancel();
    await _app?.close();
    await starting;
    await _app?.close();
    await _card?.close();
    await server.close();
    _folder._remove();
  }

  void _end() {
    if (!_isOver.isCompleted) _isOver.complete();
  }

  Future<void> _start() async {
    try {
      final card = _card = await _find();
      final app = _app = await _built.open(
        File(p.join(_folder.path, KeptApp._code)),
        card: card,
      );
      if (await app.started || DeckFailure.isInCode(app.said)) return;
      _noCard = "the app did not start, see ${_built.log(app.said).path}";
    } on NoCard catch (error) {
      _noCard = error.reason;
    } on Object catch (error) {
      _noCard = "the app did not start: $error";
    }
  }

  Future<void> _receive(Socket line, Future<void> starting) async {
    line.done.ignore();
    if (_guest != null || _isOver.isCompleted) {
      line.writeln(KeptApp._busy);
      await line.flush();
      line.destroy();
      return;
    }
    _guest = line;
    line.writeln(KeptApp._greeting(_folder));
    var isAtWork = false;
    await for (final question in line.lines.handleError((_) {})) {
      if (isAtWork) continue;
      isAtWork = true;
      _answer(jsonDecode(question), starting)
          .then((answer) => line.writeln(jsonEncode(answer)))
          .whenComplete(() => isAtWork = false)
          .ignore();
    }
    line.destroy();
    _guest = null;
    _idle.reset();
    if (isAtWork || _noCard != null || (_app?.hasEnded ?? false)) _end();
  }

  Future<Object?> _answer(Object? question, Future<void> starting) async {
    switch (question) {
      case {"do": "start"}:
        await starting;
        return {"noCard": ?_noCard};
      case {
        "do": "run",
        "until": final String path,
        "version": final String? version,
        "next": final Map<String, Object?> next,
      }:
        final app = _app!;
        if (app.hasEnded) return {"succeeded": false, "said": app.said};
        final until = File(path);
        final isSame = version != null && version == _version;
        _version = null;
        final run = await app.run(
          () => switch (until.existsSync() ? until.readAsStringSync() : "") {
            "" => null,
            final end => end == "succeeded",
          },
          next: isSame ? next : null,
        );
        if (run.succeeded) _version = version;
        return {"succeeded": run.succeeded, "said": run.said};
      case {"do": "close"}:
        _end();
    }
    return const <String, Object?>{};
  }
}

extension on Socket {
  Stream<String> get lines => cast<List<int>>()
      .transform(const Utf8Decoder(allowMalformed: true))
      .transform(const LineSplitter());
}

extension on Directory {
  void _remove() {
    try {
      deleteSync(recursive: true);
    } on FileSystemException {
      return;
    }
  }
}
