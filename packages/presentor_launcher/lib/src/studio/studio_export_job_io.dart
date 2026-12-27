part of "studio_export_io.dart";

class _DesktopExportJob implements StudioExportJob {
  _DesktopExportJob({
    required this.request,
    required this.tempOutputPath,
    required this.jobFolder,
    required this.command,
    required this.startProcess,
    required this.pollInterval,
    required this.displayPath,
  }) {
    _running = _run();
  }

  final StudioExportRequest request;
  final String tempOutputPath;
  final Directory jobFolder;
  final ResolvedExportCommand command;
  final ExportProcessStarter startProcess;
  final Duration pollInterval;
  final String Function(String path) displayPath;

  final _events = StreamController<StudioExportEvent>();
  late final Future<void> _running;
  Process? _process;
  Timer? _poller;
  Future<void>? _cancelling;
  bool _cancelled = false;
  bool _finished = false;
  FilmProgress? _film;
  final _pace = StudioExportPace();
  final _clock = Stopwatch()..start();

  File get _progressFile => File(p.join(jobFolder.path, FilmProgress.file));

  File get _tempFile => File(tempOutputPath);

  @override
  Stream<StudioExportEvent> get events => _events.stream;

  Future<void> _run() async {
    final targetFile = File(request.outputPath);

    _emit(StudioExportProgress.ofFilm(null));

    final Process process;
    try {
      process = await startProcess(command);
    } on ProcessException catch (error) {
      _cleanupTempFiles();
      if (_cancelled) return _finish(const StudioExportCancelled());
      _finish(
        StudioExportFailed(
          message:
              'Could not start "${command.executable}": ${error.message}. '
              "Make sure Presentor and Dart are installed and on PATH.",
          details: "$error",
          commandLine: command.displayCommand,
          workingDirectory: command.workingDirectory,
        ),
      );
      return;
    } on Object catch (error) {
      _cleanupTempFiles();
      if (_cancelled) return _finish(const StudioExportCancelled());
      _finish(
        StudioExportFailed(
          message: "Could not start the export process: $error",
          details: "$error",
          commandLine: command.displayCommand,
          workingDirectory: command.workingDirectory,
        ),
      );
      return;
    }

    if (_cancelled) {
      await _terminateProcessTree(process);
      _cleanupTempFiles();
      _finish(const StudioExportCancelled());
      return;
    }
    _process = process;

    final stderrLines = <String>[];
    final stdoutLines = <String>[];

    final stdoutDone = process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen((line) => _recordLine(stdoutLines, line))
        .asFuture<void>();

    final stderrDone = process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen((line) => _recordLine(stderrLines, line))
        .asFuture<void>();

    _poller = Timer.periodic(pollInterval, (_) {
      if (_finished || _cancelled) return;
      _readProgress();
    });

    final code = await process.exitCode;
    _poller?.cancel();
    _poller = null;
    await Future.wait([
      stdoutDone.catchError((Object _) {}),
      stderrDone.catchError((Object _) {}),
    ]);

    if (_cancelled) {
      await _cancelling;
      _cleanupTempFiles();
      _finish(const StudioExportCancelled());
      return;
    }

    if (code != 0) {
      _cleanupTempFiles();
      final combined = [
        if (stderrLines.isNotEmpty) stderrLines.join("\n"),
        if (stdoutLines.isNotEmpty) stdoutLines.join("\n"),
      ].join("\n\n").trim();
      _finish(
        StudioExportFailed(
          message: _summarizeFailure(code, stderrLines, stdoutLines),
          details: combined.isEmpty ? null : combined,
          exitCode: code,
          commandLine: command.displayCommand,
          workingDirectory: command.workingDirectory,
        ),
      );
      return;
    }

    final int bytes;
    try {
      bytes = _tempFile.lengthSync();
    } on FileSystemException {
      _cleanupTempFiles();
      _finish(
        StudioExportFailed(
          message: "The renderer did not produce a readable video.",
          details: stdoutLines.join("\n").trim(),
          exitCode: code,
          commandLine: command.displayCommand,
          workingDirectory: command.workingDirectory,
        ),
      );
      return;
    }
    if (bytes == 0) {
      _cleanupTempFiles();
      _finish(
        StudioExportFailed(
          message:
              "The renderer produced an empty video. The destination was left unchanged.",
          details: stdoutLines.join("\n").trim(),
          exitCode: code,
          commandLine: command.displayCommand,
          workingDirectory: command.workingDirectory,
        ),
      );
      return;
    }

    if (!request.overwriteConfirmed && targetFile.existsSync()) {
      _cleanupTempFiles();
      _finish(
        StudioExportFailed(
          message: "A file already exists at ${displayPath(targetFile.path)}.",
          requiresOverwriteConsent: true,
        ),
      );
      return;
    }

    try {
      _tempFile.renameSync(targetFile.path);
    } on FileSystemException catch (error) {
      _cleanupTempFiles();
      _finish(
        StudioExportFailed(
          message:
              "Could not save the video to ${displayPath(targetFile.path)}: "
              "${error.message}",
          details: "$error",
          commandLine: command.displayCommand,
          workingDirectory: command.workingDirectory,
        ),
      );
      return;
    }

    final parsed = parseStudioExportReport(
      _reportText(),
      fallbackOutputPath: targetFile.path,
      fallbackFps: request.fps,
      fallbackTheme: request.theme,
    );
    _finish(
      StudioExportSucceeded(
        outputPath: targetFile.path,
        fps: parsed.fps,
        theme: parsed.theme,
        frames: parsed.frames,
        seconds: parsed.seconds,
        fileSizeBytes: bytes,
        audioClipCount: parsed.audioClipCount,
        audioCuts: parsed.audioCuts,
      ),
    );
  }

