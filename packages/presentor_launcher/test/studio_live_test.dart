import "dart:convert";
import "dart:io";

import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/presentor_launcher.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:sqlite3/sqlite3.dart";

class _Slide extends Slide {
  const _Slide();

  @override
  String get id => "Launch";

  @override
  Widget build(BuildContext context) => const Center(child: Text("launch"));

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("intro", (ref) sync* {});
    yield* ref.stage("orbit", (ref) sync* {});
  }
}

const _deck = Deck(title: "Launch", slides: [_Slide()]);

void main() {
  test("a build's define gives each talk its studio settings", () {
    final define = jsonEncode({
      "intro": {
        "Launch/intro": {"hold": 6000},
        "Launch/intro/rise@top": {"at": 500, "volume": 0.5},
      },
    });

    expect(studioFromDefine(define), {
      "intro": Overrides({
        StudioSetting.hold.on("Launch/intro"): 6.seconds,
        StudioSetting.at.on("Launch/intro/rise@top"): 500.ms,
      }),
    }, reason: "every known setting should become an override of its talk");
    expect(
      studioFromDefine(""),
      isEmpty,
      reason: "a run without the define has no settings",
    );
  });

  test("follows a talk's studio.db in the background", () async {
    final folder = Directory.systemTemp.createTempSync("studio_live");
    addTearDown(() => folder.deleteSync(recursive: true));
    final path = "${folder.path}/${StudioStore.file}";

    final live = followStudios(
      {"intro": path},
      start: {
        "intro": Overrides({StudioSetting.hold.on("Launch/intro"): 1.seconds}),
      },
    );
    final intro = live["intro"]!;
    expect(
      intro.value.valueOf<Duration>(StudioSetting.hold, "Launch/intro"),
      1.seconds,
      reason: "the build's values should show until the file is read",
    );
    await _until(() => intro.value == Overrides.none);

    final store = StudioStore.create(path);
    addTearDown(store.close);
    store.write({StudioSetting.hold.on("Launch/intro"): 6.seconds});
    final committed = Stopwatch()..start();
    await _until(
      () =>
          intro.value.valueOf<Duration>(StudioSetting.hold, "Launch/intro") ==
          6.seconds,
    );
    expect(
      committed.elapsed,
      lessThan(100.ms),
      reason: "a committed write should arrive within a few frames",
    );
  });

  test(
    "a refused studio.db is told once and followed once it is fixed",
    () async {
      final folder = Directory.systemTemp.createTempSync("studio_live");
      addTearDown(() => folder.deleteSync(recursive: true));
      final path = "${folder.path}/${StudioStore.file}";
      sqlite3.open(path)
        ..execute("PRAGMA user_version = ${StudioStore.schemaVersion + 1}")
        ..execute("CREATE TABLE later (key TEXT)")
        ..close();
      final told = <String>[];
      final print = debugPrint;
      debugPrint = (message, {wrapWidth}) => told.add(message ?? "");
      addTearDown(() => debugPrint = print);

      final intro = followStudios({"intro": path})["intro"]!;
      await _until(() => told.isNotEmpty);
      await Future<void>.delayed(200.ms);

      expect(told, hasLength(1), reason: "a refused file should be told once");
      expect(
        told.single,
        allOf(contains("intro"), contains("presentor upgrade")),
        reason: "the log should name the talk and the fix",
      );
      final good = "${folder.path}/good.db";
      StudioStore.create(good)
        ..write({StudioSetting.hold.on("Launch/intro"): 6.seconds})
        ..close();
      File(good).renameSync(path);
      await _until(
        () =>
            intro.value.valueOf<Duration>(StudioSetting.hold, "Launch/intro") ==
            6.seconds,
      );
    },
  );

  testWidgets("a started deck plays the studio overrides it follows, live", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final studio = ValueNotifier(
      Overrides({StudioSetting.hold.on("Launch/intro"): 2.seconds}),
    );
    addTearDown(studio.dispose);
    await tester.pumpWidget(
      LauncherApp(talks: const [_deck], studio: {_deck: studio}),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(200.ms);

    Presentation presentation() =>
        tester.widget<Presentation>(find.byType(Presentation));
    expect(
      presentation().overrides.valueOf<Duration>(
        StudioSetting.hold,
        "Launch/intro",
      ),
      2.seconds,
      reason: "the deck should start with the studio's values",
    );

    studio.value = Overrides({
      StudioSetting.hold.on("Launch/intro"): 6.seconds,
    });
    await tester.pump();

    expect(
      presentation().overrides.valueOf<Duration>(
        StudioSetting.hold,
        "Launch/intro",
      ),
      6.seconds,
      reason: "a change in the studio file should reach the open deck",
    );
    await tester.pump(3.seconds);
  });
}

Future<void> _until(bool Function() done) async {
  final deadline = DateTime.now().add(5.seconds);
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) fail("nothing arrived in time");
    await Future<void>.delayed(2.ms);
  }
}
