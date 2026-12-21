import "dart:async";
import "dart:convert";
import "dart:io";

import "package:file_selector/file_selector.dart";
import "package:flutter/foundation.dart";
import "package:path/path.dart" as p;
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_export_types.dart";

/// Whether local Studio video export is available on this platform: desktop
/// operating systems only.
bool get canExportStudioVideo =>
    Platform.isMacOS || Platform.isLinux || Platform.isWindows;

/// Creates the desktop [StudioExportRunner].
StudioExportRunner createStudioExportRunner() => DesktopStudioExportRunner();

/// The resolved executable, arguments, working directory, and environment used
/// to launch `presentor deck film`.
class ResolvedExportCommand {
  /// Creates a resolved CLI command specification.
  const ResolvedExportCommand({
    required this.executable,
    required this.arguments,
    required this.workingDirectory,
    required this.environment,
    required this.runInShell,
  });

  /// Executable to start (such as `presentor` or `dart`).
  final String executable;

  /// Full argument list passed to [executable].
  final List<String> arguments;

  /// Working directory (the talks folder root).
  final String workingDirectory;

  /// Environment variables merged over the parent environment.
  final Map<String, String> environment;

  /// Whether to run via the platform shell (needed on Windows for `.bat`).
  final bool runInShell;

  /// Human readable representation of the command for diagnostics.
  String get displayCommand => [
    _quoteIfNeeded(executable),
    for (final arg in arguments) _quoteIfNeeded(arg),
  ].join(" ");
}

/// Starts a process for [command].
typedef ExportProcessStarter =
    Future<Process> Function(ResolvedExportCommand command);

/// Runs a one-shot helper process (such as `open`, `explorer`, or `xdg-open`).
typedef ExportProcessRunner =
    Future<ProcessResult> Function(String executable, List<String> arguments);

/// Desktop [StudioExportRunner] that invokes `presentor deck film` from the
/// talks folder root, writes into a sibling temporary file, and atomically
/// replaces the destination only on success.
class DesktopStudioExportRunner implements StudioExportRunner {
  /// Creates a desktop export runner.
  DesktopStudioExportRunner({
    ExportProcessStarter? startProcess,
    ExportProcessRunner? runProcess,
    Map<String, String>? environment,
    Duration pollInterval = const Duration(milliseconds: 400),
    bool? platformSupported,
    String? operatingSystem,
  }) : _startProcess = startProcess ?? _defaultStartProcess,
       _runProcess = runProcess ?? Process.run,
       _environment = environment ?? Platform.environment,
       _pollInterval = pollInterval,
       _platformSupported = platformSupported,
       _operatingSystem = operatingSystem ?? Platform.operatingSystem;

  final ExportProcessStarter _startProcess;
  final ExportProcessRunner _runProcess;
  final Map<String, String> _environment;
  final Duration _pollInterval;
  final bool? _platformSupported;
  final String _operatingSystem;

  bool get _isMacOS => _operatingSystem == "macos";
  bool get _isWindows => _operatingSystem == "windows";
  bool get _isLinux => _operatingSystem == "linux";

  @override
  bool get supported =>
      _platformSupported ?? (_isMacOS || _isLinux || _isWindows);

  @override
  String? get unsupportedReason => supported
      ? null
      : "Video export runs the local Presentor CLI and is only available on "
            "macOS, Linux, and Windows.";

  @override
  String get revealActionLabel => switch (_operatingSystem) {
    "macos" => "Show in Finder",
    "windows" => "Show in Explorer",
    _ => "Open folder",
  };

  String? get _home => _environment["HOME"] ?? _environment["USERPROFILE"];

  String get _pathEnv => _environment["PATH"] ?? _environment["Path"] ?? "";

  @override
  String defaultOutputPath({
    required String talkId,
    required String workspacePath,
    StudioExportFormat format = StudioExportFormat.mp4,
  }) {
    final fileName = "${_sanitizeFileName(talkId)}${format.extension}";
    final home = _home;
    if (home != null && home.isNotEmpty) {
      final downloads = Directory(p.join(home, "Downloads"));
      if (downloads.existsSync()) return p.join(downloads.path, fileName);
    }
    return p.join(workspacePath, fileName);
  }

