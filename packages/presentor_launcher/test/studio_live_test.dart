import "dart:convert";
import "dart:io";
import "dart:isolate";

import "package:crypto/crypto.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/presentor_launcher.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio_live_io.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_studio/testing.dart";
import "package:sqlite3/sqlite3.dart";

class _Slide extends Slide {
  const _Slide();

  @override
  String get id => "Launch";

  @override
  Widget build(BuildContext context) => const Center(child: Text("launch"));

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("intro", (ref) sync* {});
    yield ref.stage("orbit", (ref) sync* {});
  }
}

const _deck = Deck(title: "Launch", slides: [_Slide()]);

/// A sound named [name], with a made up hash.
StudioSound _sound(String name) => StudioSound(
  hash: sha256.convert(utf8.encode(name)).toString(),
  name: name,
  format: "wav",
  length: 400.ms,
);

void main() {
  test("a build's define gives each talk its whole studio layer", () {
    final tick = _sound("tick");
    final layer = StudioLayer(
      Overrides({StudioSetting.hold.on("Launch/intro"): 6.seconds}),
      [
        StudioClip(
          id: "bed",
          track: ClipTrack.music,
          key: "Launch/intro",
          sound: TalkSound(tick),
          gain: -6,
        ),
      ],
    );
    final define = jsonEncode({"intro": layer.toJson()});

    expect(studioFromDefine(define), {
      "intro": layer,
    }, reason: "the settings and the clips should both reach the build");
    final unknown = jsonEncode({
      "intro": {
        "settings": {
          "Launch/intro": {"hold": 6000},
          "Launch/intro/rise@top": {"at": 500, "volume": 0.5},
        },
      },
    });
    expect(
      studioFromDefine(unknown)["intro"]!.settings,
      Overrides({
        StudioSetting.hold.on("Launch/intro"): 6.seconds,
        StudioSetting.at.on("Launch/intro/rise@top"): 500.ms,
      }),
      reason: "a setting this Presentor does not know should be left out",
    );
    expect(
      studioFromDefine(""),
      isEmpty,
      reason: "a run without the define has no settings",
    );
  });

  test("the folder of a talk may have any name", () {
    final folders = {"demo": "/work/a, b/talks/demo", "other": "/x=1/other"};
    expect(
      talkFoldersFromDefine(jsonEncode(folders)),
      folders,
      reason: "a comma or an equals sign should not lose a talk",
    );
    expect(
      talkFoldersFromDefine(""),
      isEmpty,
      reason: "a built app knows no folders",
    );
  });

  test("follows a talk's studio.db in the background", () async {
    final folder = Directory.systemTemp.createTempSync("studio_live");
    addTearDown(() => folder.deleteSync(recursive: true));
    final path = "${folder.path}/${StudioStore.file}";

    final live = followStudios(
      {"intro": path},
      start: {
        "intro": StudioLayer(
          Overrides({StudioSetting.hold.on("Launch/intro"): 1.seconds}),
          const [],
        ),
      },
    );
    final intro = live["intro"]!.live;
    expect(
      intro.value.settings.valueOf<Duration>(
        StudioSetting.hold,
        "Launch/intro",
      ),
      1.seconds,
      reason: "the build's values should show until the file is read",
    );
    await _until(() => intro.value == StudioLayer.none);

    final store = StudioStore.create(path);
    addTearDown(store.close);
    store.apply(
      StudioChange([
        RowEdit.cell(StudioSetting.hold.on("Launch/intro"), 6.seconds),
      ]),
    );
    final committed = Stopwatch()..start();
    await _until(
      () =>
          intro.value.settings.valueOf<Duration>(
            StudioSetting.hold,
            "Launch/intro",
          ) ==
          6.seconds,
    );
    expect(
      committed.elapsed,
      lessThan(100.ms),
      reason: "a committed write should arrive within a few frames",
    );
  });

  test(
    "a save in a running app waits for another program that writes",
    () async {
      final folder = Directory.systemTemp.createTempSync("studio_live_lock");
      addTearDown(() => folder.deleteSync(recursive: true));
      final path = "${folder.path}/${StudioStore.file}";
      final store = StudioStore.create(path);
      addTearDown(store.close);
      final other = sqlite3.open(path)..execute("BEGIN IMMEDIATE");
      addTearDown(other.close);

      final hold = StudioSetting.hold.on("Launch/intro");
      final saved = Isolate.run(() {
        final saving = StudioStore.open(path);
        try {
          saving.apply(StudioChange([RowEdit.cell(hold, 6.seconds)]));
        } finally {
          saving.close();
        }
      });
      await Future.any([saved, Future<void>.delayed(1.seconds)]);
      other.execute("COMMIT");
      await saved;

      store.refresh();
      expect(
        store.layer.settings,
        Overrides({hold: 6.seconds}),
        reason: "the save should land once the other program is done",
      );
    },
  );

  test("a take is measured by the owner in the background", () async {
    final folder = Directory.systemTemp.createTempSync("studio_live");
    final files = StudioFiles({"intro": "${folder.path}/${StudioStore.file}"});
    addTearDown(() {
      files.dispose();
      folder.deleteSync(recursive: true);
    });
    final writer = files.writerOf("intro");
    final take = File("${folder.path}/take.wav")
      ..writeAsBytesSync(wavOf(List.filled(48000, 9000), rate: 48000));
    final noWav = File("${folder.path}/take.txt")..writeAsStringSync("no");

    final measuring = writer.measure(take.path, name: "intro take");

    expect(
      measuring,
      isA<Future<StudioSound>>(),
      reason: "the take should be measured away from the UI thread",
    );
    final sound = await measuring;
    expect(
      (sound.name, sound.format, sound.length),
      ("intro take", "wav", 1.seconds),
      reason: "the owner should measure the take as a sound",
    );
    await expectLater(
      writer.measure(noWav.path, name: "no take"),
      throwsFormatException,
      reason: "a file that is no WAV should be told as unreadable",
    );
  });

  test("the studio shows a removal the file skips as the file does, on the "
      "file's own rows", () async {
    final folder = Directory.systemTemp.createTempSync("studio_live_rows");
    addTearDown(() => folder.deleteSync(recursive: true));
    final path = "${folder.path}/${StudioStore.file}";
    final lost = _sound("lost");
    final broken = StudioClip(
      id: "broken",
      track: ClipTrack.sound,
      key: "Launch/intro",
      sound: TalkSound(lost),
    );
    StudioStore.create(path)
      ..apply(StudioChange([RowEdit.clip(broken.id, broken)]))
      ..close();
    sqlite3.open(path)
      ..execute(
        "UPDATE clips SET ${ClipField.cutOut.columnName} = 900 WHERE id = ?",
        [broken.id],
      )
      ..close();
    final files = StudioFiles({"intro": path}, background: false, every: null);
    addTearDown(files.dispose);
    await pumpEventQueue();
    final writer = files.writerOf("intro");
    final events = <StudioFileEvent>[];
    writer.events.listen(events.add);
    final removal = StudioChange([
      RowEdit(StudioTable.sounds, [lost.hash], null),
    ]);

    final shown = writer.rows.apply(removal);
    writer.apply(removal);
    await pumpEventQueue();

    final wrote = events.whereType<StudioFileWrote>().single.applied;
    expect(
      wrote.skipped.edits,
      hasLength(1),
      reason: "Setup: the file skips removing a sound an unreadable clip names",
    );
    expect(
      shown.skipped.edits,
      wrote.skipped.edits,
      reason: "the studio should skip what the file skips",
    );
    expect(
      shown.rows,
      wrote.rows,
      reason:
          "the rows the studio shows the edit on should be the file's own, "
          "with the clip that does not read and the sound it names",
    );
  });

  group("a file that does not read", () {
    late Directory folder;
    late String path;

    setUp(() {
      folder = Directory.systemTemp.createTempSync("studio_live_broken");
      path = "${folder.path}/${StudioStore.file}";
      StudioStore.create(path)
        ..apply(_hold(6.seconds))
        ..close();
    });
    tearDown(() => folder.deleteSync(recursive: true));

    void cutShort() {
      final bytes = File(path).readAsBytesSync();
      File(path).writeAsBytesSync(bytes.sublist(0, bytes.length ~/ 2));
    }

    test("leaves the other talks alone", () async {
      final bad = "${folder.path}/bad.db";
      File(path).copySync(bad);
      sqlite3.open(bad)
        ..execute(
          "INSERT INTO conflicts (table_name, row_key, column_name) "
          "VALUES ('settings', 'oops', 'value')",
        )
        ..close();
      final files = StudioFiles({"bad": bad, "good": path});
      addTearDown(files.dispose);
      final followed = files.followed;

      for (final id in ["bad", "good"]) {
        await _until(() => followed[id]!.live.value.hold == 6.seconds);
        final writer = files.writerOf(id);
        final wrote = writer.events.firstWhere(
          (event) => event is StudioFileWrote,
        );
        writer.apply(_hold(7.seconds));
        await wrote.timeout(
          5.seconds,
          onTimeout: () => fail("$id should still be written"),
        );
      }
    });

    test("comes back from the copy the last session kept", () async {
      final files = StudioFiles(
        {"intro": path},
        background: false,
        every: null,
      );
      addTearDown(files.dispose);
      await pumpEventQueue();
      final before = files.writerOf("intro")..apply(_hold(7.seconds));
      await before.close();
      final writer = files.writerOf("intro");
      final events = <StudioFileEvent>[];
      writer.events.listen(events.add);
      cutShort();

      writer.apply(_hold(8.seconds));
      await pumpEventQueue();
      expect(
        events.whereType<StudioFileFailed>(),
        hasLength(1),
        reason: "an edit on a file that does not read is not written",
      );
      expect(
        writer.broken?.backup,
        isNotNull,
        reason: "the studio should know there is a copy",
      );

      await writer.repair();
      await pumpEventQueue();
      expect(writer.broken, isNull, reason: "the file should read again");
      expect(
        writer.rows.layer.hold,
        7.seconds,
        reason: "the copy should hold what the last session wrote",
      );
    });

    test("starts a new one where no copy was kept", () async {
      File(path).writeAsBytesSync(const []);
      final files = StudioFiles(
        {"intro": path},
        background: false,
        every: null,
      );
      addTearDown(files.dispose);
      await pumpEventQueue();
      final writer = files.writerOf("intro")..apply(_hold(8.seconds));
      await pumpEventQueue();
      expect(
        writer.broken?.reason,
        contains("is empty"),
        reason: "an empty file is no talk without times",
      );
      expect(writer.broken?.backup, isNull, reason: "Setup: nothing was kept");

      await writer.repair();
      writer.apply(_hold(8.seconds));
      await pumpEventQueue();
      expect(
        StudioStore.read(path, (store) => store.layer.hold),
        8.seconds,
        reason: "the next edit should make a new file",
      );
    });
  });

  test("an owner that stops tells every edit it did not write", () async {
    final folder = Directory.systemTemp.createTempSync("studio_live_gone");
    addTearDown(() => folder.deleteSync(recursive: true));
    final path = "${folder.path}/${StudioStore.file}";
    final files = StudioFiles({"intro": path});
    addTearDown(files.dispose);
    final writer = files.writerOf("intro");
    final events = <StudioFileEvent>[];
    writer.events.listen(events.add);
    writer.apply(_hold(6.seconds));
    await _until(() => events.whereType<StudioFileWrote>().isNotEmpty);

    files.kill();
    writer.apply(_hold(7.seconds));
    await _until(() => events.whereType<StudioFileFailed>().isNotEmpty);
    writer.apply(_hold(8.seconds));
    await _until(() => events.whereType<StudioFileFailed>().length == 2);
    expect(
      events.whereType<StudioFileFailed>().map((event) => event.reason),
      everyElement(
        "Studio stopped saving. Close Presentor and open it again before "
        "making more edits.",
      ),
      reason: "the technical reason is only for the log",
    );
    await writer.close().timeout(
      5.seconds,
      onTimeout: () => fail("the studio should still close"),
    );
  });

  test("a gain changed on a sound clip arrives live", () async {
    final folder = Directory.systemTemp.createTempSync("studio_live_gain");
    addTearDown(() => folder.deleteSync(recursive: true));
    final path = "${folder.path}/${StudioStore.file}";
    final tick = _sound("tick");
    final clip = StudioClip(
      id: "tick",
      track: ClipTrack.sound,
      key: "Launch/intro",
      sound: TalkSound(tick),
    );
    final store = StudioStore.create(path)
      ..apply(StudioChange([RowEdit.clip(clip.id, clip)]));
    addTearDown(store.close);

    final intro = followStudios({"intro": path})["intro"]!.live;
    await _until(() => intro.value.clips.length == 1);
    store.apply(StudioChange([RowEdit.clip("tick", clip.copyWith(gain: -6))]));
    final committed = Stopwatch()..start();
    await _until(() => intro.value.clips.single.gain == -6);

    expect(
      committed.elapsed,
      lessThan(100.ms),
      reason:
          "a changed gain should arrive within a few frames, as a hold does",
    );
    expect(
      intro.value.settings,
      Overrides.none,
      reason: "a gain is no setting: only the clip should change",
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

      final intro = followStudios({"intro": path})["intro"]!.live;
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
        ..apply(
          StudioChange([
            RowEdit.cell(StudioSetting.hold.on("Launch/intro"), 6.seconds),
          ]),
        )
        ..close();
      File(good).renameSync(path);
      await _until(
        () =>
            intro.value.settings.valueOf<Duration>(
              StudioSetting.hold,
              "Launch/intro",
            ) ==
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
      StudioLayer(
        Overrides({StudioSetting.hold.on("Launch/intro"): 2.seconds}),
        const [],
      ),
    );
    addTearDown(studio.dispose);
    await tester.pumpWidget(
      LauncherApp(
        talks: const {"talk": _deck},
        studios: {_deck: TalkStudio(studio)},
      ),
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

    studio.value = StudioLayer(
      Overrides({StudioSetting.hold.on("Launch/intro"): 6.seconds}),
      const [],
    );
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

  group("the launcher runs one talk on one path", () {
    const other = Deck(title: "Other", slides: [_Slide()]);
    final talks = {"launch": _deck, "other": other};
    final folders = {"launch": "/talks/launch", "other": "/talks/other"};
    late List<String> followed;

    Map<String, TalkStudio> follow(
      Map<String, String> files, {
      Map<String, StudioLayer> start = const {},
      String? library,
    }) {
      followed = [...files.keys];
      return {
        for (final id in files.keys)
          id: TalkStudio(ValueNotifier(StudioLayer.none)),
      };
    }

    setUp(() => followed = []);

    test("a talk that is not there fails", () {
      expect(
        () => launcherOf(talks, talk: "nope", folders: folders),
        throwsArgumentError,
        reason: "TALK naming no talk should fail, not open an empty picker",
      );
    });

    test("a named talk opens alone, titled as the talk", () {
      final launcher = launcherOf(
        talks,
        talk: "launch",
        folders: folders,
        follow: follow,
      );

      expect(
        launcher.app,
        isA<TalkApp>(),
        reason: "a named talk opens without the picker",
      );
      expect(
        launcher.title,
        "Launch",
        reason: "the window is titled as the talk",
      );
      expect(
        (launcher.app as TalkApp).studio,
        isNotNull,
        reason: "the talk follows its studio file",
      );
      expect(
        followed,
        ["launch"],
        reason:
            "only the talk it runs follows its studio file and opens its studio",
      );
    });

    test("without a talk the picker offers every talk", () {
      final launcher = launcherOf(talks, folders: folders, follow: follow);

      expect(
        launcher.app,
        isA<LauncherApp>(),
        reason: "without a talk the picker opens",
      );
      expect(launcher.title, "Presentor", reason: "titled as the launcher");
      expect(
        (launcher.app as LauncherApp).studios,
        hasLength(2),
        reason: "every talk has one studio value",
      );
    });
  });
}

StudioChange _hold(Duration length) =>
    StudioChange([RowEdit.cell(StudioSetting.hold.on("Launch/intro"), length)]);

extension on StudioLayer {
  Duration? get hold =>
      settings.valueOf<Duration>(StudioSetting.hold, "Launch/intro");
}

Future<void> _until(bool Function() done) async {
  final deadline = DateTime.now().add(5.seconds);
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) fail("nothing arrived in time");
    await Future<void>.delayed(2.ms);
  }
}
