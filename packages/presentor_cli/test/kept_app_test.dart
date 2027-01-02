@TestOn("!windows")
library;

import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

/// Stands in for `flutter run --machine`. It notes when it starts and ends, and
/// does what the code to run says.
const _flutter = r"""
import "dart:convert";
import "dart:io";

void main(List<String> arguments) async {
  final code = File(arguments[arguments.indexOf("--target") + 1]);
  final log = File("log");
  void note(String text) => log.writeAsStringSync("$text\n", mode: FileMode.append);
  void tell(Object message) => print(jsonEncode([message]));
  note("started");
  if (code.readAsStringSync() == "has no screen") {
    print("cannot open display");
    exit(1);
  }
  tell({"event": "app.started", "params": {"appId": "one"}});
  await for (final line in stdin.transform(utf8.decoder).transform(const LineSplitter())) {
    final asked = (jsonDecode(line) as List).single as Map;
    if (asked["method"] == "app.stop") break;
    if (asked["method"] == "app.callServiceExtension") {
      note("goes on");
      tell({"id": asked["id"], "result": {}});
      File(asked["params"]["params"]["until"]).writeAsStringSync("succeeded");
      continue;
    }
    final text = code.readAsStringSync();
    final isRight = text != "is wrong";
    if (!isRight) print("main.dart:1:1: Error: wrong");
    tell({"id": asked["id"], "result": {"code": isRight ? 0 : 1}});
    if (text.startsWith("writes ")) File(text.substring(7)).writeAsStringSync("succeeded");
    if (text == "waits") note("waits");
  }
  note("ended");
  exit(0);
}
""";

void main() {
  late Directory folder;
  late String path;
  var runs = 0;

  final program = p.join(
    Directory.systemTemp.path,
    "keeping_command_$pid.dill",
  );
  final flutter = p.join(Directory.systemTemp.path, "kept_flutter_$pid");

  Future<void> compile(String from, String to) async {
    final made = await Process.run(Platform.resolvedExecutable, [
      ...["compile", "kernel", "-o", to, from],
    ]);
    expect(made.exitCode, 0, reason: "It should compile: ${made.stderr}");
  }

  setUpAll(() async {
    final source = File("$flutter.dart")..writeAsStringSync(_flutter);
    await [
      compile(p.join("test", "keeping_command.dart"), program),
      compile(source.path, "$flutter.dill"),
    ].wait;
  });
  tearDownAll(() {
    for (final file in [program, "$flutter.dart", "$flutter.dill"]) {
      File(file).deleteSync();
    }
  });

  List<String> log() {
    final file = File(p.join(folder.path, "log"));
    return file.existsSync() ? file.readAsLinesSync() : const [];
  }

  Future<void> logs(Object matcher, String reason) async {
    final waited = Stopwatch()..start();
    while (waited.elapsed < 20.seconds &&
        !wrapMatcher(matcher).matches(log(), {})) {
      await Future<void>.delayed(50.ms);
    }
    expect(log(), matcher, reason: reason);
  }

  Future<Process> start(List<String> arguments) => Process.start(
    Platform.resolvedExecutable,
    [program, ...arguments],
    environment: {"PATH": "$path:${Platform.environment["PATH"]}"},
  );

  Future<String> saidBy(Process process) async =>
      (await process.stdout.transform(utf8.decoder).join()).trim();

  Future<Process> started(String code, {String? until, String version = ""}) =>
      start([
        "run",
        jsonEncode({
          "place": p.join(folder.path, "place"),
          "launcher": folder.path,
          ...{"program": "app", "assets": "assets", "name": "launcher"},
        }),
        code,
        until ?? p.join(folder.path, "never"),
        version,
      ]);

  Future<String> run([String? code, String version = ""]) async {
    final until = p.join(folder.path, "until${runs++}");
    final process = await started(
      code ?? "writes $until",
      until: until,
      version: version,
    );
    return saidBy(process);
  }

  Future<String> close() async =>
      saidBy(await start(["close", p.join(folder.path, "place")]));

  setUp(() {
    folder = Directory.systemTemp.createTempSync("kept_app");
    Directory(p.join(folder.path, "place")).createSync();
    path = p.join(folder.path, "bin");
    final fake = File(p.join(path, "flutter"))
      ..createSync(recursive: true)
      ..writeAsStringSync(
        '#!/bin/sh\nexec "${Platform.resolvedExecutable}" '
        '"$flutter.dill" "\$@"\n',
      );
    Process.runSync("chmod", ["+x", fake.path]);
  });
  tearDown(() async {
    await close();
    folder.deleteSync(recursive: true);
  });

  test("the next run has the app that the last one left", () async {
    expect(await run(), startsWith("true"), reason: "The first should draw");
    expect(await run(), startsWith("true"), reason: "So should the second");
    expect(log(), ["started"], reason: "One app should have drawn both");
  });

  test("the app loads its code again only when that changed", () async {
    for (final version in ["one", "one", "two"]) {
      expect(
        await run(null, version),
        startsWith("true"),
        reason: "Every run should draw",
      );
    }
    expect(log(), ["started", "goes on"], reason: "Only the second had it");
    expect(
      await run("is wrong", "three"),
      startsWith("false"),
      reason: "Wrong code should not draw",
    );
    expect(
      await run(null, "two"),
      startsWith("true"),
      reason: "The code is right again",
    );
    expect(log(), [
      "started",
      "goes on",
    ], reason: "An app with wrong code should never go on with it");
  });

  test("runs at once each have an app", () async {
    final waiting = await started("waits");
    addTearDown(waiting.kill);
    await logs(contains("waits"), "Setup: the first should be drawing");
    expect(await run(), startsWith("true"), reason: "It should not wait");
    expect(
      log().where((line) => line == "started"),
      hasLength(2),
      reason: "The second should have an app of its own",
    );
    expect(await close(), "1", reason: "The one that draws should stay");
  });

  test("an app ends when it is told to", () async {
    await run();
    expect(await close(), "0", reason: "None should be left");
    expect(log().last, "ended", reason: "It should have ended by then");
  });

  test("an app ends with the command that is stopped halfway", () async {
    final waiting = await started("waits");
    await logs(contains("waits"), "Setup: it should be drawing");
    waiting.kill(ProcessSignal.sigkill);
    await logs(contains("ended"), "Nobody waits for what it draws");
  });

  test("an app ends when its folder is removed", () async {
    await run();
    Directory(p.join(folder.path, "place", "open")).deleteSync(recursive: true);
    await logs(contains("ended"), "A cleaned build should leave nothing");
  });

  test("code that does not compile fails, and leaves the app", () async {
    expect(
      await run("is wrong"),
      allOf(startsWith("false"), contains("Error: wrong")),
      reason: "It should say what is wrong",
    );
    expect(await run(), startsWith("true"), reason: "The next should draw");
    expect(log(), ["started"], reason: "It should be the same app");
  });

  test("an app that does not start is no card", () async {
    expect(
      await run("has no screen"),
      allOf(startsWith("no card"), contains("start.log")),
      reason: "It should say where to read more",
    );
    expect(
      File(p.join(folder.path, "start.log")).readAsStringSync(),
      contains("cannot open display"),
      reason: "The log should have what Flutter said",
    );
  });
}