  @override
  String resolveOutputPath(String rawPath, {required String workspacePath}) {
    final trimmed = rawPath.trim();
    if (trimmed.isEmpty) return "";
    final expanded = _expandTilde(trimmed);
    if (p.isAbsolute(expanded)) return p.normalize(expanded);
    return p.normalize(p.join(workspacePath, expanded));
  }

  @override
  String displayPath(String path) {
    final home = _home;
    if (home == null || home.isEmpty) return path;
    if (path == home) return "~";
    final sep = Platform.pathSeparator;
    if (path.startsWith("$home$sep") || path.startsWith("$home/")) {
      return "~${path.substring(home.length)}";
    }
    return path;
  }

  @override
  bool fileExists(String path) =>
      path.trim().isNotEmpty && File(path).existsSync();

  @override
  bool isDirectory(String path) =>
      path.trim().isNotEmpty && Directory(path).existsSync();

  /// Resolves how to invoke `presentor deck film` in [request.workspacePath].
  ///
  /// Uses a local `presentor_cli` checkout alongside a `package_config.json`
  /// that resolves `presentor_cli` when present so the CLI matches the
  /// workspace's framework version; otherwise invokes `presentor` from `PATH`
  /// or pub cache.
  ResolvedExportCommand resolveCommand(StudioExportRequest request) {
    final root = p.normalize(Directory(request.workspacePath).absolute.path);
    final cliArgs = request.cliArguments;
    final env = <String, String>{"PRESENTOR_FOLDER": root};

    final devenvFlutterBin = Directory(
      p.join(root, ".devenv", "flutter", "bin"),
    );
    final devenvProfileBin = Directory(
      p.join(root, ".devenv", "profile", "bin"),
    );
    final pathSep = _isWindows ? ";" : ":";
    final currentPath = _pathEnv;
    final currentEntries = currentPath
        .split(pathSep)
        .where((entry) => entry.isNotEmpty)
        .toList();
    final prepend = [
      for (final dir in [devenvFlutterBin, devenvProfileBin])
        if (dir.existsSync() && !currentEntries.contains(dir.path)) dir.path,
    ];
    final effectivePath = prepend.isEmpty
        ? currentPath
        : [...prepend, ...currentEntries].join(pathSep);
    if (prepend.isNotEmpty) env["PATH"] = effectivePath;

    final localCli = _resolveLocalCli(root);
    if (localCli != null) {
      final dartBin = _resolveDartExecutable(devenvFlutterBin, effectivePath);
      return ResolvedExportCommand(
        executable: dartBin,
        arguments: [
          "run",
          "--packages=${localCli.packageConfig}",
          localCli.script,
          ...cliArgs,
        ],
        workingDirectory: root,
        environment: env,
        runInShell: _isWindows && _needsWindowsShell(dartBin),
      );
    }

    final presentorBin = _resolvePresentorExecutable(effectivePath);
    return ResolvedExportCommand(
      executable: presentorBin,
      arguments: cliArgs,
      workingDirectory: root,
      environment: env,
      runInShell: _isWindows && _needsWindowsShell(presentorBin),
    );
  }

  ({String script, String packageConfig})? _resolveLocalCli(String root) {
    final candidates = [
      (
        script: p.join(
          root,
          "presentor",
          "packages",
          "presentor_cli",
          "bin",
          "presentor.dart",
        ),
        configs: [
          p.join(root, ".dart_tool", "package_config.json"),
          p.join(root, "presentor", ".dart_tool", "package_config.json"),
        ],
      ),
      (
        script: p.join(
          root,
          "packages",
          "presentor_cli",
          "bin",
          "presentor.dart",
        ),
        configs: [p.join(root, ".dart_tool", "package_config.json")],
      ),
    ];
    for (final candidate in candidates) {
      if (!File(candidate.script).existsSync()) continue;
      for (final config in candidate.configs) {
        if (_packageConfigResolves(File(config), "presentor_cli")) {
          return (script: candidate.script, packageConfig: config);
        }
      }
    }
    return null;
  }

