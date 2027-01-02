import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/presentor_cli.dart";
import "package:presentor_cli/src/check/studio_findings.dart";
import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/studio/studio_folder.dart";

/// Overwrites the second page of the SQLite file at [path] with noise,
/// keeping its header and length, as a save stopped halfway can.
void damageStudioFile(String path) {
  final file = File(path).openSync(mode: FileMode.append);
  try {
    final header = (file..setPositionSync(16)).readSync(2);
    final pageSize = header[0] << 8 | header[1];
    file
      ..setPositionSync(pageSize)
      ..writeFromSync(List.filled(pageSize, 0xA5));
  } finally {
    file.closeSync();
  }
}

/// What `presentor check` says of the settings and sounds of a talk.
extension StudioFindingsOf on TalksFolder {
  /// The findings on [talk] when a play of it gives [timeline].
  List<CheckFinding> studioFindings(Talk talk, Map<String, Object?> timeline) =>
      StudioFolder(
        this,
        (_) => throw StateError("a check has its play already"),
      ).findingsIn(talk, timeline);
}

/// The `dart` that runs `bin/presentor.dart` from a test: the running one
/// under `dart test`, and the one on the path under `flutter test`, whose
/// own executable is the Flutter test runner.
String get dartExecutable {
  final running = Platform.resolvedExecutable;
  final name = running.split(Platform.pathSeparator).last;
  return name == "dart" || name == "dart.exe" ? running : "dart";
}

/// A POSIX shell: the one git brings along on Windows, which has none.
final posixShell = () {
  if (!Platform.isWindows) return "/bin/sh";
  final git = Process.runSync("git", ["--exec-path"]).stdout as String;
  return p.join(p.dirname(p.dirname(p.dirname(git.trim()))), "bin", "sh.exe");
}();

/// The words a POSIX shell splits [command] into, without running it.
List<String> shellWords(String command) {
  final result = Process.runSync(posixShell, [
    "-c",
    "set -- $command; for a; do printf '%s\\0' \"\$a\"; done",
  ]);
  return (result.stdout as String).split("\u0000")..removeLast();
}

/// How git config names a file.
extension GitPath on String {
  /// This path as git's shell reads it, also on Windows.
  String get forGit => "'${replaceAll(r"\", "/")}'";
}

/// Puts [program] in [folder] as the `presentor` that `dart install` puts on
/// the path, a batch file on Windows and a script elsewhere, and returns the environment that has it on the path.
Map<String, String> installPresentor(Directory folder, String program) {
  final bin = Directory(p.join(folder.path, "pub_bin"))..createSync();
  if (Platform.isWindows) {
    File(
      p.join(bin.path, "presentor.bat"),
    ).writeAsStringSync('@echo off\r\n"$program.exe" %*\r\n');
  } else {
    final script = File(p.join(bin.path, "presentor"))
      ..writeAsStringSync('#!/bin/sh\nexec "$program" "\$@"\n');
    Process.runSync("chmod", ["+x", script.path]);
  }
  final path = Platform.environment["PATH"] ?? "";
  final separator = Platform.isWindows ? ";" : ":";
  return {"PATH": "${bin.path}$separator$path"};
}

/// Builds the command line into [folder] and installs it there, for a git that
/// runs its merge driver; returns the environment that finds it.
Map<String, String> buildPresentor(Directory folder) =>
    installPresentor(folder, buildProgram("bin/presentor.dart", into: folder));

/// Builds the program [source] of this package in a folder of its own [into]
/// that one, and returns its path.
String buildProgram(String source, {required Directory into}) {
  final name = p.basenameWithoutExtension(source);
  final built = p.join(into.path, name);
  final compiled = Process.runSync(dartExecutable, [
    ...["build", "cli", "-t", source, "-o", built],
  ]);
  if (compiled.exitCode != 0) throw StateError("${compiled.stderr}");
  return p.join(built, "bundle", "bin", name);
}

/// The exit code of the last command run with [CommandRun.coded] that failed
/// after saying why, or 0. The `exitCode` of dart:io is no use to a test: it
/// belongs to the whole process, in which other test files run too.
int failedWith = 0;

/// Runs a command of the command line in the process of the test.
extension CommandRun on Future<void> Function() {
  /// Runs this command and keeps its exit code in [failedWith].
  Future<void> coded() async {
    try {
      await this();
    } on CommandException catch (error) {
      if (error.message.isNotEmpty) rethrow;
      failedWith = error.code;
    }
  }
}

/// Writes in the pubspec of a talk.
extension TalkPubspec on Talk {
  /// Lists [names] under `presentor: sounds:`.
  void listSounds(List<String> names) {
    final pubspec = File(p.join(package.path, "pubspec.yaml"));
    pubspec.writeAsStringSync(
      pubspec.readAsStringSync().replaceFirst(
        "\npresentor:\n",
        "\npresentor:\n  sounds: [${names.join(", ")}]\n",
      ),
    );
  }
}

/// A standard output or error that keeps what is written to it in [lines].
class CapturedStdout implements Stdout {
  /// Adds what is written to [lines].
  CapturedStdout(this.lines);

  /// What was written, one piece per write.
  final List<String> lines;

  @override
  void write(Object? object) => lines.add("$object");

  @override
  void writeln([Object? object = ""]) => lines.add("$object\n");

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
