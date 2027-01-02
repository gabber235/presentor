/// Makes a talks folder, checks its talk and draws a small slide with 3D there
/// with `presentor`, as an agent does on this computer, and one of its talk,
/// whose code the app keeps for the next run. It says what is wrong: a new talk
/// with a problem, a picture that is empty or differs the second time, a second
/// build, a film without sound, an app that shows a window or comes to the front,
/// or one that stays when it has to end.
///
///     dart run tool/check_deck_3d.dart <folder for the pictures> [card]
///
/// It makes the talks folder in `talks` below that folder when it is not there.
/// With `card` it also fails when the graphics card did not draw.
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

class _Box extends Slide {
  const _Box();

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

const sketch = _Box();
""";

Future<void> main(List<String> arguments) async {
  final root = Directory.current.path;
  final out = Directory("$root/${arguments.first}")
    ..createSync(recursive: true);
  final talks = await _talksIn(out, root);
  final sketch = File("${out.path}/sketch.dart")..writeAsStringSync(_slide);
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

  for (final (of, asked, names) in [
    ("sketch", [sketch.path, "--at", "0.5s"], ("first", "second")),
    ("relay", ["relay", "1"], ("third", "fourth")),
  ]) {
    final one = await picture(names.$1, asked, of: of);
    final other = await picture(names.$2, asked, of: of);
    if (one.length < 20000) problems.add("The ${names.$1} picture is empty.");
    if (base64.encode(one) != base64.encode(other)) {
      problems.add(
        "The ${names.$2} picture is not the same as the one before.",
      );
    }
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

  await run(["app", "close"]);
  final left = await _apps();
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
  final folder = Directory("${out.path}/talks");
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
  final sounds = await _presentor(root, ["sounds", "starter"], folder);
  stdout.writeln("${sounds.stdout}${sounds.stderr}");
  return folder;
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

  void start() => _look().ignore();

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

/// The programs that run from the folder of the hidden app.
Future<List<String>> _apps() async {
  final result = Platform.isWindows
      ? await Process.run("powershell", [
          "-NoProfile",
          "-Command",
          r"Get-Process | ForEach-Object { $_.Path }",
        ])
      : await Process.run("ps", ["-eo", "args"]);
  return [
    for (final line in const LineSplitter().convert("${result.stdout}"))
      if (line.contains("deck_app")) line,
  ];
}
