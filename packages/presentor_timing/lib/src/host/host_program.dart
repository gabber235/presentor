import "dart:async";
import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;

/// A program of the Flutter SDK and how to start it.
///
/// On Windows `flutter` and `dart` are batch files, which only run in a shell,
/// where an `&` or `%` in a folder's name has a meaning of its own. So there
/// this finds the `dart.exe` of the SDK and starts the Flutter tool with it,
/// as `flutter.bat` does. Only an SDK that never ran falls back to the batch
/// file.
class HostProgram {
  const HostProgram._(
    this.name,
    this.executable, {
    this.leading = const [],
    this.environment = const {},
    this.runInShell = false,
  });

  /// The `dart` found with [host].
  factory HostProgram.dart([ProgramHost host = const ProgramHost()]) {
    if (!host.isWindows) return const HostProgram._("dart", "dart");
    final executable = host._dartExe;
    return HostProgram._(
      "dart",
      executable ?? "dart",
      runInShell: executable == null,
    );
  }

  /// The `flutter` found with [host].
  factory HostProgram.flutter([ProgramHost host = const ProgramHost()]) {
    if (!host.isWindows) return const HostProgram._("flutter", "flutter");
    for (final bin in host._folders) {
      if (!File(p.join(bin, "flutter.bat")).existsSync()) continue;
      final dart = p.joinAll([bin, ..._bundledDart]);
      final tool = p.join(bin, "cache", "flutter_tools.snapshot");
      if (!File(dart).existsSync() || !File(tool).existsSync()) continue;
      return HostProgram._(
        "flutter",
        dart,
        leading: [tool],
        environment: {"FLUTTER_ROOT": p.dirname(bin)},
      );
    }
    return const HostProgram._("flutter", "flutter", runInShell: true);
  }

  /// The program called [name] that `dart install` put on this computer, or
  /// null when there is none.
  ///
  /// This is the program itself. The batch file that Windows has on the path
  /// for it would read an `&` or `%` in an argument as its own.
  static HostProgram? installed(
    String name, [
    ProgramHost host = const ProgramHost(),
  ]) {
    final folder = host._installFolder;
    if (folder == null) return null;
    if (!host.isWindows) {
      final program = File(p.join(folder, name));
      return program.existsSync() ? HostProgram._(name, program.path) : null;
    }
    final batch = File(p.join(folder, "$name.bat"));
    if (!batch.existsSync()) return null;
    final program = RegExp(
      r'^"([^"]+)" %\*',
      multiLine: true,
    ).firstMatch(batch.readAsStringSync())?.group(1);
    if (program == null || !File(program).existsSync()) return null;
    return HostProgram._(name, program);
  }

  static const _bundledDart = ["cache", "dart-sdk", "bin", "dart.exe"];

  /// The program's name as a person types it.
  final String name;

  /// The file that is started.
  final String executable;

  /// The arguments that go before the caller's.
  final List<String> leading;

  /// The environment variables the program needs besides the ones it inherits.
  final Map<String, String> environment;

  /// Whether it only runs in a shell.
  final bool runInShell;

  /// Runs it with [arguments] in [folder] to its end, or until it says a line
  /// that [until] is true for: then it is stopped and has failed.
  ///
  /// Throws a [ProcessException] when the program is not on the path.
  Future<ProcessResult> run(
    List<String> arguments, {
    String? folder,
    bool Function(String line)? until,
  }) async {
    final process = await Process.start(
      executable,
      [...leading, ...arguments],
      workingDirectory: folder,
      environment: environment,
      runInShell: runInShell,
    );
    unawaited(process.stdin.close());
    Timer? stopped;
    Future<String> read(Stream<List<int>> stream) async {
      final said = StringBuffer();
      final lines = stream
          .transform(systemEncoding.decoder)
          .transform(const LineSplitter());
      await for (final line in lines) {
        said.writeln(line);
        if (stopped != null || until == null || !until(line)) continue;
        stopped = process._end();
      }
      return "$said";
    }

    final (said, errors, code) = await (
      read(process.stdout),
      read(process.stderr),
      process.exitCode,
    ).wait;
    final wasStopped = stopped != null;
    stopped?.cancel();
    return ProcessResult(
      process.pid,
      wasStopped && code == 0 ? 1 : code,
      said,
      errors,
    );
  }