  String _resolveDartExecutable(
    Directory devenvFlutterBin,
    String effectivePath,
  ) {
    if (!_isWindows) {
      final pinnedDart = File(p.join(devenvFlutterBin.path, "dart"));
      return pinnedDart.existsSync() ? pinnedDart.path : "dart";
    }
    final flutterSdkDart = File(
      p.join(devenvFlutterBin.path, "cache", "dart-sdk", "bin", "dart.exe"),
    );
    if (flutterSdkDart.existsSync()) return flutterSdkDart.path;
    final pinnedExe = File(p.join(devenvFlutterBin.path, "dart.exe"));
    if (pinnedExe.existsSync()) return pinnedExe.path;
    for (final dir in effectivePath.split(";")) {
      if (dir.isEmpty) continue;
      final direct = File(p.join(dir, "dart.exe"));
      if (direct.existsSync()) return direct.path;
      final bundled = File(p.join(dir, "cache", "dart-sdk", "bin", "dart.exe"));
      if (bundled.existsSync()) return bundled.path;
    }
    final pinnedBat = File(p.join(devenvFlutterBin.path, "dart.bat"));
    return pinnedBat.existsSync() ? pinnedBat.path : "dart";
  }

  String _resolvePresentorExecutable(String effectivePath) {
    final sep = _isWindows ? ";" : ":";
    final searchDirs = <String>[
      for (final dir in effectivePath.split(sep))
        if (dir.isNotEmpty) dir,
      ..._pubCacheBinDirs(),
    ];
    final names = _isWindows
        ? const ["presentor.exe", "presentor.bat"]
        : const ["presentor"];
    for (final dir in searchDirs) {
      for (final name in names) {
        final candidate = File(p.join(dir, name));
        if (candidate.existsSync()) return candidate.path;
      }
    }
    return "presentor";
  }

  List<String> _pubCacheBinDirs() {
    final dirs = <String>[];
    final pubCache = _environment["PUB_CACHE"]?.trim();
    if (pubCache != null && pubCache.isNotEmpty) {
      dirs.add(p.join(pubCache, "bin"));
    }
    if (_isWindows) {
      final localAppData = _environment["LOCALAPPDATA"]?.trim();
      if (localAppData != null && localAppData.isNotEmpty) {
        dirs.add(p.join(localAppData, "Pub", "Cache", "bin"));
      }
    }
    final home = _home?.trim();
    if (home != null && home.isNotEmpty) {
      dirs.add(p.join(home, ".pub-cache", "bin"));
    }
    return dirs;
  }

  static bool _needsWindowsShell(String executable) =>
      !executable.toLowerCase().endsWith(".exe");

  static bool _packageConfigResolves(File configFile, String packageName) {
    if (!configFile.existsSync()) return false;
    try {
      final decoded = jsonDecode(configFile.readAsStringSync());
      if (decoded is! Map<Object?, Object?>) return false;
      final packages = decoded["packages"];
      if (packages is! List<Object?>) return false;
      return packages.any(
        (entry) =>
            entry is Map<Object?, Object?> && entry["name"] == packageName,
      );
    } on Object {
      return false;
    }
  }

