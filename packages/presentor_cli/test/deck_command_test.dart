import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/presentor_cli.dart";
import "package:presentor_cli/src/deck/deck_run.dart";
import "package:presentor_cli/src/deck_command.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

void main() {
  test("film passes the edited recording and its revision to workers", () {
    final request = DeckRequest.parse([
      "film",
      "intro",
      "--take",
      "a take",
      "--take-revision",
      "2",
    ]).forRun(deck: "intro", out: "out", take: "/local/a take");
    final read = DeckRequest.fromJson(request.toJson());
    expect(
      read.take,
      "/local/a take",
      reason: "Workers open the same local folder",
    );
    expect(
      read.takeRevision,
      2,
      reason: "Workers must require the saved revision",
    );
    for (final args in [
      ["film", "intro", "--take-revision", "1"],
      ["film", "intro", "--take", "folder", "--take-revision", "-1"],
      ["film", "intro", "--take", "folder", "--reveal"],
      ["film", "intro", "--take", "folder", "--reveal", "--output", "a.mp4"],
      [
        "film",
        "intro",
        "--take",
        "folder",
        "--reveal",
        "--take-revision",
        "0",
        "--output",
        "a.mp4",
        "--frames",
        "pictures",
      ],
      ["film", "--take", "folder"],
      ["shoot", "intro", "--take", "folder"],
    ]) {
      expect(
        () => DeckRequest.parse(args),
        throwsFormatException,
        reason: "The command $args cannot safely render a recording",
      );
    }
  });

  test("a film's name is checked before a frame is drawn", () {
    for (final name in ["talk", "talk.mov", "mp4"]) {
      expect(
        () => DeckRequest.parse(["film", "intro", "--output", name]),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            "message",
            allOf(contains(".mp4"), contains(".mkv"), contains(name)),
          ),
        ),
        reason: "ffmpeg cannot make a film of $name",
      );
    }
    expect(
      DeckRequest.parse(["film", "intro", "--output", "Talk.MKV"]).output,
      "Talk.MKV",
      reason: "The case of the extension does not matter",
    );
  });

  test("the pictures of a film are the command's own business", () {
    final request = DeckRequest.parse(["film", "intro", "--frames", "folder"]);
    expect(request.frames, "folder", reason: "the option names a folder");
    expect(
      request.forRun(deck: "intro", out: "out").toJson(),
      isNot(contains("frames")),
      reason: "archived code reads this request and does not know the option",
    );
    expect(
      () => DeckRequest.parse(["film", "intro", "--frames", " "]),
      throwsFormatException,
      reason: "without a folder the pictures would land anywhere",
    );
  });

  test("a film becomes one picture per frame", () async {
    final folder = Directory.systemTemp.createTempSync("film_pictures");
    addTearDown(() => folder.deleteSync(recursive: true));
    final film = p.join(folder.path, "film.mkv");
    final made = Process.runSync("ffmpeg", [
      ...["-v", "error", "-f", "lavfi"],
      ...["-i", "testsrc=size=1920x1080:rate=15:duration=2"],
      ...["-c:v", "ffv1", "-pix_fmt", "bgr0", film],
    ]);
    expect(made.exitCode, 0, reason: "the test needs a film: ${made.stderr}");
    final pictures = Directory(p.join(folder.path, "pictures"));
    await writeFilmPictures(film, pictures);
    final names = [
      for (final file in pictures.listSync()) p.basename(file.path),
    ]..sort();
    expect(names, [
      for (var number = 1; number <= 30; number++)
        "f${"$number".padLeft(5, "0")}.jpg",
    ], reason: "no frame may be dropped or doubled");

    final own = File(p.join(pictures.path, "notes.txt"))
      ..writeAsStringSync("mine");
    final shorter = p.join(folder.path, "shorter.mkv");
    Process.runSync("ffmpeg", [
      ...["-v", "error", "-f", "lavfi"],
      ...["-i", "testsrc=size=320x180:rate=15:duration=1"],
      ...["-c:v", "ffv1", "-pix_fmt", "bgr0", shorter],
    ]);
    await writeFilmPictures(shorter, pictures);
    expect(
      pictures.listSync().where((file) => file.path.endsWith(".jpg")),
      hasLength(15),
      reason: "pictures of the longer film would show what is not in this one",
    );
    expect(
      own.readAsStringSync(),
      "mine",
      reason: "only pictures of a film go",
    );
  });

  group("a place", () {
    String told(DeckPlace place) => switch (place) {
      NumberedPlace(:final slides, stages: null) =>
        "slides ${slides.first} to ${slides.last}",
      NumberedPlace(:final slides, :final stages?) =>
        "stages ${stages.first} to ${stages.last} of ${slides.first}",
      NamedPlace(:final name) => "called $name",
      PlaceInTime(:final start, end: null) => "at ${start.inMilliseconds} ms",
      PlaceInTime(:final start, :final end?) =>
        "${start.inMilliseconds} to ${end.inMilliseconds} ms",
    };

    test("is read the way a report writes it", () {
      for (final MapEntry(key: text, value: places) in const {
        "7": ["slides 7 to 7"],
        "7,9": ["slides 7 to 7", "slides 9 to 9"],
        "7..9": ["slides 7 to 9"],
        "3,5..6": ["slides 3 to 3", "slides 5 to 6"],
        "7/2": ["stages 2 to 2 of 7"],
        "7/2..4": ["stages 2 to 4 of 7"],
        "7/2,8/1": ["stages 2 to 2 of 7", "stages 1 to 1 of 8"],
        "TcpSlide/drops": ["called TcpSlide/drops"],
        "TcpSlide/drops#2": ["called TcpSlide/drops#2"],
        "head drop": ["called head drop"],
        "3 questions": ["called 3 questions"],
        "122.8s": ["at 122800 ms"],
        "500ms": ["at 500 ms"],
        "96s..128s": ["96000 to 128000 ms"],
        "96..128s": ["96000 to 128000 ms"],
        "750ms..2s": ["750 to 2000 ms"],
      }.entries) {
        expect(
          DeckPlace.parse(text).map(told),
          places,
          reason: "$text should mean $places",
        );
      }
    });

    test("that can be none, or two, is refused with how to write it", () {
      for (final MapEntry(key: text, value: says) in const {
        "": "no place",
        "0": "count from 1",
        "7/0": "count from 1",
        "0..2": "count from 1",
        "9..7": "ends before",
        "7/4..2": "ends before",
        "2s..1s": "before its start",
        "7/": "7/2..4",
        "7/2/3": "7/2..4",
        "7..9/2": "several slides",
        "7/2,4": "two ways",
      }.entries) {
        expect(
          () => DeckPlace.parse(text),
          throwsA(
            isA<FormatException>().having(
              (error) => error.message,
              "message",
              contains(says),
            ),
          ),
          reason: '"$text" should be refused with "$says"',
        );
      }
    });

    test("follows the talk, as many as there are", () {
      final request = DeckRequest.parse([
        ...["check", "starlink", "7/2", "9", "head drop", "--theme", "dark"],
      ]);
      expect(request.deck, "starlink", reason: "the talk comes first");
      expect(request.places, [
        "7/2",
        "9",
        "head drop",
      ], reason: "what follows the talk says where");
      expect(
        DeckRequest.fromJson(
          request.forRun(deck: "starlink", out: "out").toJson(),
        ).places,
        request.places,
        reason: "the side that draws reads the same places",
      );
    });
  });

  test("a file in place of the talk is a draft", () {
    final request = DeckRequest.parse(["shoot", "drafts/burst.dart", "2"]);
    expect(request.sketch, "drafts/burst.dart", reason: "it ends in .dart");
    expect(request.deck, isNull, reason: "a draft is in no talk");
    expect(request.places, ["2"], reason: "a draft has slides too");
  });

  test("reads moments in milliseconds or seconds", () {
    final request = DeckRequest.parse([
      "shoot",
      "intro",
      "--at",
      "250ms,1.5s,2",
    ]);

    expect(request.at, [
      250.ms,
      1500.ms,
      2.seconds,
    ], reason: "An unqualified number counts seconds");
    expect(
      DeckRequest.parse(["shoot", "intro", "--every", "100ms"]).every,
      100.ms,
      reason: "The interval retains millisecond precision",
    );
  });

  test("a run gets its times as exact as they were asked", () {
    final request = DeckRequest.parse([
      ...["shoot", "intro", "--every", "0.5ms", "--after", "1.25ms"],
    ]);
    final run = DeckRequest.fromJson(
      jsonDecode(jsonEncode(request.toJson())) as Map<String, Object?>,
    );
    expect(
      [run.every, run.after],
      [500.microseconds, 1250.microseconds],
      reason: "an interval cut to 0 would never end",
    );
    final at = DeckRequest.parse(["shoot", "intro", "--at", "0.75ms"]);
    expect(
      DeckRequest.fromJson(
        jsonDecode(jsonEncode(at.toJson())) as Map<String, Object?>,
      ).at,
      [750.microseconds],
      reason: "a moment is the one asked for",
    );
  });

  test("a setting is tried with the value it would have", () {
    final request = DeckRequest.parse([
      ...["shoot", "intro", "--try", "turn=0.9", "--try", "pour=1.5s"],
      ...["--try", "glow=true", "--try", "TcpSlide/drops:hold=6s"],
    ]);
    final tried = [for (final text in request.tries) TriedSetting.parse(text)];
    expect(
      {for (final tried in tried) tried.cell: tried.values.single},
      {
        StudioSetting.knob.on("turn"): 0.9,
        StudioSetting.knob.on("pour"): "1.5s",
        StudioSetting.knob.on("glow"): true,
        StudioSetting.hold.on("TcpSlide/drops"): 6.seconds,
      },
      reason: "a name is a setting of the talk, and a key has its own",
    );
    for (final text in ["gap", "=4", "TcpSlide/drops:volume=3"]) {
      expect(
        () => DeckRequest.parse(["shoot", "intro", "--try", text]),
        throwsFormatException,
        reason: "$text sets nothing",
      );
    }
  });

  test("a shoot shows several values of one setting side by side", () {
    final request = DeckRequest.parse([
      ...["shoot", "intro", "--try", "gap=4,8,12"],
    ]);
    final tried = TriedSetting.parse(request.tries.single);
    expect(tried.values, [4, 8, 12], reason: "The columns keep their order");
    expect(tried.labelAt(1), "gap=8", reason: "a column says its value");
    expect(
      () => DeckRequest.parse([
        ...["shoot", "intro", "--try", "gap=4,8", "--try", "pour=1,2"],
      ]),
      throwsFormatException,
      reason: "Two settings to vary would need a sheet with three axes",
    );
    for (final command in ["check", "list", "film"]) {
      expect(
        () => DeckRequest.parse([command, "intro", "--try", "gap=4,8"]),
        throwsFormatException,
        reason: "Only a shoot shows values side by side, not $command",
      );
    }
  });

  test("check looks at both themes unless told otherwise", () {
    expect(DeckRequest.parse(["check", "intro"]).themes, [
      "light",
      "dark",
    ], reason: "what is wrong in the dark is wrong too");
    expect(DeckRequest.parse(["check", "intro", "--theme", "dark"]).themes, [
      "dark",
    ], reason: "a talk may have only one");
  });

  test(
    "film keeps a time selection and the chosen lanes across the Flutter boundary",
    () {
      final request = DeckRequest.parse([
        "film",
        "intro",
        "--audio",
        "voice,music",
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
        ["2s..1s"],
        ["1s..2s", "4s..5s"],
        ["7", "9s"],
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
    expect(dark.fps, 30, reason: "--fps sets the frame rate");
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
    expect(DeckRequest.parse(["film", "intro", "2"]).places, [
      "2",
    ], reason: "A film of one slide is a film too");
    expect(
      () => DeckRequest.parse(["shoot", "intro", "--output", "a.mp4"]),
      throwsFormatException,
      reason: "Only film writes to --output",
    );
  });

  test("rejects an option the command would ignore", () {
    for (final arguments in [
      ["check", "intro", "--at", "1s"],
      ["list", "intro", "--theme", "dark"],
      ["film", "intro", "--at", "1s"],
      ["shoot", "intro", "--all"],
      ["shoot", "intro", "--fps", "20"],
      ["shoot", "intro", "--at", "1s", "--every", "250ms"],
      ["shoot", "intro", "--after", "2s"],
      ["list", "intro", "--at", "1s", "--after", "2s"],
      ["film", "intro", "--take", "folder", "--width", "640"],
      ["film", "intro", "--take", "folder", "7"],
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
      ["lint", "intro"],
      ["probe", "intro"],
      ["shoot", "intro", "--slide", "7"],
      ["shoot", "intro", "--theme", "sepia"],
      ["shoot", "intro", "--at", "soon"],
      ["shoot", "intro", "--every", "0"],
      ["film", "intro", "--fps", "0"],
      ["film", "intro", "--fps", "many"],
      ["shoot", "intro", "--width", "0"],
      ["shoot", "intro", "7/0"],
      ["shoot", "intro", "0..2"],
    ]) {
      expect(
        () => DeckRequest.parse(arguments),
        throwsFormatException,
        reason: "Reject invalid arguments ${arguments.join(" ")}",
      );
    }
  });

  test("goes to the Flutter side and back unchanged", () {
    final request = DeckRequest.parse([
      ...["shoot", "intro", "2", "--at", "1.5s", "--try", "gap=4,8"],
      ...["--theme", "both", "--width", "480"],
    ]).forRun(deck: "intro", out: "/tmp/out");

    final back = DeckRequest.fromJson(
      jsonDecode(jsonEncode(request.toJson())) as Map<String, Object?>,
    );

    expect(
      back.toJson(),
      request.toJson(),
      reason: "The Flutter request preserves all fields",
    );
    expect(
      [back.places, back.tries, back.width],
      [
        ["2"],
        ["gap=4,8"],
        480,
      ],
      reason: "what was asked survives encoding",
    );
  });

  test("code from before this command line still reads the request", () {
    final json = DeckRequest.parse([
      "film",
      "intro",
      ...["--take", "folder"],
    ]).forRun(deck: "intro", out: "out").toJson();
    for (final key in ["hold", "knobs", "film", "resume", "scale", "during"]) {
      expect(
        json[key],
        isNotNull,
        reason: "a recording is filmed with its own code, which reads $key",
      );
    }
  });

  test("draws secrets hidden unless --reveal asks for them", () {
    final hidden = DeckRequest.parse(["shoot", "quiz"]);
    final revealed = DeckRequest.parse(["check", "quiz", "--reveal"]);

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

  test("the question of a film leaves out how and where it runs", () {
    Map<String, Object?> questionOf(List<String> extra, {String out = "out"}) =>
        DeckRequest.parse(["film", "intro", ...extra])
            .forRun(deck: "intro", out: out, output: "$out/intro.mp4")
            .questionIn(out);

    expect(
      questionOf(["--json", "--jobs", "2"], out: "elsewhere"),
      questionOf([]),
      reason: "a stopped film goes on for the same frames",
    );
    for (final other in [
      ["--fps", "20"],
      ["--theme", "dark"],
      ["--width", "640"],
      ["--try", "gap=4"],
      ["1s..2s"],
      ["3"],
    ]) {
      expect(
        questionOf(other),
        isNot(questionOf([])),
        reason: "$other gives another film",
      );
    }
  });

  test("a handout is full size and light unless asked otherwise", () {
    final handout = DeckRequest.parse(["handout", "starlink"]);

    expect(handout.width, isNull, reason: "Handout pages are read, full size");
    expect(handout.themes, ["light"], reason: "Handouts are printed");
    expect(
      DeckRequest.parse([
        "handout",
        "starlink",
        "--theme",
        "dark",
        "--width",
        "960",
      ]).question,
      containsPair("themes", ["dark"]),
      reason: "An explicit theme replaces the default for a handout",
    );
  });

  test("a handout takes one theme and no other setting", () {
    for (final arguments in [
      ["--theme", "both"],
      ["--try", "gap=4"],
      ["--at", "2s"],
    ]) {
      expect(
        () => DeckRequest.parse(["handout", "starlink", ...arguments]),
        throwsFormatException,
        reason: "a handout should refuse ${arguments.join(" ")}",
      );
    }
  });

  test("the help lists every option a command takes", () {
    for (final command in DeckCommand.typed) {
      final usage = command.usage;
      expect(
        usage,
        startsWith("presentor ${command.name} "),
        reason: "the help of ${command.name} starts with how to call it",
      );
      for (final option in DeckOption.values) {
        final isListed = usage.contains("  ${option.flag} ");
        expect(
          isListed,
          command.takes(option) && option != DeckOption.takeRevision,
          reason: "the help of ${command.name} on ${option.flag}",
        );
      }
    }
  });

  test("a run is shared by the cores, the slides and --jobs", () {
    int workers(
      List<String> arguments, {
      int cores = 10,
      bool hasDepth = false,
    }) => deckWorkers(
      DeckRequest.parse(
        arguments,
      ).forRun(deck: "intro", out: "out", hasDepth: hasDepth),
      cores: cores,
    );

    expect(
      workers(["film", "intro"]),
      5,
      reason: "half the cores should draw, and the rest encode",
    );
    expect(
      workers(["film", "intro"], cores: 1),
      1,
      reason: "a computer with one core should still run",
    );
    expect(
      workers(["film", "intro"], cores: 64),
      6,
      reason: "many cores should not take all the memory",
    );
    expect(
      workers(["shoot", "intro", "3,4"]),
      2,
      reason: "two slides should not start more than two processes",
    );
    expect(
      workers(["film", "intro", "3"]),
      5,
      reason: "the stages of one slide should be filmed side by side",
    );
    expect(
      workers(["film", "intro", "--jobs", "2"]),
      2,
      reason: "--jobs should decide",
    );
    expect(
      workers(["film", "intro"], hasDepth: true),
      1,
      reason: "every process draws all frames of a film with 3D",
    );
    expect(
      workers(["film", "intro", "--jobs", "3"], hasDepth: true),
      3,
      reason: "--jobs should decide with 3D too",
    );
    expect(
      workers(["shoot", "intro"], hasDepth: true),
      5,
      reason: "pictures that stand alone are shared as without 3D",
    );
    expect(
      workers(["check", "intro", "TcpSlide/drops"]),
      3,
      reason: "the motion of one stage should be drawn side by side",
    );
    expect(
      workers(["check", "intro", "TcpSlide/drops"], hasDepth: true),
      1,
      reason: "the light of 3D goes on from frame to frame",
    );
    expect(
      workers(["shoot", "intro", "TcpSlide/drops", "TcpSlide/lesson"]),
      1,
      reason: "two stages of one slide are one slide",
    );
    expect(
      workers(["timeline", "intro"]),
      1,
      reason: "a play without pictures is made in one go",
    );
    expect(
      () => DeckRequest.parse(["film", "intro", "--jobs", "0"]),
      throwsFormatException,
      reason: "a run without a process does nothing",
    );
  });
}

extension on int {
  Duration get ms => Duration(milliseconds: this);
  Duration get seconds => Duration(seconds: this);
}
