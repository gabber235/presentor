/// Makes a talks folder, checks its talk and draws a small slide with 3D there
/// with `presentor`, as an agent does on this computer, and the same slide in
/// its talk. It says what is wrong: a new talk with a problem, a picture that is
/// empty or differs the second time, one that stays the same after a change or
/// is still drawn when its code is gone, a second build or a second app, a slide
/// that fails and is waited for, a film without sound that can be heard, an app
/// that shows a window or comes to the front, or one that stays when it has to
/// end.
///
///     dart run tool/check_deck_3d.dart <folder for the pictures> [card]
///
/// It makes the talks folder in `my talks` below that folder when it is not
/// there. With `card` it also fails when it was drawn without an app, which is
/// the only way to a graphics card. Whether the system has one to give to the app
/// it cannot tell: the Windows computers of CI have none.
library;

import "dart:async";
import "dart:convert";
import "dart:io";

const _slide = """
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_3d/presentor_3d.dart";

final _room = Space(
  "room",
  camera: const Shot.at(960, 540, height: 1100, tilt: 40),
  light: const Light(turn: -30),
);
final _floor = Solid(
  "floor",
  const Spot(960, 540),
  (_) => const Shape.box(1500, 900, 40, surface: Surface(Color(0xffd9d2c5))),
  space: _room,
);
final _box = Solid(
  "box",
  const Spot(960, 540, z: 200),
  (_) => const Shape.box(400, 300, 240, surface: Surface(Color(0xff3b82f6))),
  space: _room,
);

class Box extends Slide {
  const Box();

  @override
  String get id => "box";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("turns", (ref) sync* {
      yield [
        _room.fadeIn(duration: 0.ms),
        _floor.fadeIn(duration: 0.ms),
        _box.fadeIn(duration: 0.ms),
      ].all();
      yield ref.beat(
        "turn",
        900.ms,
        (time) => _box.to(const Spot(960, 540, z: 200, turn: 50), time),
        sounds: const [SoundKind("pop")],
      );
    });
  }
}

""";

const _sketch =
    """
import "part.dart";
$_slide
const sketch = isThere ? Box() : null;
""";

/// A slide that fails as soon as it is made.
const _wrong =
    """
$_slide
final sketch = [throw StateError("There is no slide today")];
""";

