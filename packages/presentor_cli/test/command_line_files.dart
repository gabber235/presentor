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
      ("ffmpeg", _standIn),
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
  /// makes a picture called [picture], after filling the build folder of its
  /// package for [secondsToStart] and then waiting for [seconds]. Without
  /// [flutter] there is no Flutter on the path. With [studioJob], Studio
  /// started it to make the film of that name.
  Future<ProcessResult> run(
    List<String> arguments, {
    required String folder,
    String failing = "nothing",
    String says = "It broke.",
    String resolves = "0.0.0",
    String picture = "slide_01",
    int seconds = 0,
    double secondsToStart = 0,
    bool flutter = true,
    String? studioJob,
  }) => _start(
    p.join(_folder.path, "built", "bundle", "bin", "presentor"),
    arguments,
    folder: folder,
    failing: failing,
    says: says,
    resolves: resolves,
    picture: picture,
    seconds: seconds,
    secondsToStart: secondsToStart,
    flutter: flutter,
    studioJob: studioJob,
  );

  /// Has a shell in [folder] run [command], which can call `presentor`. A
  /// headless run reports [report].
  Future<ProcessResult> paste(
    String command, {
    required String folder,
    Map<String, Object?>? report,
  }) => _start("/bin/sh", ["-c", command], folder: folder, report: report);

  Future<ProcessResult> _start(
    String program,
    List<String> arguments, {
    required String folder,
    String failing = "nothing",
    String says = "It broke.",
    String resolves = "0.0.0",
    String picture = "slide_01",
    int seconds = 0,
    double secondsToStart = 0,
    bool flutter = true,
    String? studioJob,
    Map<String, Object?>? report,
  }) => Process.run(
    program,
    arguments,
    workingDirectory: folder,
    includeParentEnvironment: false,
    environment: {
      "HOME": _folder.path,
      "PATH": [
        if (flutter) p.join(_folder.path, "sdk"),
        p.join(_folder.path, "built", "bundle", "bin"),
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
      "SECONDS_TO_START": "$secondsToStart",
      "PRESENTOR_STUDIO_JOB": ?studioJob,
      "REPORT": report == null ? "" : jsonEncode(report),
    },
    stdoutEncoding: utf8,
    stderrEncoding: utf8,
  );
}

const _standIn = r"""
#!/bin/sh
name=$(basename "$0")
echo "$name $*" >> "$CALLS"
case "$name $*" in
  "$FAILING"*) printf '%s\n' "$SAYS"; exit 1 ;;
esac
""";

const _flutter =
    _standIn +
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
    mkdir -p build
    mkdir build/filling || echo "flutter fills the same folder twice" >> "$CALLS"
    sleep "$SECONDS_TO_START"
    rmdir build/filling
    touch "$(sed -n 's/^ *start.File("\([^"]*\)").*/\1/p' "$2")"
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
    cat > "$out/report.json" <<END
{
  "picture": "$out/$PICTURE.png",
  "names": ["MySlide/title"],
  "places": {"MySlide/title": "1/1 MySlide/title"},
  "stages": [{
    "name": "MySlide/title", "place": "1/1 MySlide/title", "slide": 1,
    "why": "never looked at before", "isDifferent": true,
    "seen": {
      "stamp": {}, "at": "2026-01-02T03:04:05", "looks": {}, "pictures": {},
      "findings": []
    }
  }],
  "words": [], "sheets": [], "motion": {"findings": []},
  "timeline": {"unreached": {}, "namedSounds": []}
}
END
    if [ -n "$REPORT" ]; then printf '%s' "$REPORT" > "$out/report.json"; fi
    ;;
esac
""";

const _dart =
    _standIn +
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
