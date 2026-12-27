import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;

import "studio_test_files.dart";

/// The `presentor` program, built from this package, with stand-ins for
/// `flutter`, `ffmpeg` and the parts of `dart` that need a network or a whole
/// Flutter app, each of which can be told to fail.
class CommandLine {
  CommandLine._(this._folder);

  /// Builds the program into a folder of its own.
  static Future<CommandLine> build() async {
    final folder = Directory.systemTemp.createTempSync("command_line");
    final made = await Process.run(dartExecutable, [
      ...["build", "cli", "-t", "bin/presentor.dart"],
      ...["-o", p.join(folder.path, "built")],
    ]);
    if (made.exitCode != 0) throw StateError("${made.stdout}${made.stderr}");
    for (final (name, script) in [
      ("flutter", _flutter),
      ("dart", _dart),
      ("ffmpeg", _start),
    ]) {
      final file = File(p.join(folder.path, "sdk", name))
        ..createSync(recursive: true)
        ..writeAsStringSync(script);
      Process.runSync("chmod", ["+x", file.path]);
    }
    return CommandLine._(folder);
  }

  final Directory _folder;

  /// Removes what [build] made.
  void dispose() => _folder.deleteSync(recursive: true);

  /// The arguments of every call of the stand-ins, one call per line, such as
  /// `flutter pub get`.
  List<String> get calls {
    final file = File(p.join(_folder.path, "calls"));
    return file.existsSync() ? file.readAsLinesSync() : const [];
  }

  /// Forgets the earlier [calls].
  void forgetCalls() {
    final file = File(p.join(_folder.path, "calls"));
    if (file.existsSync()) file.deleteSync();
  }

  /// Runs `presentor` with [arguments] in [folder].
  ///
  /// The stand-in call that starts with [failing] fails, saying [says].
  /// [resolves] is the version of Presentor a `pub get` finds. A headless run
  /// makes a picture called [picture], after waiting for [seconds], and
  /// reports [problems] when it is given a number of them. Without
  /// [flutter] there is no Flutter on the path.
  Future<ProcessResult> run(
    List<String> arguments, {
    required String folder,
    String failing = "nothing",
    String says = "It broke.",
    String resolves = "0.0.0",
    String picture = "slide_01",
    int seconds = 0,
    int? problems,
    bool flutter = true,
  }) => Process.run(
    p.join(_folder.path, "built", "bundle", "bin", "presentor"),
    arguments,
    workingDirectory: folder,
    includeParentEnvironment: false,
    environment: {
      "HOME": _folder.path,
      "PATH": [
        if (flutter) p.join(_folder.path, "sdk"),
        "/usr/local/bin",
        "/usr/bin",
        "/bin",
      ].join(":"),
      "PUB_HOSTED_URL": "http://127.0.0.1:9",
      "PRESENTOR_NO_UPDATE_CHECK": "1",
      "CALLS": p.join(_folder.path, "calls"),
      "REAL_DART": Platform.resolvedExecutable,
      "FAILING": failing,
      "SAYS": says,
      "RESOLVES": resolves,
      "PICTURE": picture,
      "SECONDS_TO_RUN": "$seconds",
      if (problems != null) "PROBLEMS": "$problems",
    },
    stdoutEncoding: utf8,
    stderrEncoding: utf8,
  );
}

const _start = r"""
#!/bin/sh
name=$(basename "$0")
echo "$name $*" >> "$CALLS"
case "$name $*" in
  "$FAILING"*) printf '%s\n' "$SAYS"; exit 1 ;;
esac
""";

const _flutter =
    _start +
    r"""
case "$1" in
  --version) echo '{"frameworkVersion": "3.50.3"}' ;;
  create)
    for last in "$@"; do :; done
    mkdir -p "$last/lib" "$last/test"
    echo "name: launcher" > "$last/pubspec.yaml"
    ;;
  pub)
    mkdir -p .dart_tool
    echo "{}" > .dart_tool/package_config.json
    printf 'packages:\n  presentor:\n    dependency: "direct main"\n    source: hosted\n    version: "%s"\n' "$RESOLVES" > pubspec.lock
    ;;
  test)
    request=$(sed -n 's/.*request: "\([^"]*\)".*/\1/p' "$2")
    out=$(dirname "$request")
    sleep "$SECONDS_TO_RUN"
    echo "picture of $PICTURE" > "$out/$PICTURE.png"
    echo "Made $out/$PICTURE.png" > "$out/report.txt"
    film=$(sed -n 's/.*"output":"\([^"]*\)".*/\1/p' "$request")
    if [ -n "$film" ]; then
      mkdir -p "$(dirname "$film")"
      echo film > "$film"
      echo words > "${film%.*}.srt"
      echo "Film $film" >> "$out/report.txt"
    fi
    found=""
    if [ -n "$PROBLEMS" ]; then
      echo "$PROBLEMS problems" >> "$out/report.txt"
      found=", \"problems\": $PROBLEMS"
    fi
    echo "{\"picture\": \"$out/$PICTURE.png\"$found}" > "$out/report.json"
    ;;
esac
""";

const _dart =
    _start +
    r"""
case "$1 $2" in
  "pub add")
    shift 2
    for package in "$@"; do
      awk -v name="${package%%:*}" '
        { print }
        /^dependencies:/ { print "  " name ": {path: ../talks/" name "}" }
      ' pubspec.yaml > pubspec.new
      mv pubspec.new pubspec.yaml
    done
    ;;
  format*) exec "$REAL_DART" "$@" ;;
esac
""";