  String _reportText() {
    try {
      return File(p.join(jobFolder.path, "report.json")).readAsStringSync();
    } on FileSystemException {
      return "";
    }
  }

  /// Tells how far the renderer is once it wrote something new.
  void _readProgress() {
    final FilmProgress? film;
    try {
      film = FilmProgress.of(jsonDecode(_progressFile.readAsStringSync()));
    } on FileSystemException {
      return;
    } on FormatException {
      return;
    }
    if (film == null || film == _film) return;
    _film = film;
    _emit(
      StudioExportProgress.ofFilm(
        film,
        left: film.step == FilmStep.drawing
            ? _pace.leftAt(_clock.elapsed, film.frame, film.total)
            : null,
      ),
    );
  }

  void _emit(StudioExportEvent event) {
    if (_events.isClosed || _finished) return;
    _events.add(event);
  }

  void _finish(StudioExportEvent event) {
    if (_finished) return;
    _finished = true;
    _poller?.cancel();
    for (final name in [
      "request.json",
      FilmProgress.file,
      "report.json",
      "report.txt",
    ]) {
      _deleteIfExists(File(p.join(jobFolder.path, name)));
    }
    try {
      final shared = Directory(p.join(jobFolder.path, FilmProgress.shared));
      if (shared.existsSync()) shared.deleteSync(recursive: true);
      if (jobFolder.existsSync()) jobFolder.deleteSync();
    } on FileSystemException {
      debugPrint("Studio could not remove the export folder ${jobFolder.path}");
    }
    _poller = null;
    if (!_events.isClosed) {
      _events.add(event);
      unawaited(_events.close());
    }
  }

  void _cleanupTempFiles() {
    _deleteIfExists(_tempFile);
  }

  @override
  Future<void> cancel() {
    if (_finished) return Future<void>.value();
    return _cancelling ??= _cancelNow();
  }

  Future<void> _cancelNow() async {
    _cancelled = true;
    _poller?.cancel();
    _poller = null;
    final process = _process;
    if (process == null) return _running;
    await _terminateProcessTree(process);
    _cleanupTempFiles();
    _finish(const StudioExportCancelled());
  }

  static void _recordLine(List<String> lines, String line) {
    if (lines.length >= 200) lines.removeAt(0);
    lines.add(line);
  }
}

Future<void> _terminateProcessTree(Process process) async {
  final rootPid = process.pid;
  if (Platform.isWindows) {
    try {
      await Process.run("taskkill", ["/PID", "$rootPid", "/T", "/F"]);
    } on ProcessException {
      process.kill(ProcessSignal.sigkill);
    }
    await process.exitCode.timeout(2.seconds, onTimeout: () => -1);
    return;
  }

  final tracked = <int>{
    ...await _descendantPids({rootPid}),
  };
  for (final childPid in tracked.toList().reversed) {
    Process.killPid(childPid);
  }
  for (final childPid in (await _descendantPids({
    rootPid,
    ...tracked,
  })).reversed) {
    if (tracked.add(childPid)) Process.killPid(childPid);
  }
  Process.killPid(rootPid);

  final exited = await process.exitCode
      .then((_) => true)
      .timeout(1.seconds, onTimeout: () => false);

  tracked.addAll(await _descendantPids({rootPid, ...tracked}));
  for (final childPid in tracked.toList().reversed) {
    Process.killPid(childPid, ProcessSignal.sigkill);
  }
  if (!exited) {
    Process.killPid(rootPid, ProcessSignal.sigkill);
    await process.exitCode.timeout(2.seconds, onTimeout: () => -1);
  }
}

/// The processes started by [parents], and by those in turn. A child of a
/// process that is gone is found only by naming every parent it could have.
Future<List<int>> _descendantPids(Set<int> parents) async {
  final ProcessResult result;
  try {
    result = await Process.run("ps", ["-e", "-o", "pid=,ppid="]);
  } on ProcessException {
    return const [];
  }
  if (result.exitCode != 0) return const [];
  final childrenByParent = <int, List<int>>{};
  for (final line in LineSplitter.split("${result.stdout}")) {
    final parts = line.trim().split(RegExp(r"\s+"));
    if (parts.length != 2) continue;
    final child = int.tryParse(parts[0]);
    final parent = int.tryParse(parts[1]);
    if (child == null || parent == null) continue;
    (childrenByParent[parent] ??= []).add(child);
  }
  final ordered = <int>[];
  final seen = {...parents};
  final queue = [...parents];
  while (queue.isNotEmpty) {
    final current = queue.removeAt(0);
    for (final child in childrenByParent[current] ?? const <int>[]) {
      if (!seen.add(child)) continue;
      ordered.add(child);
      queue.add(child);
    }
  }
  return ordered;
}

void _deleteIfExists(File file) {
  try {
    if (file.existsSync()) file.deleteSync();
  } on FileSystemException {
    return;
  }
}
