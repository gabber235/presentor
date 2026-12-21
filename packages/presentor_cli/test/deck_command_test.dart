import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/presentor_cli.dart";
import "package:presentor_cli/src/deck_command.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:test/test.dart";

void main() {
  test("numbers slides and stages from 1 on the command line", () {
    final request = DeckRequest.parse([
      "shoot",
      "starlink",
      "--slide",
      "3,5..6",
      "--stage",
      "2",
    ]);

    expect(request.deck, "starlink");
    expect(request.slides, [2, 4, 5]);
    expect(request.stages, [1]);
  });

  test("finds slides by label or type when they are not numbers", () {
    final request = DeckRequest.parse([
      "lint",
      "starlink",
      "--slide",
      "head drop",
    ]);

    expect(request.slides, ["head drop"]);
  });

  test("reads moments in milliseconds or seconds", () {
    final request = DeckRequest.parse([
      "shoot",
      "intro",
      "--at",
      "250ms,1.5s,2",
    ]);

    expect(request.at, [250.ms, 1500.ms, 2.seconds]);
    expect(
      DeckRequest.parse(["shoot", "intro", "--every", "100ms"]).every,
      100.ms,
    );
  });

  test("sets knobs with the values JSON would give", () {
    final request = DeckRequest.parse([
      "shoot",
      "intro",
      "--knob",
      "turn=0.9",
      "--knob",
      "pour=1.5s",
      "--knob",
      "glow=true",
    ]);

    expect(request.knobs, {"turn": 0.9, "pour": "1.5s", "glow": true});
  });

  test("a shoot shows several values of one knob side by side", () {
    final request = DeckRequest.parse([
      "shoot",
      "intro",
      "--knob",
      "gap=4,8,12",
    ]);

    expect(request.vary?.knob, "gap");
    expect(request.vary?.values, [4, 8, 12]);
    expect(
      () => DeckRequest.parse([
        "shoot",
        "intro",
        "--knob",
        "gap=4,8",
        "--knob",
        "pour=1,2",
      ]),
      throwsFormatException,
      reason: "Two knobs to vary would need a sheet with three axes",
    );
    expect(
      () => DeckRequest.parse(["lint", "intro", "--knob", "gap=4,8"]),
      throwsFormatException,
      reason: "Only a shoot shows values side by side",
    );
  });

  test(
    "film keeps a time selection and the chosen lanes across the Flutter boundary",
    () {
      final request = DeckRequest.parse([
        "film",
        "intro",
        "--audio",
        "voice,music",
        "--range",
        "750ms..2s",
      ]);
      final sent = DeckRequest.fromJson(
        request.forRun(deck: "intro", out: "out").toJson(),
      );
      expect(sent.audio, {
        "voice",
        "music",
      }, reason: "The export omits the Sounds lane");
      expect(
        sent.range?.start.inMilliseconds,
        750,
        reason: "The selection starts after the opening",
      );
      expect(sent.range?.end.inSeconds, 2, reason: "The end stays exclusive");
      expect(
        DeckRequest.parse(["film", "intro", "--audio", "none"]).audio,
        isEmpty,
        reason: "Silent films have no lanes",
      );
      for (final args in [
        ["--audio", "speakers"],
        ["--range", "2s..1s"],
        ["--range", "1"],
      ]) {
        expect(
          () => DeckRequest.parse(["film", "intro", ...args]),
          throwsFormatException,
          reason: "Invalid options must fail before rendering",
        );
      }
    },
  );

  test("films one theme at 60 fps into the mp4 it is given", () {
    final film = DeckRequest.parse(["film", "presentor_tour"]);

    expect(
      film.command,
      DeckCommand.film,
      reason: "film is a command of its own",
    );
    expect(film.fps, 60, reason: "A film defaults to 60 fps, not 30");
    expect(film.themes, ["light"], reason: "A film defaults to light");
    expect(film.output, isNull, reason: "The front picks the default path");

    final dark = DeckRequest.parse([
      "film",
      "presentor_tour",
      "--theme",
      "dark",
      "--fps",
      "30",
      "--output",
      "out/tour.mp4",
    ]);
    expect(dark.themes, ["dark"], reason: "--theme picks the film's theme");
    expect(dark.fps, 30, reason: "--fps needs no --film for deck film");
    expect(dark.output, "out/tour.mp4", reason: "--output names the mp4");
    expect(
      DeckRequest.fromJson(dark.toJson()).output,
      "out/tour.mp4",
      reason: "The Flutter side reads the output path back from JSON",
    );

    expect(
      () => DeckRequest.parse(["film", "intro", "--theme", "both"]),
      throwsFormatException,
      reason: "A film is one theme; two would need two files",
    );
    expect(
      () => DeckRequest.parse(["film", "intro", "--slide", "2"]),
      throwsFormatException,
      reason: "A film plays the whole loop, so it takes no slides",
    );
    expect(
      () => DeckRequest.parse(["shoot", "intro", "--output", "a.mp4"]),
      throwsFormatException,
      reason: "Only deck film writes to --output",
    );
  });

  test("rejects an option the command would ignore", () {
    for (final arguments in [
      ["lint", "intro", "--at", "1s"],
      ["probe", "intro", "--theme", "dark"],
      ["script", "intro", "--stage", "2"],
      ["shoot", "intro", "--during"],
      ["shoot", "intro", "--resume"],
      ["shoot", "intro", "--fps", "24"],
      ["shoot", "intro", "--at", "1s", "--every", "250ms"],
      ["shoot", "intro", "--hold", "2s"],
      ["shoot", "intro", "--film", "--knob", "gap=4,8"],
      ["probe", "intro", "--at", "1s", "--hold", "2s"],
    ]) {
      expect(
        () => DeckRequest.parse(arguments),
        throwsFormatException,
        reason: "${arguments.join(" ")} would answer another question",
      );
    }
  });

  test("refuses a film whose frames are not frames of the talk", () {
    for (final fps in ["24", "25", "50"]) {
      expect(
        () => DeckRequest.parse(["film", "intro", "--fps", fps]),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            "message",
            contains("60"),
          ),
        ),
        reason: "$fps fps does not divide the talk's 60 frames a second",
      );
    }
  });

  test("rejects what it does not know", () {
    for (final arguments in [
      ["reel", "intro"],
      ["sweep", "intro"],
      ["shoot", "intro", "--theme", "sepia"],
      ["shoot", "intro", "--at", "soon"],
      ["shoot", "intro", "--fps", "many"],
      ["shoot", "intro", "starlink"],
      ["shoot", "intro", "--every", "0"],
      ["shoot", "intro", "--film", "--fps", "0"],
      ["shoot", "intro", "--scale", "0"],
      ["shoot", "intro", "--stage", "0"],
      ["shoot", "intro", "--slide", "0..2"],
    ]) {
      expect(() => DeckRequest.parse(arguments), throwsFormatException);
    }
  });

  test("goes to the Flutter side and back unchanged", () {
    final request = DeckRequest.parse([
      "shoot",
      "intro",
      "--slide",
      "2",
      "--at",
      "1.5s",
      "--knob",
      "gap=4,8",
      "--theme",
      "both",
      "--scale",
      "0.25",
    ]).forRun(deck: "intro", out: "/tmp/out");

    final back = DeckRequest.fromJson(request.toJson());

    expect(back.toJson(), request.toJson());
    expect(back.vary?.knob, "gap");
    expect(back.vary?.values, [4, 8]);
  });

  test("draws secrets hidden unless --reveal asks for them", () {
    final hidden = DeckRequest.parse(["shoot", "quiz"]);
    final revealed = DeckRequest.parse(["lint", "quiz", "--reveal"]);

    expect(hidden.reveal, isFalse, reason: "secrets should stay hidden");
    expect(
      revealed.reveal,
      isTrue,
      reason: "--reveal should draw secrets as they are, for any command",
    );
    expect(
      DeckRequest.fromJson(
        revealed.forRun(deck: "quiz", out: "/tmp/out").toJson(),
      ).reveal,
      isTrue,
      reason: "the Flutter side should hear --reveal",
    );
    expect(
      DeckRequest.parse(["shoot", "quiz", "--reveal"]).question,
      isNot(hidden.question),
      reason: "a revealed run draws other pictures than a hidden one",
    );
  });

  test("the question leaves out how a run reports and resumes", () {
    DeckRequest parse(List<String> extra) => DeckRequest.parse([
      "shoot",
      "intro",
      "--film",
      ...extra,
    ]).forRun(deck: "intro", out: "/tmp/out");

    expect(parse(["--resume", "--json"]).question, parse([]).question);
    expect(parse(["--fps", "20"]).question, isNot(parse([]).question));
  });

  test("a handout is full size and light unless asked otherwise", () {
    final handout = DeckRequest.parse(["handout", "starlink"]);

    expect(handout.scale, 1, reason: "Handout pages are read, so full size");
    expect(handout.themes, ["light"], reason: "Handouts are printed");
    expect(
      DeckRequest.parse([
        "handout",
        "starlink",
        "--theme",
        "dark",
        "--scale",
        "0.5",
      ]).question,
      containsPair("themes", ["dark"]),
    );
  });

  test("a handout takes one theme and no slide or knob", () {
    for (final arguments in [
      ["--theme", "both"],
      ["--slide", "3"],
      ["--knob", "gap=4"],
      ["--stage", "2"],
    ]) {
      expect(
        () => DeckRequest.parse(["handout", "starlink", ...arguments]),
        throwsFormatException,
        reason: "deck handout should refuse ${arguments.join(" ")}",
      );
    }
  });

  test("the help lists every option a command takes", () {
    final usage = deckUsage();

    for (final command in DeckCommand.values) {
      expect(usage, contains("  ${command.name} "));
    }
    for (final option in DeckOption.values) {
      expect(usage, contains(option.flag));
    }
  });

  test("resolveDartExecutable avoids Windows shell when dart.exe exists", () {
    final temp = Directory.systemTemp.createTempSync("dart_exec_test");
    addTearDown(() => temp.deleteSync(recursive: true));

    final posix = resolveDartExecutable(isWindows: false);
    expect(posix, (
      executable: "dart",
      runInShell: false,
    ), reason: "POSIX should run dart directly without a shell");

    final currentDart = File(p.join(temp.path, "sdk", "dart.exe"))
      ..createSync(recursive: true);
    final fromResolved = resolveDartExecutable(
      isWindows: true,
      resolvedExecutable: currentDart.path,
      environment: const {"PATH": ""},
    );
    expect(
      fromResolved,
      (executable: currentDart.path, runInShell: false),
      reason:
          "Windows should reuse native dart.exe from resolvedExecutable without shell",
    );

    final flutterBin = Directory(p.join(temp.path, "flutter", "bin"))
      ..createSync(recursive: true);
    final bundledDart = File(
      p.join(flutterBin.path, "cache", "dart-sdk", "bin", "dart.exe"),
    )..createSync(recursive: true);
    final fromFlutterPath = resolveDartExecutable(
      isWindows: true,
      resolvedExecutable: p.join(temp.path, "presentor.exe"),
      environment: {"PATH": flutterBin.path},
    );
    expect(
      fromFlutterPath,
      (executable: bundledDart.path, runInShell: false),
      reason:
          "Windows should find Flutter's bundled dart.exe to avoid cmd.exe interpolation",
    );

    final fallback = resolveDartExecutable(
      isWindows: true,
      resolvedExecutable: p.join(temp.path, "presentor.exe"),
      environment: const {"PATH": ""},
    );
    expect(
      fallback,
      (executable: "dart", runInShell: true),
      reason: "Windows should fall back to shell dart when no dart.exe exists",
    );
  });

  test(
    "flutterTestInvocation uses relative paths under Windows shell fallback",
    () {
      final temp = Directory.systemTemp.createTempSync("flutter_exec_test");
      addTearDown(() => temp.deleteSync(recursive: true));
      final root = p.join(temp.path, "Alice & Bob");
      final launcherPath = p.join(root, "launcher");
      final entryPath = p.join(
        launcherPath,
        "build",
        "deck_tool",
        "deck_tool_1_test.dart",
      );
      final requestPath = p.join(
        root,
        "build",
        "deck",
        "intro",
        "film",
        "request.json",
      );

      final posix = flutterTestInvocation(
        launcherPath: launcherPath,
        entryPath: entryPath,
        requestPath: requestPath,
        isWindows: false,
      );
      expect(
        posix.runInShell,
        isFalse,
        reason: "POSIX must run flutter without a shell",
      );
      expect(posix.arguments, [
        "test",
        entryPath,
        "--dart-define=DECK_TOOL_REQUEST=$requestPath",
        "--reporter=expanded",
      ], reason: "POSIX should pass exact entry and request paths");

      final winBat = flutterTestInvocation(
        launcherPath: launcherPath,
        entryPath: entryPath,
        requestPath: requestPath,
        isWindows: true,
        environment: const {"PATH": ""},
      );
      expect(
        winBat.runInShell,
        isTrue,
        reason: "Windows flutter.bat fallback requires runInShell",
      );
      expect(
        winBat.arguments.join(" "),
        isNot(contains("Alice & Bob")),
        reason:
            "relative paths prevent workspace characters from reaching cmd.exe",
      );
      expect(
        winBat.arguments[1],
        p.relative(entryPath, from: launcherPath),
        reason:
            "entry test file should be relative to launcherPath under shell",
      );
      expect(
        winBat.arguments[2],
        "--dart-define=DECK_TOOL_REQUEST=${p.relative(requestPath, from: launcherPath)}",
        reason: "request path should be relative to launcherPath under shell",
      );

      final nativeBin = Directory(p.join(temp.path, "bin"))..createSync();
      final flutterExe = File(p.join(nativeBin.path, "flutter.exe"))
        ..createSync();
      final winExe = flutterTestInvocation(
        launcherPath: launcherPath,
        entryPath: entryPath,
        requestPath: requestPath,
        isWindows: true,
        environment: {"PATH": nativeBin.path},
      );
      expect(
        winExe.executable,
        flutterExe.path,
        reason: "should prefer native flutter.exe when present on Windows",
      );
      expect(
        winExe.runInShell,
        isFalse,
        reason: "native flutter.exe must run without a shell",
      );
    },
  );
}

extension on int {
  Duration get ms => Duration(milliseconds: this);
  Duration get seconds => Duration(seconds: this);
}
