import "dart:convert";
import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_cli/presentor_cli.dart";
import "package:presentor_test/presentor_test.dart";

/// A value whose text says nothing of what it holds.
class _Route {
  const _Route(this.width);

  final double width;
}

final _level = Signal.constant(10.0, debugLabel: "level");
final _route = Signal.constant(const _Route(20), debugLabel: "route");

/// What no stamp can know: a value outside the signals.
double _unseen = 30;

class _First extends Slide {
  const _First(this.left);

  final double left;

  @override
  String get id => "First";

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("rise", (ref) sync* {
      yield _level(left, 200.ms);
    });
    yield ref.stage("route", (ref) sync* {
      yield _route.set(_Route(left));
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

abstract class _Bar extends Slide {
  const _Bar();

  double widthOf(WidgetRef ref);

  @override
  bool get hasFooter => false;

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("show", (ref) sync* {
      yield wait(100.ms);
    });
  }

  @override
  Widget build(BuildContext context) => _BarView(this);
}

class _BarView extends ConsumerWidget {
  const _BarView(this.bar);

  final _Bar bar;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Align(
    child: SizedBox(
      width: bar.widthOf(ref),
      height: 20,
      child: const ColoredBox(color: Color(0xFF3366CC)),
    ),
  );
}

class _ReadsLevel extends _Bar {
  const _ReadsLevel();

  @override
  String get id => "ReadsLevel";

  @override
  double widthOf(WidgetRef ref) => ref.watch(_level);
}

class _ReadsRoute extends _Bar {
  const _ReadsRoute();

  @override
  String get id => "ReadsRoute";

  @override
  double widthOf(WidgetRef ref) => ref.watch(_route).width;
}

class _ReadsNothing extends _Bar {
  const _ReadsNothing();

  @override
  String get id => "ReadsNothing";

  @override
  double widthOf(WidgetRef ref) => _unseen;
}

class _New extends _Bar {
  const _New();

  @override
  String get id => "New";

  @override
  double widthOf(WidgetRef ref) => 15;
}

final _luck = Signal.constant(10.0, debugLabel: "luck");

class _Lucky extends _Bar {
  const _Lucky();

  @override
  String get id => "Lucky";

  @override
  double widthOf(WidgetRef ref) => ref.watch(_luck);

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("draw", (ref) sync* {
      yield _luck(10 + 100 * random.nextDouble(), 100.ms);
    });
  }
}

/// The code as the command line hands it over, by file.
const _code = {
  "deck.dart":
      'import "slides.dart"; final deck = [_First(40), _ReadsLevel(), '
      "_ReadsRoute(), _ReadsNothing()];",
  "slides.dart":
      "class _First {} class _ReadsLevel { final a = shared; } "
      "class _ReadsRoute { final a = shared; } class _ReadsNothing {} "
      "final shared = 1;",
};

void main() {
  setUpAll(loadAppFonts);
  setUp(() {
    Playthrough.forgetShared();
    _unseen = 30;
  });

  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync("check_changes"));
  tearDown(() => folder.deleteSync(recursive: true));

  /// Checks the talk as `presentor check` does, remembers what it saw, and
  /// gives why each stage was looked at, by key.
  Future<Map<String, String>> check(
    WidgetTester tester, {
    double left = 40,
    Map<String, String> code = _code,
    Map<String, String> shared = const {"my_talk/assets/a.png": "1"},
    Overrides overrides = Overrides.none,
    bool inserted = false,
    bool lucky = false,
  }) async {
    Playthrough.forgetShared();
    final out = Directory("${folder.path}/out");
    if (out.existsSync()) out.deleteSync(recursive: true);
    final work = Directory("${out.path}/${FilmProgress.shared}")
      ..createSync(recursive: true);
    File("${work.path}/${TalkInputs.file}").writeAsStringSync(
      jsonEncode({
        "code": {
          for (final MapEntry(key: name, value: source) in code.entries)
            name: CodeFile.read(
              source,
              digest: source,
              uses: name == "deck.dart" ? {"slides.dart"} : const {},
            ).toJson(),
        },
        "shared": shared,
      }),
    );
    final memory = Directory("${folder.path}/memory");
    await runDeckRequest(
      tester,
      {
        "my_talk": Deck(
          title: "My talk",
          designSize: const Size(320, 180),
          overrides: overrides,
          slides: [
            _First(left),
            if (inserted) const _New(),
            const _ReadsLevel(),
            const _ReadsRoute(),
            const _ReadsNothing(),
            if (lucky) const _Lucky(),
          ],
        ),
      },
      DeckRequest.parse(const [
        ...["check", "my_talk"],
      ]).forRun(deck: "my_talk", out: out.path, before: memory.path),
    );
    final report =
        jsonDecode(File("${out.path}/report.json").readAsStringSync())
            as Map<String, Object?>;
    final stages = [
      for (final stage in report["stages"]! as List)
        stage as Map<String, Object?>,
    ];
    CheckMemory.read(memory).write(
      {
        for (final stage in stages)
          if (stage["seen"] case final Map<String, Object?> seen)
            stage["name"]! as String: SeenStage.fromJson(seen),
      },
      names: {...(report["names"]! as List).cast<String>()},
      shared: shared,
      at: DateTime(2026),
    );
    return {
      for (final stage in stages)
        if (stage["why"] case final String why) stage["name"]! as String: why,
    };
  }