Future<void> main(List<String> arguments) async {
  final root = Directory.current.path;
  final out = Directory("$root/${arguments.first}")
    ..createSync(recursive: true);
  final talks = await _talksIn(out, root);
  final sketch = File("${out.path}/sketch.dart")..writeAsStringSync(_sketch);
  final part = File("${out.path}/part.dart")
    ..writeAsStringSync("const isThere = true;");
  final wrong = File("${out.path}/wrong.dart")..writeAsStringSync(_wrong);
  final box = File("${talks.path}/talks/relay/lib/box.dart")
    ..writeAsStringSync(_slide);
  final watch = _Watch()..start();
  final problems = <String>[];

  Future<String> run(List<String> asked) async {
    final result = await _presentor(root, asked, talks);
    final said = "${result.stdout}${result.stderr}";
    stdout.writeln("presentor ${asked.join(" ")}\n$said");
    if (result.exitCode != 0) problems.add("presentor ${asked.first} failed");
    final isSlow = said.contains("without the graphics");
    if (isSlow && arguments.contains("card")) {
      problems.add("presentor ${asked.first} did not use the graphics card");
    }
    return said;
  }

  Future<List<int>> picture(
    String name,
    List<String> asked, {
    required String of,
  }) async {
    final said = await run(["shoot", ...asked]);
    if (name != "first" && said.contains("Building the app")) {
      problems.add("The $name picture built the app again.");
    }
    final made = Directory("${talks.path}/build/shoot/$of");
    if (!made.existsSync()) return const [];
    final file = made
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith(".png"))
        .firstOrNull;
    if (file == null) return const [];
    return (await file.copy("${out.path}/$name.png")).readAsBytes();
  }

  await run(["check", "relay"]);
  final again = await run(["check", "relay"]);
  if (!again.contains("Nothing changed")) {
    problems.add("The second check did not see that nothing changed.");
  }

  const talk = ["relay", "box", "--at", "0.5s"];
  final ofSketch = [sketch.path, "--at", "0.5s"];
  for (final (of, asked, names) in [
    ("sketch", ofSketch, ("first", "second")),
    ("relay", talk, ("third", "fourth")),
  ]) {
    final one = await picture(names.$1, asked, of: of);
    final open = _openIn(talks);
    final other = await picture(names.$2, asked, of: of);
    if (one.length < 20000) problems.add("The ${names.$1} picture is empty.");
    if (base64.encode(one) != base64.encode(other)) {
      problems.add(
        "The ${names.$2} picture is not the same as the one before.",
      );
    }
    final isSame = open.length == 1 && _openIn(talks).containsAll(open);
    if (arguments.contains("card") && !isSame) {
      problems.add("The ${names.$2} picture did not come from the open app.");
    }
  }
  final before = File("${out.path}/fourth.png").readAsBytesSync();
  box.writeAsStringSync(
    box.readAsStringSync().replaceFirst("0xff3b82f6", "0xfff97316"),
  );
  final changed = await picture("changed", talk, of: "relay");
  if (base64.encode(changed) == base64.encode(before)) {
    problems.add("A change in the slide does not show.");
  }

  final failed = await _presentor(root, ["shoot", wrong.path], talks);
  stdout.writeln("A wrong slide says: ${failed.stderr}");
  if (failed.exitCode == 0 ||
      !"${failed.stderr}".contains("There is no slide today")) {
    problems.add("A slide that fails does not say why.");
  }

  final film = "${out.path}/film.mp4";
  await run(["film", sketch.path, "--output", film]);
  final probe = await Process.run("ffprobe", [
    ...["-v", "error", "-show_entries", "stream=codec_type,nb_frames"],
    ...["-of", "compact", film],
  ]);
  stdout.writeln(probe.stdout);
  for (final part in ["video", "audio"]) {
    if ("${probe.stdout}".contains(part)) continue;
    problems.add("No $part in the film.");
  }

  final heard = await Process.run("ffmpeg", [
    ...["-hide_banner", "-i", film, "-vn", "-af", "volumedetect"],
    ...["-f", "null", "-"],
  ]);
  final loudest = RegExp(
    r"max_volume: (-?[\d.]+) dB",
  ).firstMatch("${heard.stderr}")?.group(1);
  if (loudest == null || double.parse(loudest) < -60) {
    problems.add("Nothing can be heard in the film: $loudest dB.");
  }

  if (arguments.contains("card") && (await _appsOf(talks)).isEmpty) {
    problems.add("No app stays open after a film.");
  }

  part.deleteSync();
  final gone = await _presentor(root, ["shoot", ...ofSketch], talks);
  stdout.writeln("A slide without its part says: ${gone.stderr}");
  if (gone.exitCode == 0 || !"${gone.stderr}".contains("part.dart")) {
    problems.add("A slide of which a file is gone still draws.");
  }

  await run(["app", "close"]);
  final left = await _appsOf(talks);
  if (left.isNotEmpty) problems.add("The app is still there: $left");

  problems.addAll(watch.stop());
  if (problems.isEmpty) {
    stdout.writeln("All is well.");
    return;
  }
  stderr.writeln(problems.join("\n"));
  exitCode = 1;
}

