import "dart:async";
import "dart:convert";
import "dart:io";

import "package:file_selector/file_selector.dart";
import "package:flutter/foundation.dart";
import "package:path/path.dart" as p;
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_export_types.dart";
import "package:presentor_launcher/src/studio/take_store.dart";
import "package:presentor_launcher/src/studio/take_store_io.dart";
import "package:presentor_timing/host.dart";

part "studio_export_job_io.dart";

/// The local directory the film workers can open for this take.
String? takeExportFolder(TakeStore store, String id) =>
    store is FileTakeStore ? p.join(store.folder, id) : null;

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
      final pinned = File(p.join(devenvFlutterBin.path, "dart"));
      final dart = _dart(devenvFlutterBin, effectivePath);
      return ResolvedExportCommand(
        executable: !_isWindows && pinned.existsSync()
            ? pinned.path
            : dart.executable,
        arguments: [
          "run",
          "--packages=${localCli.packageConfig}",
          localCli.script,
          ...cliArgs,
        ],
        workingDirectory: root,
        environment: env,
        runInShell: dart.runInShell,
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

  /// The `dart` of the workspace's own Flutter, or else the one on the path.
  HostProgram _dart(Directory devenvFlutterBin, String effectivePath) =>
      HostProgram.dart(
        ProgramHost(
          operatingSystem: _operatingSystem,
          environment: {"PATH": "${devenvFlutterBin.path};$effectivePath"},
          resolvedExecutable: "",
        ),
      );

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

/// Parses the `report.json` that `presentor deck film` writes, falling back to
/// the requested values for one that is missing or does not read.
StudioExportSucceeded parseStudioExportReport(
  String report, {
  required String fallbackOutputPath,
  required int fallbackFps,
  required StudioExportTheme fallbackTheme,
}) {
  final map = _tryDecodeMap(report);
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
    if (audio["count"] case final int count) audioClipCount = count;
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