  const all = [
    "First/rise",
    "First/route",
    "ReadsLevel/show",
    "ReadsRoute/show",
    "ReadsNothing/show",
  ];

  testWidgets("looks at all of a new talk and then at nothing", (tester) async {
    expect(
      (await check(tester)).keys,
      all,
      reason: "Nothing was looked at before",
    );
    expect(await check(tester), isEmpty, reason: "Nothing changed since");
  });

  testWidgets("a file any slide can show changes all of them", (tester) async {
    await check(tester);
    expect(await check(tester, shared: const {"my_talk/assets/a.png": "2"}), {
      for (final stage in all) stage: "my_talk/assets/a.png",
    }, reason: "Nobody can tell which slide shows a picture, font or shader");
    expect(
      (await check(tester, shared: const {})).keys,
      all,
      reason: "A file that is gone is a change too",
    );
  });

  testWidgets("a new slide leaves the others as they were", (tester) async {
    await check(tester, lucky: true);
    final now = await check(
      tester,
      code: {
        ..._code,
        "deck.dart": _code["deck.dart"]!.replaceFirst(
          "_ReadsLevel()",
          "_New(), _ReadsLevel()",
        ),
        "slides.dart": "${_code["slides.dart"]} class _New {}",
      },
      inserted: true,
      lucky: true,
    );
    expect(
      now.keys,
      ["New/show", "ReadsLevel/show", "Lucky/draw"],
      reason:
          "Only what is new, the slide whose page before it is another, and "
          "the one whose chances go by its number",
    );
  });

  testWidgets("code changes the slides that use it", (tester) async {
    Map<String, String> edited(String from, String to) => {
      for (final MapEntry(:key, :value) in _code.entries)
        key: value.replaceFirst(from, to),
    };

    await check(tester);
    expect(
      await check(
        tester,
        code: edited(
          "class _ReadsNothing {}",
          "class _ReadsNothing { int a; }",
        ),
      ),
      {"ReadsNothing/show": "its code"},
      reason: "The code of one slide is of no other",
    );
    await check(tester);
    expect(
      await check(tester, code: edited("shared = 1", "shared = 2")),
      {
        "ReadsLevel/show": "its code",
        "ReadsRoute/show": "its code",
        "ReadsNothing/show": "what the slides before it leave behind",
      },
      reason:
          "Two slides use this helper, and the page of the second turns away "
          "on the one after it",
    );
    await check(tester);
    expect(
      (await check(tester, code: edited("_First(40)", "_First(4 * 10)"))).keys,
      all,
      reason: "The deck makes every slide",
    );
  });

  testWidgets("a value an earlier slide leaves changes those that read it", (
    tester,
  ) async {
    await check(tester);
    final changed = await check(tester, left: 60);
    expect(
      changed["ReadsLevel/show"],
      "what the slides before it leave behind",
      reason: "It shows the level the first slide leaves",
    );
    expect(
      changed.keys,
      isNot(contains("ReadsNothing/show")),
      reason: "It never asks for the level or the route",
    );
  });

  testWidgets("a value without words counts as changed with who made it", (
    tester,
  ) async {
    await check(tester);
    final changed = await check(
      tester,
      code: {
        for (final MapEntry(:key, :value) in _code.entries)
          key: value.replaceFirst("class _First {}", "class _First { int a; }"),
      },
    );
    expect(
      changed.keys,
      ["First/rise", "First/route", "ReadsLevel/show", "ReadsRoute/show"],
      reason:
          "The route may be another one now, and the page of the first slide "
          "turns away on the second",
    );
  });

  testWidgets("a setting changes its stage and those after it on the slide", (
    tester,
  ) async {
    await check(tester);
    final changed = await check(
      tester,
      overrides: Overrides({StudioSetting.hold.on("First/route"): 3.seconds}),
    );
    expect(
      changed,
      {
        "First/route": "its times, settings or sounds",
        "ReadsRoute/show": "what the slides before it leave behind",
      },
      reason:
          "This stage takes longer, and it makes the route, which nobody can "
          "put in words",
    );
  });

  testWidgets("a picture that differs for no known reason is a change", (
    tester,
  ) async {
    await check(tester);
    _unseen = 50;
    expect(await check(tester), {
      "ReadsNothing/show": "how it looks",
    }, reason: "Every stage is looked at halfway and at rest");
  });
}