  /// Runs it with [arguments] in [folder] to its end, or for [limit] by the
  /// clock: then it is stopped and this gives null. It has a moment to end what
  /// it started itself. The limit holds for its output too, which something it
  /// left behind can keep open.
  ///
  /// Throws a [ProcessException] when the program is not on the path.
  Future<ProcessResult?> runWithin(
    Duration limit,
    List<String> arguments, {
    String? folder,
  }) async {
    final process = await Process.start(
      executable,
      [...leading, ...arguments],
      workingDirectory: folder,
      environment: environment,
      runInShell: runInShell,
    );
    final said = [StringBuffer(), StringBuffer()];
    final reads = [
      for (final (index, stream) in [process.stdout, process.stderr].indexed)
        stream.transform(systemEncoding.decoder).listen(said[index].write),
    ];
    final ends = Future.wait([
      process.exitCode,
      for (final read in reads) read.asFuture(0),
    ]);
    try {
      final [code, ...] = await ends.timeout(limit);
      return ProcessResult(process.pid, code, "${said.first}", "${said.last}");
    } on TimeoutException {
      final timer = process._end();
      await process.exitCode;
      timer.cancel();
      return null;
    } finally {
      for (final read in reads) {
        unawaited(read.cancel());
      }
    }
  }

  /// Runs it with [arguments] in [folder] in this terminal, and returns its
  /// exit code.
  ///
  /// Throws a [ProcessException] when the program is not on the path.
  Future<int> runHere(List<String> arguments, {String? folder}) async {
    final process = await Process.start(
      executable,
      [...leading, ...arguments],
      workingDirectory: folder,
      environment: environment,
      runInShell: runInShell,
      mode: ProcessStartMode.inheritStdio,
    );
    return process.exitCode;
  }
}

extension on Process {
  static const _toEnd = Duration(seconds: 10);

  /// Asks it to end what it started and itself, and ends it when the timer that
  /// this gives runs out.
  Timer _end() {
    kill();
    return Timer(_toEnd, () => kill(ProcessSignal.sigkill));
  }
}

/// Where [HostProgram] looks: this process, unless told otherwise.
class ProgramHost {
  /// A host that looks where this process would, with what is given in place
  /// of its own [operatingSystem], [environment] or [resolvedExecutable].
  const ProgramHost({
    String? operatingSystem,
    Map<String, String>? environment,
    String? resolvedExecutable,
  }) : _operatingSystem = operatingSystem,
       _environment = environment,
       _resolvedExecutable = resolvedExecutable;

  final String? _operatingSystem;
  final Map<String, String>? _environment;
  final String? _resolvedExecutable;

  /// Whether programs start the way Windows starts them.
  bool get isWindows =>
      (_operatingSystem ?? Platform.operatingSystem) == "windows";

  Iterable<String> get _folders {
    final environment = _environment ?? Platform.environment;
    final path = environment["PATH"] ?? environment["Path"] ?? "";
    return path.split(";").where((folder) => folder.isNotEmpty);
  }

  /// Where `dart install` puts the programs a person can start.
  String? get _installFolder {
    final environment = _environment ?? Platform.environment;
    String? folder(String variable, [List<String> below = const []]) =>
        switch (environment[variable]) {
          null || "" => null,
          final found => p.joinAll([found, ...below]),
        };
    final data =
        folder("DART_DATA_HOME") ??
        switch (_operatingSystem ?? Platform.operatingSystem) {
          "windows" => folder("LOCALAPPDATA", ["Dart"]),
          "macos" => folder("HOME", ["Library", "Application Support", "Dart"]),
          _ =>
            folder("XDG_STATE_HOME", ["Dart"]) ??
                folder("HOME", [".local", "state", "Dart"]),
        };
    return data == null ? null : p.join(data, "install", "bin");
  }

  String? get _dartExe {
    final candidates = [
      if (_resolvedExecutable ?? Platform.resolvedExecutable case final running
          when p.basename(running).toLowerCase() == "dart.exe")
        running,
      for (final folder in _folders) ...[
        p.join(folder, "dart.exe"),
        p.joinAll([folder, ...HostProgram._bundledDart]),
      ],
    ];
    return candidates.where((path) => File(path).existsSync()).firstOrNull;
  }
}