  @override
  StudioExportJob start(StudioExportRequest request) {
    if (!supported) {
      return _ImmediateJob(
        StudioExportFailed(
          message: unsupportedReason ?? "Video export is unavailable here.",
        ),
      );
    }
    final workspaceDir = Directory(request.workspacePath);
    if (request.workspacePath.trim().isEmpty || !workspaceDir.existsSync()) {
      return _ImmediateJob(
        StudioExportFailed(
          message: "The talks workspace folder could not be found.",
          workingDirectory: request.workspacePath,
        ),
      );
    }
    final workspaceRoot = p.normalize(workspaceDir.absolute.path);
    final resolvedOutput = resolveOutputPath(
      request.outputPath,
      workspacePath: workspaceRoot,
    );
    final problem = validateStudioExportInput(
      outputPath: resolvedOutput,
      fps: request.fps,
      isExistingDirectory: isDirectory(resolvedOutput),
    );
    if (problem != null) {
      return _ImmediateJob(StudioExportFailed(message: problem));
    }
    if (!request.overwriteConfirmed && fileExists(resolvedOutput)) {
      return _ImmediateJob(
        StudioExportFailed(
          message: "A file already exists at ${displayPath(resolvedOutput)}.",
          requiresOverwriteConsent: true,
        ),
      );
    }
    final normalized = request.copyWith(
      workspacePath: workspaceRoot,
      outputPath: resolvedOutput,
    );
    final tempOutputPath = _siblingTempPath(resolvedOutput);
    final command = resolveCommand(
      normalized.copyWith(outputPath: tempOutputPath),
    );
    if (command.runInShell &&
        [
          command.executable,
          ...command.arguments,
        ].any(RegExp(r'[&|<>^%!"\r\n]').hasMatch)) {
      return _ImmediateJob(
        const StudioExportFailed(
          message:
              "The Windows batch launcher cannot use special shell characters in paths. "
              "Choose a simpler folder or install the native Dart executable.",
        ),
      );
    }
    final jobName = p.basenameWithoutExtension(tempOutputPath);
    command.environment["PRESENTOR_STUDIO_JOB"] = jobName;
    return _DesktopExportJob(
      request: normalized,
      tempOutputPath: tempOutputPath,
      jobFolder: Directory(
        p.join(workspaceRoot, "build", "studio_exports", jobName),
      ),
      command: command,
      startProcess: _startProcess,
      pollInterval: _pollInterval,
      displayPath: displayPath,
    );
  }

  @override
  Future<String?> pickOutputPath({required String currentPath}) async {
    final trimmed = currentPath.trim();
    final initialDir = trimmed.isEmpty
        ? null
        : Directory(p.dirname(trimmed)).existsSync()
        ? p.dirname(trimmed)
        : null;
    final name = trimmed.isEmpty ? null : p.basename(trimmed);
    final picked = await getSaveLocation(
      initialDirectory: initialDir,
      suggestedName: name != null && name.isNotEmpty ? name : null,
      acceptedTypeGroups: const [
        XTypeGroup(label: "Video", extensions: ["mp4", "mkv"]),
      ],
    );
    return picked?.path;
  }

  @override
  Future<void> revealInFileManager(String path) async {
    try {
      final file = File(path);
      final folder = file.parent.path;
      final (String executable, List<String> arguments) = _isMacOS
          ? ("open", file.existsSync() ? ["-R", file.path] : [folder])
          : _isWindows
          ? (
              "explorer",
              file.existsSync() ? ["/select,${file.path}"] : [folder],
            )
          : ("xdg-open", [folder]);
      await _runProcess(executable, arguments);
    } on ProcessException {
      return;
    } on FileSystemException {
      return;
    }
  }

  String _expandTilde(String path) {
    final home = _home;
    if (home == null || home.isEmpty) return path;
    if (path == "~") return home;
    if (path.startsWith("~/") || path.startsWith(r"~\")) {
      return p.join(home, path.substring(2));
    }
    return path;
  }

  static Future<Process> _defaultStartProcess(ResolvedExportCommand command) =>
      Process.start(
        command.executable,
        command.arguments,
        workingDirectory: command.workingDirectory,
        environment: command.environment,
        runInShell: command.runInShell,
      );
}

int _tempSerial = 0;

String _siblingTempPath(String targetPath) {
  final ext = p.extension(targetPath);
  final stamp = DateTime.now().microsecondsSinceEpoch;
  return p.join(
    p.dirname(targetPath),
    ".presentor-export-$pid-$stamp-${_tempSerial++}$ext",
  );
}

class _ImmediateJob implements StudioExportJob {
  _ImmediateJob(StudioExportEvent event)
    : _controller = StreamController<StudioExportEvent>() {
    _controller.add(event);
    unawaited(_controller.close());
  }

  final StreamController<StudioExportEvent> _controller;

  @override
  Stream<StudioExportEvent> get events => _controller.stream;

  @override
  Future<void> cancel() async {}
}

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
  StudioExportPhase _currentPhase = StudioExportPhase.preparing;
  String? _currentDetail = "Starting Presentor CLI";

  File get _tempFile => File(tempOutputPath);

  File get _mixFile =>
      File("$tempOutputPath.mix${p.extension(tempOutputPath)}");

  @override
  Stream<StudioExportEvent> get events => _events.stream;