/// A new talks folder below [out] that uses the Presentor at [root], with a talk
/// that needs 3D.
Future<Directory> _talksIn(Directory out, String root) async {
  final folder = Directory("${out.path}/my talks");
  if (folder.existsSync()) return folder;
  final made = await _presentor(root, [
    ...["create", folder.path, "--talk", "relay", "--framework", root],
  ], out);
  stdout.writeln("${made.stdout}${made.stderr}");
  void change(String file, String from, String to) {
    final pubspec = File("${folder.path}/$file");
    pubspec.writeAsStringSync(
      pubspec.readAsStringSync().replaceFirst(from, "$from$to"),
    );
  }

  const key = "dependency_overrides:\n";
  change("pubspec.yaml", key, """
  presentor_3d:
    path: ${jsonEncode("$root/packages/presentor_3d")}
  scene3d:
    path: ${jsonEncode("$root/third_party/scene3d")}
""");
  change(
    "talks/relay/pubspec.yaml",
    "\ndependencies:\n",
    "  presentor_3d: any\n",
  );
  change(
    "talks/relay/lib/relay.dart",
    'import "package:presentor/presentor.dart";\n',
    'import "package:relay/box.dart";\n',
  );
  change("talks/relay/lib/relay.dart", "_Goal(), _Closing()", ", const Box()");
  for (final asked in const [
    ["upgrade"],
    ["sounds", "starter"],
  ]) {
    final result = await _presentor(root, asked, folder);
    stdout.writeln("${result.stdout}${result.stderr}");
  }
  return folder;
}

/// The apps of [talks] that wait for a next run, each by the name of its home.
Set<String> _openIn(Directory talks) {
  final apps = Directory("${talks.path}/launcher/build/deck_app");
  if (!apps.existsSync()) return const {};
  return {
    for (final place in apps.listSync().whereType<Directory>())
      if (Directory("${place.path}/open") case final open
          when open.existsSync())
        for (final home in open.listSync()) home.path,
  };
}

Future<ProcessResult> _presentor(
  String root,
  List<String> arguments,
  Directory folder,
) => Process.run(Platform.resolvedExecutable, [
  ...["run", "--packages=$root/.dart_tool/package_config.json"],
  ...["$root/packages/presentor_cli/bin/presentor.dart", ...arguments],
], workingDirectory: folder.path);

/// Looks the whole time whether the app shows itself.
class _Watch {
  final _seen = <String>{};
  var _isOver = false;

  void start() => _look().catchError((Object error) {
    _seen.add("Could not look whether the app shows itself: $error");
  }).ignore();

  Set<String> stop() {
    _isOver = true;
    return _seen;
  }

  Future<void> _look() async {
    while (!_isOver) {
      if (Platform.isMacOS) await _lookOnMac();
      if (Platform.isWindows) await _lookOnWindows();
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }

  Future<void> _lookOnMac() async {
    final front = await Process.run("lsappinfo", ["front"]);
    final info = await Process.run("lsappinfo", [
      ...["info", "-only", "bundlepath", "${front.stdout}".trim()],
    ]);
    if ("${info.stdout}".contains("deck_app")) {
      _seen.add("The app came to the front.");
    }
    final all = await Process.run("lsappinfo", ["list"]);
    for (final app in "${all.stdout}".split(RegExp(r"\n(?= *\d+\) )"))) {
      if (!app.contains("deck_app")) continue;
      final type = RegExp('type="([^"]*)"').firstMatch(app)?.group(1);
      if (type != "BackgroundOnly") _seen.add("The app is a $type app.");
    }
  }

  Future<void> _lookOnWindows() async {
    final result = await Process.run("powershell", [
      "-NoProfile",
      "-Command",
      r"Get-Process | Where-Object { $_.MainWindowHandle -ne 0 } | "
          r"ForEach-Object { $_.ProcessName + ' ' + $_.MainWindowTitle }",
    ]);
    for (final line in const LineSplitter().convert("${result.stdout}")) {
      final name = line.toLowerCase();
      if (name.startsWith("launcher") ||
          name.contains("dart") ||
          name.contains("flutter")) {
        _seen.add("There is a window: $line");
      }
    }
  }
}

/// The programs that run from the folder of the hidden app of [talks].
Future<List<String>> _appsOf(Directory talks) async {
  final result = Platform.isWindows
      ? await Process.run("powershell", [
          "-NoProfile",
          "-Command",
          r"Get-Process | ForEach-Object { $_.Path }",
        ])
      : await Process.run("ps", ["-eo", "args"]);
  String plain(String path) => path.replaceAll(r"\", "/");
  final folder = plain(talks.path);
  return [
    for (final line in const LineSplitter().convert("${result.stdout}"))
      if (plain(line).contains(folder) && line.contains("deck_app")) line,
  ];
}
