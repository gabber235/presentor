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
/// does what the first line of the code to run says. Every file that a line
/// `uses` is noted as it is compiled: like Flutter's compiler it reads one again
/// only when that is newer than the last time. Like Flutter it leaves the app it
/// started behind when the code it starts with is wrong. The file `screen` says
/// what refuses the app: `every` screen or only the `desktop`. Like Flutter it
/// never reads a file again that has `.pub-cache` in its path.
const _flutter = r"""
import "dart:convert";
import "dart:io";

final read = <String, String>{};
var compiled = DateTime(1970);

String compile(File file) {
  final isSkipped = file.path.contains(".pub-cache") ||
      file.existsSync() && file.readAsStringSync().startsWith("is dated");
  final text = !isSkipped && file.statSync().modified.isAfter(compiled)
      ? file.readAsStringSync()
      : read[file.path] ?? file.readAsStringSync();
  return read[file.path] = text;
}

Map<String, Object?> answer(Map<String, Object?> asked) => switch (asked["method"]) {
  "getVM" => {"isolates": [{"id": "main"}]},
  "getScripts" => {"scripts": [
    {"uri": "dart:core"},
    for (final path in read.keys) {"uri": "package:x/$path"},
  ]},
  _ => {"uris": [
    for (final uri in (asked["params"] as Map)["uris"] as List)
      if ("$uri".startsWith("dart:"))
        "org-dartlang-sdk:///core.dart"
      else
        "$uri".contains("lost") ? null : "${File("$uri".substring(10)).uri}",
  ]},
};

void main(List<String> arguments) async {
  final main = File(arguments[arguments.indexOf("--target") + 1]);
  final log = File("log");
  void note(String text) => log.writeAsStringSync("$text\n", mode: FileMode.append);
  void tell(Object message) => print(jsonEncode([message]));
  note("started");
  final screen = File("screen");
  final refuses = screen.existsSync() ? screen.readAsStringSync() : "";
  if (refuses == "every" ||
      refuses == "desktop" && Platform.environment["SCREEN"] == "true") {
    print("cannot open display");
    exit(1);
  }
  bool isWrong(String line) => line == "is wrong" ||
      line.startsWith("uses ") && !File(line.substring(5)).existsSync();
  if (main.readAsLinesSync().any(isWrong)) {
    note("left an app");
    print("main.dart:1:1: Error: wrong");
    exit(1);
  }
  final service = await HttpServer.bind("127.0.0.1", 0);
  service.transform(WebSocketTransformer()).listen((line) => line.listen((asked) {
    final question = jsonDecode(asked as String) as Map<String, Object?>;
    line.add(jsonEncode({"id": question["id"], "result": answer(question)}));
  }));
  tell({"event": "app.debugPort", "params": {"wsUri": "ws://127.0.0.1:${service.port}/"}});
  tell({"event": "app.started", "params": {"appId": "one"}});
  var runs = 0;
  await for (final line in stdin.transform(utf8.decoder).transform(const LineSplitter())) {
    final asked = (jsonDecode(line) as List).single as Map;
    if (asked["method"] == "app.stop") break;
    final before = {...read};
    final now = DateTime.now();
    var isRight = true;
    var lines = const <String>[];
    try {
      lines = const LineSplitter().convert(compile(main));
      for (final line in lines) {
        if (line.startsWith("uses ")) note("has ${compile(File(line.substring(5)))}");
      }
      isRight = lines.first != "is wrong";
    } on FileSystemException {
      isRight = false;
    }
    if (isRight) {
      compiled = lines.first.startsWith("is ahead") ? now.add(const Duration(hours: 1)) : now;
    } else {
      read..clear()..addAll(before);
      print("main.dart:1:1: Error: wrong");
    }
    tell({"id": asked["id"], "result": {"code": isRight ? 0 : 1}});
    if (!isRight) continue;
    final isLost = lines.first == "never starts" || lines.first.startsWith("is lost") && runs++ > 0;
    if (isLost) continue;
    for (final line in [...lines.skip(1), lines.first]) {
      final file = File(line.substring(line.indexOf(" ") + 1));
      if (line.startsWith("starts ")) file.createSync();
      if (line.startsWith("writes ")) file.writeAsStringSync("succeeded");
      if (RegExp("^is (lost|ahead|dated) ").hasMatch(line)) {
        File(line.split(" ").last).writeAsStringSync("succeeded");
      }
      if (line.startsWith("fails ")) file.writeAsStringSync("Error: no slide today");
      if (line.startsWith("breaks ")) file.writeAsBytesSync([0xff]);
      if (line.startsWith("is slow ")) {
        final end = File(line.split(" ").last);
        Future.delayed(const Duration(seconds: 4), () => end.writeAsStringSync("succeeded"));
      }
      if (line == "waits" || line.startsWith("runs ")) note(line);
      if (line == "crashes") exit(1);
    }
    runs++;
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

  /// Starts a run that does [what], in which `END` is the file that says how it
  /// ended, with code that takes in the file [uses].
  Future<Process> started(String what, {File? uses}) {
    final run = p.join(folder.path, "run${runs++}");
    final end = "$run.ended";
    final code = [
      what.replaceFirst("END", end),
      "starts $run.started",
      if (uses != null) "uses ${uses.path}",
    ].join("\n");
    return start([
      "run",
      jsonEncode(app()),
      ...[code, "$run.started", end],
    ]);
  }

  /// What came of a run that does [what].
  Future<String> run([String what = "writes END", File? uses]) async {
    final process = await started(what, uses: uses);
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

  Directory privateOf(KeptHome home) {
    final about = File(p.join(home.folder.path, "app.json"));
    final said = jsonDecode(about.readAsStringSync()) as Map<String, Object?>;
    return Directory(said["private"]! as String);
  }

  Future<String> close([String place = "place"]) async =>
      saidBy(await start(["close", p.join(folder.path, place)]));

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

  group("old code does not go on when a file", () {
    late File file;
    setUp(
      () =>
          file = File(p.join(folder.path, "part.dart"))
            ..writeAsStringSync("new"),
    );

    test("made place for an older one", () async {
      await run("writes END", file);
      file
        ..writeAsStringSync("old")
        ..setLastModifiedSync(DateTime(2020));
      expect(
        await run("writes END", file),
        startsWith("true"),
        reason: "It should draw",
      );
      expect(log(), [
        "started",
        "has new",
        "ended",
        "started",
        "has old",
      ], reason: "What is there now should run");
    });

    test("is gone", () async {
      await run("writes END", file);
      file.deleteSync();
      expect(
        await run("writes END", file),
        allOf(startsWith("false"), contains("Error: wrong")),
        reason: "Code that takes in a file that is not there is wrong",
      );
      expect(log(), [
        "started",
        "has new",
        "ended",
        "started",
      ], reason: "No app should be left behind");
    });
  });

  test("a local file that Flutter takes for a downloaded one", () async {
    final file = File(p.join(folder.path, ".pub-cache-work", "part.dart"))
      ..createSync(recursive: true);
    for (final text in ["new", "newer"]) {
      file.writeAsStringSync(text);
      await run("writes END", file);
    }
    expect(log(), [
      "started",
      "has new",
      "ended",
      "started",
      "has newer",
    ], reason: "A new Flutter should read what the last one never looks at");
    file.deleteSync();
    expect(
      await run("writes END", file),
      allOf(startsWith("false"), contains("Error: wrong")),
      reason: "It should not go on with code that is gone",
    );
  });

  test("a file that the app does not place is never taken for known", () async {
    final file = File(p.join(folder.path, "lost.dart"))
      ..writeAsStringSync("new");
    await run("writes END", file);
    file.deleteSync();
    expect(
      await run("writes END", file),
      allOf(startsWith("false"), contains("Error: wrong")),
      reason: "Nobody can tell whether the app still has all of its code",
    );
  });

  test("a package that pub downloaded needs no new app", () async {
    final cache = Directory(p.join(folder.path, ".pub-cache"));
    File(p.join(folder.path, ".dart_tool", "package_config.json"))
      ..createSync(recursive: true)
      ..writeAsStringSync(jsonEncode({"pubCache": "${cache.uri}"}));
    final file = File(p.join(cache.path, "hosted", "part.dart"))
      ..createSync(recursive: true)
      ..writeAsStringSync("it");
    for (var time = 0; time < 2; time++) {
      expect(
        await run("writes END", file),
        startsWith("true"),
        reason: "It should draw",
      );
    }
    expect(
      log().where((line) => line == "started"),
      hasLength(1),
      reason: "Nothing changes what is in the cache",
    );
  });

  test("the code of the last run does not run again for a new one", () async {
    await run("writes END\nruns one");
    expect(
      await run("is dated END"),
      startsWith("true"),
      reason: "It should draw, also when its file looks older than it is",
    );
    expect(
      log().where((line) => line == "runs one"),
      hasLength(1),
      reason: "Flutter would start what it has when it sees nothing newer",
    );
  });

  test("a file that changes as usual is read in the same app", () async {
    final file = File(p.join(folder.path, "part.dart"));
    for (final text in ["new", "newer", "newest"]) {
      file.writeAsStringSync(text);
      await run("writes END", file);
      await run("is wrong");
    }
    expect(log(), [
      "started",
      "has new",
      "has newer",
      "has newest",
    ], reason: "Flutter sees these by itself, also after code that was wrong");
  });

  test("a run that the app goes past starts in a new one", () async {
    await run();
    for (final what in ["is lost END", "is ahead END"]) {
      await run(what);
      expect(
        await run(),
        startsWith("true"),
        reason: "It should still draw after code that $what",
      );
    }
    expect(
      await run("never starts"),
      allOf(startsWith("false"), contains("did not start the code")),
      reason: "It should not wait for ever",
    );
    expect(await run(), startsWith("true"), reason: "The next should draw");
  });

  test("a run that a new app does not start gets another", () async {
    expect(
      await run("never starts"),
      allOf(startsWith("false"), contains("did not start the code")),
      reason: "It should say so in the end",
    );
    expect(
      log().where((line) => line == "started"),
      hasLength(2),
      reason: "It should try that once more and not for ever",
    );
  });

  test("a run that started takes as long as it takes", () async {
    await run();
    expect(
      await run("is slow END"),
      startsWith("true"),
      reason: "Only its start has a limit, which this is longer than",
    );
    expect(log(), ["started"], reason: "Nothing should start over");
  });

  void refuses(String screen) =>
      File(p.join(folder.path, "screen")).writeAsStringSync(screen);

  test("an app that the desktop refuses gets a screen of its own", () async {
    refuses("desktop");
    expect(await run(), startsWith("true"), reason: "It should draw there");
    expect(log(), ["started", "started"], reason: "It should try that once");
  });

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
      await run("breaks END"),
      allOf(startsWith("false"), contains("Error: ")),
      reason: "It should say that it failed, and not wait for ever",
    );
    expect(await run(), startsWith("true"), reason: "The next should draw");
  });

  test("a run that fails says why, whatever the app still prints", () async {
    expect(
      await run("fails END"),
      allOf(startsWith("false"), contains("Error: no slide today")),
      reason: "What is printed can come later than the end",
    );
    expect(log(), ["started"], reason: "The app itself did nothing wrong");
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
    final made = KeptHome.make(BuiltApp.fromJson(app()), patience: 1.minutes);
    await start(["deck", KeptApp.command, made.folder.path]);
    await logs(contains("started"), "Setup: it should be open");
    expect(await run(), startsWith("true"), reason: "Another should draw");
    expect(
      log().where((line) => line == "started"),
      hasLength(2),
      reason: "It should have an app of its own",
    );
    final (:key, :sign) = made.keys!;
    expect(await answerOf(made, {"key": key, "isMaker": true}), {
      "sign": sign,
      "isFree": true,
    }, reason: "The one that made it should have it, however late");
  });

  test("an app that nobody took and one that never came are closed", () async {
    KeptHome make() =>
        KeptHome.make(BuiltApp.fromJson(app()), patience: 1.minutes);
    make();
    final opened = make();
    await start(["deck", KeptApp.command, opened.folder.path]);
    await logs(contains("started"), "Setup: it should be open");
    expect(await close(), "0", reason: "None should count as busy");
    expect(homes(), isEmpty, reason: "Nothing should be left of them");
  });

  test("closing a copy of a home leaves the home as it is", () async {
    await run();
    final original = home().folder;
    final private = privateOf(home());
    final copy = Directory(
      p.join(folder.path, "other", "open", p.basename(original.path)),
    )..createSync(recursive: true);
    for (final name in ["app.json", "main.dart", "lock"]) {
      File(p.join(original.path, name)).copySync(p.join(copy.path, name));
    }
    expect(await close("other"), "0", reason: "Nobody lives in the copy");
    expect(copy.existsSync(), isFalse, reason: "The copy should be gone");
    expect(private.listSync(), hasLength(2), reason: "These are of the home");
    expect(await run(), startsWith("true"), reason: "The owner should draw");
    expect(log(), ["started"], reason: "It should be the same app");
  });

  group("closing leaves what nobody here made", () {
    late File notes;
    setUp(() {
      notes = File(
        p.join(folder.path, "notes", "1-1767000000000000", "main.dart"),
      )..createSync(recursive: true);
    });

    test("behind a link in the place of the homes", () async {
      Link(
        p.join(folder.path, "place", "open"),
      ).createSync(p.join(folder.path, "notes"));
      expect(await close(), "0", reason: "No app is open");
      expect(notes.existsSync(), isTrue, reason: "It is of somebody else");
      expect(
        await run(),
        allOf(startsWith("no card"), contains("link")),
        reason: "No home should be made in there either",
      );
    });

    test("in a folder between the homes", () async {
      final others = [
        for (final name in ["mine/main.dart", "1-1767000000000000/note"])
          File(p.join(folder.path, "place", "open", name))
            ..createSync(recursive: true),
      ];
      await run();
      final added = File(
        p.join(homes().firstWhere((home) => home.isThere).folder.path, "note"),
      )..createSync();
      expect(await close(), "0", reason: "None should count as open");
      for (final file in [...others, added]) {
        expect(file.existsSync(), isTrue, reason: "${file.path} is no home");
      }
      expect(
        added.parent.listSync(),
        hasLength(1),
        reason: "What the home made itself should be gone",
      );
      expect(
        KeptHome.clear(Directory(p.join(folder.path, "place"))),
        isFalse,
        reason: "The app around it should not be thrown away either",
      );
    });
  });

  test("a home takes away only what it made", () {
    KeptHome make() =>
        KeptHome.make(BuiltApp.fromJson(app()), patience: 1.minutes);
    final work = Directory(p.join(folder.path, "work"))..createSync();
    final lesson = File(p.join(work.path, "lesson.txt"))..createSync();
    final damaged = make();
    final private = privateOf(damaged);
    addTearDown(() => private.deleteSync(recursive: true));
    File(
      p.join(damaged.folder.path, "app.json"),
    ).writeAsStringSync(jsonEncode({...app(), "private": work.path}));
    KeptHome(damaged.folder).remove();
    expect(damaged.folder.existsSync(), isFalse, reason: "That is its own");
    expect(lesson.existsSync(), isTrue, reason: "It did not make this folder");

    final shared = make();
    final other = File(p.join(privateOf(shared).path, "other"))..createSync();
    addTearDown(() => other.parent.deleteSync(recursive: true));
    shared.remove();
    expect(other.parent.listSync().map((entry) => entry.path), [
      other.path,
    ], reason: "Its own files should go, and no other");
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
    final private = privateOf(home());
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
    for (final when in ["from the start", "after it drew"]) {
      expect(
        await run("is wrong"),
        allOf(startsWith("false"), contains("Error: wrong")),
        reason: "It should say what is wrong $when",
      );
      expect(await run(), startsWith("true"), reason: "The next should draw");
    }
    expect(log(), ["started"], reason: "It should be the same app");
  });

  test("an app that does not start is no card", () async {
    refuses("every");
    expect(
      await run(),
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