  Future<void> _run() async {
    final startedAt = DateTime.now();
    final targetFile = File(request.outputPath);
    final requestJsonFile = File(p.join(jobFolder.path, "request.json"));

    _emit(StudioExportProgress(phase: _currentPhase, detail: _currentDetail));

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

    final stdoutBuffer = StringBuffer();
    final stderrLines = <String>[];
    final stdoutLines = <String>[];

    final stdoutDone = process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen((line) {
          stdoutBuffer.writeln(line);
          _recordLine(stdoutLines, line);
        })
        .asFuture<void>();

    final stderrDone = process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen((line) => _recordLine(stderrLines, line))
        .asFuture<void>();

    _poller = Timer.periodic(pollInterval, (_) {
      if (_finished || _cancelled) return;
      _pollMilestones(startedAt: startedAt, requestJsonFile: requestJsonFile);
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
          details: stdoutBuffer.toString().trim(),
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
          details: stdoutBuffer.toString().trim(),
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
    } finally {
      _deleteIfExists(_mixFile);
    }

    final parsed = parseStudioExportReport(
      stdoutBuffer.toString(),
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

  void _pollMilestones({
    required DateTime startedAt,
    required File requestJsonFile,
  }) {
    try {
      if (_mixFile.existsSync()) {
        _updatePhase(
          StudioExportPhase.mixingAudio,
          "Combining slides and audio",
        );
        return;
      }
      final progress = File(
        p.join(requestJsonFile.parent.path, "progress.json"),
      );
      if (progress.existsSync()) {
        try {
          final data = jsonDecode(progress.readAsStringSync());
          if (data
              case {
                "output": final String path,
                "frame": final int frame,
                "total": final int total,
                "warmup": final bool warmup,
              }
              when path == tempOutputPath &&
                  total > 0 &&
                  frame >= 0 &&
                  frame <= total) {
            if (warmup) {
              _updatePhase(
                StudioExportPhase.preparing,
                "Advancing to the selection",
              );
            } else {
              _updatePhase(
                StudioExportPhase.rendering,
                "$frame of $total frames",
                fraction: frame / total,
              );
            }
            return;
          }
        } on FormatException {
          return;
        }
      }
      if (_tempFile.existsSync()) {
        final size = _tempFile.lengthSync();
        final detail = size > 0
            ? "${formatExportBytes(size)} written"
            : "Encoding with ffmpeg";
        _updatePhase(StudioExportPhase.rendering, detail);
        return;
      }
      if (requestJsonFile.existsSync() &&
          requestJsonFile.lastModifiedSync().isAfter(
            startedAt.subtract(1.seconds),
          )) {
        _updatePhase(
          StudioExportPhase.preparing,
          "Running headless Flutter renderer",
        );
      }
    } on FileSystemException {
      return;
    }
  }

  void _updatePhase(
    StudioExportPhase phase,
    String? detail, {
    double? fraction,
  }) {
    if (_currentPhase == phase && _currentDetail == detail) return;
    _currentPhase = phase;
    _currentDetail = detail;
    _emit(
      StudioExportProgress(phase: phase, detail: detail, fraction: fraction),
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
      "progress.json",
      "report.json",
      "report.txt",
    ]) {
      _deleteIfExists(File(p.join(jobFolder.path, name)));
    }
    try {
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
    _deleteIfExists(_mixFile);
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

  final tracked = <int>{...await _descendantPids(rootPid)};
  for (final childPid in tracked.toList().reversed) {
    Process.killPid(childPid);
  }
  for (final childPid in (await _descendantPids(rootPid)).reversed) {
    if (tracked.add(childPid)) Process.killPid(childPid);
  }
  Process.killPid(rootPid);

  final exited = await process.exitCode
      .then((_) => true)
      .timeout(1.seconds, onTimeout: () => false);

  tracked.addAll(await _descendantPids(rootPid));
  for (final childPid in tracked.toList().reversed) {
    Process.killPid(childPid, ProcessSignal.sigkill);
  }
  if (!exited) {
    Process.killPid(rootPid, ProcessSignal.sigkill);
    await process.exitCode.timeout(2.seconds, onTimeout: () => -1);
  }
}

Future<List<int>> _descendantPids(int rootPid) async {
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
  final seen = <int>{rootPid};
  final queue = <int>[rootPid];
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

/// Parses the JSON report printed by `presentor deck film --json`, falling back
/// to the requested values when stdout contains extra lines or no JSON object.
StudioExportSucceeded parseStudioExportReport(
  String stdoutText, {
  required String fallbackOutputPath,
  required int fallbackFps,
  required StudioExportTheme fallbackTheme,
}) {
  final map = _extractJsonObject(stdoutText);
  if (map == null) {
    return StudioExportSucceeded(
      outputPath: fallbackOutputPath,
      fps: fallbackFps,
      theme: fallbackTheme,
    );
  }
  final film = map["film"] is String
      ? map["film"]! as String
      : fallbackOutputPath;
  final fps = map["fps"] is int ? map["fps"]! as int : fallbackFps;
  final themeName = map["theme"] is String ? map["theme"]! as String : null;
  final theme =
      StudioExportTheme.values
          .where((value) => value.cliValue == themeName)
          .firstOrNull ??
      fallbackTheme;
  final frames = map["frames"] is int ? map["frames"]! as int : null;
  final seconds = map["seconds"] is num
      ? (map["seconds"]! as num).toDouble()
      : null;

  int? audioClipCount;
  final audioCuts = <StudioExportAudioCut>[];
  if (map["audio"] case final Map<Object?, Object?> audio) {
    if (audio["events"] case final List<Object?> events) {
      audioClipCount = events.length;
    }
    if (audio["cut"] case final List<Object?> cuts) {
      for (final entry in cuts) {
        if (entry is! Map<Object?, Object?>) continue;
        final clip = entry["clip"];
        final key = entry["key"];
        final cutMs = entry["cutMs"];
        final where = entry["where"];
        if (clip is String &&
            key is String &&
            cutMs is num &&
            where is String) {
          audioCuts.add(
            StudioExportAudioCut(
              clipId: clip,
              key: key,
              cutMs: cutMs.round(),
              where: where,
            ),
          );
        }
      }
    }
  }
  return StudioExportSucceeded(
    outputPath: film,
    fps: fps,
    theme: theme,
    frames: frames,
    seconds: seconds,
    audioClipCount: audioClipCount,
    audioCuts: audioCuts,
  );
}

Map<String, Object?>? _extractJsonObject(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final direct = _tryDecodeMap(trimmed);
  if (direct != null) return direct;
  final start = trimmed.indexOf("{");
  final end = trimmed.lastIndexOf("}");
  if (start < 0 || end <= start) return null;
  return _tryDecodeMap(trimmed.substring(start, end + 1));
}

Map<String, Object?>? _tryDecodeMap(String text) {
  try {
    final decoded = jsonDecode(text);
    return decoded is Map<String, Object?> ? decoded : null;
  } on FormatException {
    return null;
  }
}

String _summarizeFailure(
  int exitCode,
  List<String> stderrLines,
  List<String> stdoutLines,
) {
  final meaningful = [
    for (final line in stderrLines)
      if (line.trim().isNotEmpty &&
          !line.trim().startsWith("Can't load Kernel binary:"))
        line.trim(),
  ];
  if (meaningful.isNotEmpty) {
    for (final line in meaningful) {
      if (line.contains("ffmpeg") && line.contains("PATH")) return line;
    }
    if (meaningful.first == "deck film failed:" && meaningful.length > 1) {
      for (final line in meaningful.skip(1)) {
        if (line.contains("StateError:") ||
            line.contains("FormatException:") ||
            line.contains("ffmpeg") ||
            line.contains("Error:")) {
          return line;
        }
      }
      return meaningful[1];
    }
    return meaningful.first;
  }
  for (final line in stdoutLines.reversed) {
    if (line.trim().isNotEmpty) return line.trim();
  }
  return "Presentor CLI exited with code $exitCode.";
}

String _sanitizeFileName(String name) {
  final cleaned = name
      .trim()
      .replaceAll(RegExp("[^A-Za-z0-9._-]+"), "_")
      .replaceAll(RegExp(r"^_+|_+$"), "");
  return cleaned.isEmpty ? "talk" : cleaned;
}

String _quoteIfNeeded(String value) => value.contains(" ") ? '"$value"' : value;
