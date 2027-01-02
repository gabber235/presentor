@TestOn("!windows")
library;

import "dart:async";
import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/deck/hidden_app.dart";
import "package:presentor_cli/src/deck/kept_app.dart";
import "package:presentor_cli/src/deck/kept_home.dart";
import "package:presentor_cli/src/deck/open_app.dart";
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
  if (code.readAsStringSync() == "never compiled") {
    print("main.dart:1:1: Error: wrong");
    exit(1);
  }
  tell({"event": "app.started", "params": {"appId": "one"}});
  await for (final line in stdin.transform(utf8.decoder).transform(const LineSplitter())) {
    final asked = (jsonDecode(line) as List).single as Map;
    if (asked["method"] == "app.stop") break;
    final text = code.readAsStringSync();
    final isRight = text != "is wrong";
    if (!isRight) print("main.dart:1:1: Error: wrong");
    tell({"id": asked["id"], "result": {"code": isRight ? 0 : 1}});
    if (text.startsWith("writes ")) File(text.substring(7)).writeAsStringSync("succeeded");
    if (text.startsWith("breaks ")) File(text.substring(7)).writeAsBytesSync([0xff]);
    if (text == "waits") note("waits");
    if (text == "crashes") exit(1);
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

  Map<String, String> app() => {
    "place": p.join(folder.path, "place"),
    "launcher": folder.path,
    ...{"program": "app", "assets": "assets", "name": "launcher"},
  };

  List<KeptHome> homes() =>
      KeptHome.allIn(Directory(p.join(folder.path, "place")));

  Future<Process> started(
    String code, {
    String? until,
    Map<String, String> sources = const {},
  }) => start([
    "run",
    jsonEncode(app()),
    code,
    until ?? p.join(folder.path, "never"),
    jsonEncode(sources),
  ]);

  /// Runs [code], in which `UNTIL` is the file that says how the run ended.
  Future<String> run([
    String code = "writes UNTIL",
    Map<String, String> sources = const {},
  ]) async {
    final until = p.join(folder.path, "until${runs++}");
    final process = await started(
      code.replaceFirst("UNTIL", until),
      until: until,
      sources: sources,
    );
    return saidBy(process).timeout(
      30.seconds,
      onTimeout: () {
        process.kill();
        return "still waits";
      },
    );
  }

  KeptHome home() =>
      KeptHome.allIn(Directory(p.join(folder.path, "place"))).single;

  /// What the keeper of [home] answers to [question] of a stranger or a command,
  /// or null when it hangs up.
  Future<Object?> answerOf(KeptHome home, Object question) async {
    final line = await Socket.connect("127.0.0.1", home.door!.port);
    addTearDown(line.destroy);
    line.writeln(jsonEncode(question));
    final lines = utf8.decoder.bind(line).transform(const LineSplitter());
    final answers = StreamIterator(lines);
    return await answers.moveNext() ? jsonDecode(answers.current) : null;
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
        '"$flutter.dill" "\$@" ${p.join(folder.path, "log")}\n',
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

  test(
    "the app reads a file again that an older one took the place of",
    () async {
      final slide = File(p.join(folder.path, "slide.dart"));
      Future<String> runWith(String text, DateTime at) {
        slide
          ..writeAsStringSync(text)
          ..setLastModifiedSync(at);
        return run("writes UNTIL", {slide.path: text});
      }

      final before = DateTime.now().subtract(1.hours);
      await runWith("one", before);
      await runWith("one", before);
      expect(log(), ["started"], reason: "The file was the same");
      await runWith("two", DateTime.now().add(1.minutes));
      expect(log(), ["started"], reason: "Flutter sees a file that is newer");
      expect(
        await runWith("one", before),
        startsWith("true"),
        reason: "It should draw",
      );
      expect(log(), [
        "started",
        "ended",
        "started",
      ], reason: "Flutter does not see it, so it should read all code again");
    },
  );

  test(
    "an app that finds other programs than the command is not used",
    () async {
      await run();
      path = "$path:${p.join(folder.path, "new tools")}";
      expect(await run(), startsWith("true"), reason: "It should draw");
      expect(
        log(),
        ["started", "ended", "started"],
        reason: "The app that is open would not find what was installed since",
      );
    },
  );

  test("a run ends when the app says nothing that can be read", () async {
    expect(
      await run("breaks UNTIL"),
      allOf(startsWith("false"), contains("Error: ")),
      reason: "It should say that it failed, and not wait for ever",
    );
    expect(await run(), startsWith("true"), reason: "The next should draw");
  });

  test("a run with an app that crashes says so", () async {
    await run();
    expect(
      await run("crashes"),
      startsWith("false"),
      reason: "It should not wait for an app that is gone",
    );
    expect(await run(), startsWith("true"), reason: "The next should draw");
  });

  test("an app that ended while nobody had it is not in the way", () async {
    await run();
    final apps = await Process.run("pkill", ["-f", p.join(folder.path, "log")]);
    expect(apps.exitCode, 0, reason: "Setup: the app should be stopped");
    final waited = Stopwatch()..start();
    while (homes().isNotEmpty && waited.elapsed < 20.seconds) {
      await Future<void>.delayed(50.ms);
    }
    expect(homes(), isEmpty, reason: "Nothing should be kept without its app");
    expect(await run(), startsWith("true"), reason: "It should have a new one");
  });

  test("a new app is for the command that made it", () async {
    final made = KeptHome.make(
      BuiltApp.fromJson(app()),
      code: "waits",
      patience: 1.minutes,
    );
    await start(["deck", KeptApp.command, made.folder.path]);
    await logs(contains("started"), "Setup: it should be open");
    expect(await run(), startsWith("true"), reason: "Another should draw");
    expect(
      log().where((line) => line == "started"),
      hasLength(2),
      reason: "It should have an app of its own",
    );
    expect(await close(), "1", reason: "The first should still be promised");
    final (:key, :sign) = made.keys;
    expect(await answerOf(made, {"key": key, "isMaker": true}), {
      "sign": sign,
      "isFree": true,
    }, reason: "The one that made it should have it, however late");
  });

  test("an app that is about to take its lock has not ended", () {
    final made = KeptHome.make(
      BuiltApp.fromJson(app()),
      code: "waits",
      patience: 1.minutes,
    );
    addTearDown(made.remove);
    final lock = File(p.join(made.folder.path, "lock"))..createSync();
    expect(made.isLeft, isFalse, reason: "Its keeper has only just come");
    made.openAt(1);
    expect(lock.existsSync(), isTrue, reason: "Setup: the lock should be free");
    expect(
      made.isLeft,
      isTrue,
      reason: "An open door without a keeper is left",
    );
  });

  test("who does not have the key cannot use, hold or end an app", () async {
    await run();
    final place = home();
    for (final question in [
      {"do": "close"},
      {"key": "a guess", "isMaker": false},
      "x" * 5000,
    ]) {
      expect(
        await answerOf(place, question),
        isNull,
        reason: "A stranger should hear nothing",
      );
    }
    final silent = await Socket.connect("127.0.0.1", place.door!.port);
    addTearDown(silent.destroy);
    expect(await run(), startsWith("true"), reason: "The owner should draw");
    expect(log(), ["started"], reason: "It should be the same app");
  });

  test("only its owner can read the key of an app", () async {
    await run();
    final said = jsonDecode(
      File(p.join(home().folder.path, "app.json")).readAsStringSync(),
    );
    final private = Directory((said as Map)["private"]! as String);
    expect(
      private.statSync().modeString(),
      "rwx------",
      reason: "No other account should get into the folder",
    );
    await close();
    expect(private.existsSync(), isFalse, reason: "It should leave nothing");
  });

  test("an app ends with its keeper", () async {
    await run();
    final killed = await Process.run("pkill", [
      ...["-9", "-f", "deck ${KeptApp.command} ${home().folder.path}"],
    ]);
    expect(killed.exitCode, 0, reason: "Setup: the keeper should be stopped");
    await logs(contains("ended"), "Nobody can reach it any more");
    expect(await run(), startsWith("true"), reason: "The next should draw");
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

  test("code that is wrong from the start says what is wrong", () async {
    expect(
      await run("never compiled"),
      allOf(startsWith("false"), contains("Error: wrong")),
      reason: "Flutter does not start an app for it, but the card is there",
    );
    expect(log(), ["started"], reason: "Trying again would not help");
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

  test("an app that does not answer is made to end", () async {
    final app = OpenApp(
      await Process.start("sh", [
        "-c",
        "trap '' TERM; while :; do sleep 1; done",
      ]),
      patience: 200.ms,
    );
    expect(await app.started, isFalse, reason: "It never said that it started");
    expect(app.said, contains("did not answer"), reason: "It should say why");
    await app.close().timeout(20.seconds);
  });
}
