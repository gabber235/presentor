import "dart:convert";
import "dart:io";
import "dart:math";

import "package:crypto/crypto.dart";
import "package:flutter/gestures.dart" show PointerDeviceKind, kSecondaryButton;
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/media_index.dart";
import "package:presentor_launcher/src/studio/sound_search.dart";
import "package:presentor_launcher/src/studio/studio_browser.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_freesound.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio/studio_sound_tile.dart";
import "package:presentor_launcher/src/studio/studio_time.dart";
import "package:presentor_launcher/src/studio_live_io.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_studio/testing.dart";

import "knob_studio.dart" show LiveTime;
import "studio_fakes.dart";

final _height = Signal.constant(0.0, debugLabel: "height");

class _Launch extends Slide {
  const _Launch();

  @override
  String get id => "Launch";

  @override
  Widget build(BuildContext context) => const Center(child: Text("launch"));

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("intro", (ref) sync* {
      yield ref.beat("rise", 1.seconds, (time) => _height(1.0, time));
    });
    yield ref.stage("orbit", (ref) sync* {
      yield ref.beat("drift", 500.ms, (time) => _height(2.0, time));
    });
  }
}

const _driftBeat = "Launch/orbit/drift";

const _deck = Deck(
  title: "Launch",
  slides: [_Launch()],
  designSize: Size(320, 180),
);

/// Audio that plays nothing and remembers what it was asked to play.
/// A sound named [name] that lasts [length], with a made up hash.
StudioSound _sound(String name, Duration length) => StudioSound(
  hash: sha256.convert(utf8.encode(name)).toString(),
  name: name,
  format: "wav",
  length: length,
);

/// The clips of the studio that play [sound] at a fixed time, as an insert
/// at the playhead places them.
extension on StudioController {
  List<StudioClip> placedAtTime(StudioSound sound) => [
    for (final clip in layer.clips)
      if (clip.key == StudioClip.fixed && clip.sound.hash == sound.hash) clip,
  ];
}

/// A talk folder whose studio file plays a narration, a voice take and a
/// tick, with a jingle imported and placed nowhere, beside a library of a
/// whoosh group of two tones.
class _Talk {
  _Talk({this.shared = false})
    : folder = Directory.systemTemp.createTempSync("studio_browser").path {
    _writeLibrary();
    StudioStore.create(db)
      ..apply(
        StudioChange([
          for (final clip in [
            StudioClip(
              track: ClipTrack.voice,
              key: "Launch/intro",
              sound: TalkSound(voice),
            ),
            StudioClip(
              id: "story",
              track: ClipTrack.narration,
              key: "Launch/intro",
              sound: TalkSound(story),
            ),
            StudioClip(
              id: "tick",
              track: ClipTrack.sound,
              key: _driftBeat,
              sound: TalkSound(tick),
            ),
          ])
            RowEdit.clip(clip.id, clip),
          RowEdit.sound(jingle.hash, jingle),
          if (shared) RowEdit.sound(whooshes.first.hash, whooshes.first),
        ]),
      )
      ..close();
    files = StudioFiles(
      {"launch": db},
      library: libraryFile,
      background: false,
      every: null,
    );
  }

  /// Whether the talk holds the library's first whoosh too, and the
  /// library lists that whoosh in a second group, swish.
  final bool shared;

  final String folder;
  late final StudioFiles files;
  final voice = _sound("voice", 1500.ms);
  final story = _sound("story", 65.seconds);
  final tick = _sound("tick", 200.ms);
  final jingle = _sound("jingle", 4.seconds);
  final whooshes = <StudioSound>[];

  String get db => "$folder/studio.db";

  String get libraryFile => "$folder/sounds/${SoundLibrary.file}";

  void _writeLibrary() {
    final sounds = Directory("$folder/sounds")..createSync(recursive: true);
    final edits = <RowEdit>[];
    final audio = <String, String>{};
    for (final (name, hertz) in [("whoosh_a", 300), ("whoosh_b", 500)]) {
      final made = File("$folder/$name.wav")
        ..writeAsBytesSync(
          wavOf([
            for (var i = 0; i < 9600; i++)
              (sin(2 * pi * hertz * i / 48000) * 8000).round(),
          ], rate: 48000),
        );
      final sound = made
          .measuredWav(name: name)
          .withCredits(source: "own", license: "CC0-1.0", author: "test");
      whooshes.add(sound);
      edits.addAll([
        RowEdit.sound(sound.hash, sound),
        RowEdit.group("whoosh", sound.hash),
        if (shared && whooshes.length == 1) RowEdit.group("swish", sound.hash),
      ]);
      audio[sound.hash] = made.path;
    }
    StudioStore.create(libraryFile, schema: StudioSchema.library)
      ..apply(StudioChange(edits, audio: audio), folder: sounds.path)
      ..close();
  }

  final audio = RecordingStudioAudio();

  /// The files the studio was asked to play as a preview, and their gains.
  final previews = <String>[];
  final gains = <double>[];

  /// What of the talk played with each of [previews].
  final backdrops = <StudioBackdrop?>[];

  StudioController studio() => StudioController(
    deck: _deck,
    session: StudioSession(
      readAudio: (path) async => File(path).measuredWav(name: "download"),
      previewFile: (path, from, length, gain, talk) async {
        previews.add(path);
        gains.add(gain);
        backdrops.add(talk);
      },
      previewStream: (bytes, length, gain, talk) async => gains.add(gain),
      file: files.writerOf("launch"),
      audio: audio,
      recorder: const SilentRecorder(),
    ),
  );

  void delete() {
    files.dispose();
    Directory(folder).deleteSync(recursive: true);
  }
}

/// A Freesound that reaches no network: its search finds one CC0 chime,
/// whose preview is a short tone, and it remembers what it was asked.
class _Freesound implements FreesoundTransport {
  _Freesound(this._folder);

  final String _folder;
  final asked = <Uri>[];

  @override
  String? get apiKey => "made-up-key";

  @override
  Future<Uint8List> get(
    Uri uri, {
    required int maxBytes,
    Map<String, String> headers = const {},
  }) async {
    asked.add(uri);
    if (!uri.path.startsWith("/apiv2/")) {
      return wavOf([
        for (var i = 0; i < 4800; i++) (sin(i / 5) * 7000).round(),
      ], rate: 48000);
    }
    return utf8.encode(
      jsonEncode({
        "results": [
          {
            "id": 7,
            "name": "Chime",
            "username": "maker",
            "license": "http://creativecommons.org/publicdomain/zero/1.0/",
            "duration": 0.1,
            "previews": {
              "preview-hq-mp3": "https://cdn.freesound.org/previews/7-hq.mp3",
            },
          },
        ],
      }),
    );
  }

  @override
  Future<({int? size, Stream<Uint8List> bytes})> open(
    Uri uri, {
    required int maxBytes,
    int from = 0,
  }) async {
    final all = await get(uri, maxBytes: maxBytes);
    return (size: all.length, bytes: Stream.value(all.sublist(from)));
  }

  @override
  Future<String> writeTemp(String name, List<int> bytes) async =>
      (File("$_folder/$name")..writeAsBytesSync(bytes)).path;

  @override
  Future<void> discard(String path) async => File(path).deleteSync();
}

Finder _row(StudioSound sound) =>
    find.byKey(ValueKey("browser:sound:${sound.hash}"));

/// The track menu of the insert button while it says [track].
Finder _insertsOn(String track) => find.descendant(
  of: _key("browser:track"),
  matching: find.text("To $track"),
);

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  late _Talk talk;
  late StudioController studio;
  late int imports;
  late List<StudioSound> dropped;
  late List<LogicalKeyboardKey> leaked;
  late FocusNode around;

  setUp(() {
    talk = _Talk();
    studio = talk.studio();
    imports = 0;
    dropped = [];
    leaked = [];
    around = FocusNode(debugLabel: "studio");
  });
  tearDown(() {
    around.dispose();
    studio.dispose();
    talk.delete();
  });

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(280, 480),
    FreesoundTransport? freesound,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Focus(
          focusNode: around,
          onKeyEvent: (node, event) {
            if (event is KeyDownEvent) leaked.add(event.logicalKey);
            return KeyEventResult.handled;
          },
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: size.width,
                height: size.height,
                child: StudioBrowser(
                  studio: studio,
                  onImport: () => imports++,
                  freesound: freesound,
                  ideas: (_) async => const [],
                ),
              ),
              Expanded(
                child: DragTarget<StudioSound>(
                  onAcceptWithDetails: (details) => dropped.add(details.data),
                  builder: (context, candidates, rejected) =>
                      const SizedBox.expand(key: ValueKey("timeline")),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets(
    "Media filters and returns a marked library source without placing it",
    (tester) async {
      await open(tester);
      final sound = talk.whooshes.first;
      studio.markSource(sound, 20.ms, 120.ms);
      await tester.tap(_key("browser:media"));
      await tester.pumpAndSettle();
      await tester.enterText(
        find
            .descendant(
              of: find.byType(Dialog),
              matching: find.byType(TextField),
            )
            .first,
        "whoosh",
      );
      await tester.pump();
      expect(
        _key("media:row:${talk.jingle.hash}"),
        findsNothing,
        reason: "Unrelated files should be filtered out",
      );
      await tester.tap(_key("media:row:${sound.hash}"));
      await tester.pumpAndSettle();
      expect(
        find.text("Auto sound   /   whoosh"),
        findsOneWidget,
        reason: "Cue membership should remain visible independently of tags",
      );
      await tester.tap(find.byTooltip("Recording options"));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Show in sidebar"));
      await tester.pumpAndSettle();
      expect(
        _key("browser:wave:${sound.hash}"),
        findsOneWidget,
        reason: "The library tab should reveal the chosen source",
      );
      expect(studio.sourceRange(sound), (
        start: 20.ms,
        end: 120.ms,
      ), reason: "The sidebar should reuse the selected interval");
      expect(
        studio.placedAtTime(sound),
        isEmpty,
        reason: "Browsing must not place a clip",
      );
    },
  );

  testWidgets("Media inserts only the marked interval on the chosen track", (
    tester,
  ) async {
    await open(tester);
    final sound = talk.jingle;
    studio.markSource(sound, 100.ms, 800.ms);
    await tester.tap(_key("browser:media"));
    await tester.pumpAndSettle();
    await tester.tap(_key("media:row:${sound.hash}"));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip("Choose destination track"));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Music").last);
    await tester.pumpAndSettle();
    await tester.tap(_key("media:insert"));
    await tester.pumpAndSettle();
    final clip = studio.placedAtTime(sound).single;
    expect(
      clip.track,
      ClipTrack.music,
      reason: "The destination menu should override the default",
    );
    expect(
      (clip.cutIn, clip.cutOut),
      (100.ms, 800.ms),
      reason: "Direct insertion should respect both source marks",
    );
    expect(
      clip.offset,
      studio.playhead,
      reason: "The clip should start at the playhead",
    );
  });

  testWidgets("Media sorts by duration and auditions the keyboard selection", (
    tester,
  ) async {
    await open(tester);
    await tester.tap(_key("browser:media"));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Length"));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(_key("media:row:${talk.tick.hash}")).dy,
      lessThan(tester.getTopLeft(_key("media:row:${talk.jingle.hash}")).dy),
      reason: "Short effects should come before the four second jingle",
    );
    await tester.tap(_key("media:row:${talk.voice.hash}"));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(
      studio.auditioning?.hash,
      talk.jingle.hash,
      reason: "The next longer source should play without placing it",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(
      studio.auditioning,
      isNull,
      reason: "Space should stop the audition",
    );
    await tester.tap(find.byTooltip("Close Media"));
    await tester.pumpAndSettle();
  });

  for (final (how, end, isKept)
      in <(String, Future<void> Function(WidgetTester), bool)>[
        ("that Studio closes around", (_) async {}, true),
        ("just saved", (tester) => tester.tap(find.text("Save")), true),
        ("just canceled", (tester) => tester.tap(find.text("Cancel")), false),
      ]) {
    testWidgets("Tags in a window $how are ${isKept ? "saved" : "gone"}", (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await open(tester);
      final labels = File(
        "${studio.session.file.folders.library}/media/${talk.jingle.hash}.json",
      );
      await tester.tap(_key("browser:media"));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Select"));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: _key("media:row:${talk.jingle.hash}"),
          matching: find.byType(Checkbox),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text("Add tags"));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(EditableText),
        ),
        "bright",
      );
      await end(tester);
      await tester.pump(40.ms);
      final isFree = await tester.live(studio.settle());
      expect(isFree, isTrue, reason: "There is nothing to ask");
      expect(
        labels.existsSync() && labels.readAsStringSync().contains("bright"),
        isKept,
        reason: "It should end as the presenter ended it",
      );
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing, reason: "It is answered");
    });
  }

  testWidgets("Tags that are not saved name their files and stay selected", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await open(tester);
    final labels = "${studio.session.file.folders.library}/media";
    final blocked = Directory("$labels/${talk.jingle.hash}.json")
      ..createSync(recursive: true);
    await tester.tap(_key("browser:media"));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Select"));
    await tester.pumpAndSettle();
    for (final sound in [talk.jingle, talk.tick]) {
      await tester.tap(
        find.descendant(
          of: _key("media:row:${sound.hash}"),
          matching: find.byType(Checkbox),
        ),
      );
    }
    await tester.pumpAndSettle();
    Future<void> addTag() async {
      await tester.tap(find.text("Add tags"));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(EditableText),
        ),
        "bright",
      );
      await tester.tap(find.text("Save"));
      for (var turn = 0; turn < 30; turn++) {
        await tester.pump(20.ms);
        await tester.runAsync(() => Future<void>.delayed(5.ms));
      }
      await tester.pumpAndSettle();
    }

    await addTag();
    expect(
      tester.widget<Text>(_key("media:error")).data,
      startsWith("Saved 1. Not saved: ${talk.jingle.name}."),
      reason: "the presenter should read which file still needs its tag",
    );
    expect(
      find.text("1 selected"),
      findsOneWidget,
      reason: "only the file that was not saved should stay selected",
    );
    blocked.deleteSync();
    await addTag();
    expect(
      _key("media:error"),
      findsNothing,
      reason: "a retry that works should take the old error away",
    );
    expect(
      File(blocked.path).readAsStringSync(),
      contains("bright"),
      reason: "the retry should save the tag",
    );
  });

  test("a length reads in its shortest unit", () {
    expect(
      [200.ms, 1.seconds, 1500.ms, 65.seconds].map((d) => d.browserLabel),
      ["200ms", "1s", "1.5s", "1:05"],
      reason: "lengths should read as milliseconds, seconds, then minutes",
    );
  });

  test("lengths down a list share their unit", () {
    expect(
      [
        20.ms,
        200.ms,
        1.seconds,
        17.1.seconds,
        65.seconds,
      ].map((d) => d.listLabel),
      ["0.1s", "0.2s", "1.0s", "17.1s", "1:05"],
      reason: "lengths under a minute should all read in tenths of a second",
    );
  });

  test("a sound's title drops what only its file needs", () {
    expect(
      [
        "whoosh_med_high.wav",
        "Pen whoosh 1 .WAV",
        "v2.5 pop",
        ".wav",
      ].map(audioTitle),
      ["Whoosh med high", "Pen whoosh 1", "V2.5 pop", ".wav"],
      reason: "the format and underscores should go, the words should stay",
    );
  });

  testWidgets("a long name keeps the number at its end", (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(width: 90, child: SoundTitle("Powerful whooshes 12")),
        ),
      ),
    );
    expect(
      find.text(" 12"),
      findsOneWidget,
      reason: "the number that tells variants apart should not be cut",
    );
    expect(
      tester.getRect(find.text(" 12")).right,
      lessThanOrEqualTo(90),
      reason: "the number should stand within the room of the name",
    );
  });

  testWidgets("the chosen row stands clear of the dock and the heading", (
    tester,
  ) async {
    await open(tester, size: const Size(300, 470));
    await tester.tap(_row(talk.story));
    await tester.pumpAndSettle();
    final edge = tester.getRect(_key("browser:editor:play")).top;
    for (final (key, sounds) in [
      (LogicalKeyboardKey.arrowDown, [talk.voice, talk.tick, talk.jingle]),
      (LogicalKeyboardKey.arrowUp, [talk.tick, talk.voice, talk.story]),
    ]) {
      for (final sound in sounds) {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
        final row = tester.getRect(_row(sound));
        final search = tester.getRect(_key("browser:search"));
        expect(
          row.top >= search.bottom + 28 && row.bottom <= edge,
          isTrue,
          reason: "the arrows should bring all of a row into view",
        );
      }
    }
  });

  testWidgets("a group's heading stays while its sounds scroll", (
    tester,
  ) async {
    await open(tester, size: const Size(240, 470));
    await tester.tap(_row(talk.story));
    await tester.pumpAndSettle();
    final heading = find.descendant(
      of: _key("browser:group:talk:Narration"),
      matching: find.text("Narration"),
    );
    final before = tester.getRect(heading);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -20));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(heading),
      before,
      reason: "the heading should say which group the rows under it are of",
    );
  });

  testWidgets("a row keeps its place while its sound is chosen", (
    tester,
  ) async {
    await open(tester);
    await tester.tap(_key("browser:tab:library"));
    await tester.pump();
    final below = tester.getTopLeft(_row(talk.whooshes.last));
    await tester.tap(_row(talk.whooshes.first));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(_row(talk.whooshes.last)),
      below,
      reason: "choosing a sound should not move the play buttons below it",
    );
  });

  testWidgets("the dock names the chosen sound and plays it", (tester) async {
    await open(tester);
    await tester.tap(_key("browser:tab:library"));
    await tester.pump();
    final sound = talk.whooshes.first;
    await tester.tap(_row(sound));
    await tester.pumpAndSettle();
    expect(
      find.text(audioTitle(sound.name)),
      findsNWidgets(2),
      reason: "the dock should name the sound its row names",
    );
    await tester.tap(_key("browser:editor:play"));
    await tester.pump();
    expect(
      studio.auditioning,
      sound,
      reason: "the dock's button should play the chosen sound",
    );
    await tester.tap(_key("browser:editor:play"));
    await tester.pumpAndSettle();
    expect(
      studio.auditioning,
      isNull,
      reason: "the dock's button should stop the sound again",
    );
  });

  testWidgets("the dock folds to its name and stays folded", (tester) async {
    await open(tester);
    await tester.tap(_key("browser:tab:library"));
    await tester.pump();
    await tester.tap(_row(talk.whooshes.first));
    await tester.pumpAndSettle();
    await tester.tap(_key("browser:editor:fold"));
    await tester.pumpAndSettle();
    await tester.tap(_row(talk.whooshes.last));
    await tester.pumpAndSettle();
    expect(
      _key("browser:wave:${talk.whooshes.last.hash}"),
      findsNothing,
      reason: "a folded dock should leave the room to the list",
    );
    expect(
      _key("browser:editor:play"),
      findsOneWidget,
      reason: "a folded dock should still name and play the sound",
    );
    await tester.tap(_key("browser:editor:fold"));
    await tester.pumpAndSettle();
    expect(
      _key("browser:wave:${talk.whooshes.last.hash}"),
      findsOneWidget,
      reason: "the dock should open again",
    );
  });

  testWidgets("a handle at the end of an unmarked source trims it", (
    tester,
  ) async {
    await open(tester);
    await tester.tap(_key("browser:tab:library"));
    await tester.pump();
    final sound = talk.whooshes.first;
    await tester.tap(_row(sound));
    await tester.pumpAndSettle();
    final wave = tester.getRect(_key("browser:wave:${sound.hash}"));
    await tester.dragFrom(
      wave.centerLeft + const Offset(1, 0),
      Offset(wave.width * .25, 0),
    );
    await tester.pumpAndSettle();
    final range = studio.sourceRange(sound);
    expect(
      range?.end,
      sound.length,
      reason: "dragging the start handle should keep the end",
    );
    expect(
      range?.start.inMilliseconds,
      closeTo(sound.length.inMilliseconds / 4, 2),
      reason: "the start should follow the handle",
    );
  });

  testWidgets("the talk's audio is grouped by the track that plays it, with "
      "an import no clip plays under Unused", (tester) async {
    await open(tester);

    for (final title in ["Narration", "Voice", "Sounds", "Unused"]) {
      expect(
        _key("browser:group:talk:$title"),
        findsOneWidget,
        reason: "the talk should show its $title group",
      );
    }
    expect(
      _key("browser:group:talk:Music"),
      findsNothing,
      reason: "a track that plays nothing should show no group",
    );
    expect(
      find.descendant(
        of: _key("browser:group:talk:Unused"),
        matching: _row(talk.jingle),
      ),
      findsOneWidget,
      reason: "the import no clip plays should be listed under Unused",
    );
    expect(
      find.descendant(
        of: _key("browser:group:talk:Narration"),
        matching: _row(talk.story),
      ),
      findsOneWidget,
      reason: "the narration should be listed under its track",
    );
    expect(
      _key("browser:used:${talk.tick.hash}"),
      findsNothing,
      reason: "the group already says which track plays the sound",
    );
    expect(
      _key("browser:used:${talk.jingle.hash}"),
      findsNothing,
      reason: "a sound no clip plays should carry no usage check",
    );
    expect(
      find.text("1:05"),
      findsOneWidget,
      reason: "each sound should show its length",
    );
    expect(
      find.text("Online"),
      findsNothing,
      reason: "the browser should offer only sources that exist",
    );
  });

  testWidgets("a press on a sound's waveform plays on from there", (
    tester,
  ) async {
    await open(tester);
    await tester.tap(_row(talk.jingle));
    await tester.pumpAndSettle();
    final wave = tester.getRect(_key("browser:wave:${talk.jingle.hash}"));
    Future<({Duration from, Duration plays})> press(double part) async {
      await tester.tapAt(wave.centerLeft + Offset(wave.width * part, 0));
      await tester.pump();
      final mix = talk.audio.played.last.single;
      return (from: mix.seek, plays: mix.plays);
    }

    expect(await press(.25), (
      from: 1.seconds,
      plays: 3.seconds,
    ), reason: "a quarter in, the four second sound should play its rest");
    expect(await press(.5), (
      from: 2.seconds,
      plays: 2.seconds,
    ), reason: "a press while it plays should jump on");
    studio.markSource(talk.jingle, 1.seconds, 3.seconds);
    expect(await press(.5), (
      from: 2.seconds,
      plays: 1.seconds,
    ), reason: "inside the marks it should stop at their end");
    expect(await press(.875), (
      from: 3500.ms,
      plays: 500.ms,
    ), reason: "outside the marks it should play to the sound's own end");
    studio.stopPreview();
    await tester.pumpAndSettle();
  });

  testWidgets("the selected library waveform auditions without inserting", (
    tester,
  ) async {
    await open(tester);
    await tester.tap(_key("browser:tab:library"));
    await tester.pump();
    final sound = talk.whooshes.first;
    await tester.tap(_row(sound));
    await tester.pumpAndSettle();
    expect(
      talk.audio.played,
      isEmpty,
      reason: "Selecting a source should stay silent",
    );
    await tester.tap(_key("browser:wave:${sound.hash}"));
    await tester.pump();
    expect(
      talk.audio.played.single.single.placed.sound.hash,
      sound.hash,
      reason: "The waveform should preview just the chosen file",
    );
    expect(
      studio.placedAtTime(sound),
      isEmpty,
      reason: "Listening should leave the talk intact",
    );
    await tester.tap(_key("browser:wave:${sound.hash}"));
    await tester.pump();
    expect(
      studio.auditioning?.hash,
      sound.hash,
      reason: "A second waveform click should jump, not stop",
    );
    await tester.tap(_key("browser:editor:play"));
    await tester.pump();
    expect(
      studio.auditioning,
      isNull,
      reason: "The play button should stop playback",
    );
  });

  testWidgets(
    "a library variation previews and inserts just the marked samples",
    (tester) async {
      await open(tester);
      await tester.tap(_key("browser:tab:library"));
      await tester.pump();
      final sound = talk.whooshes.first;
      await tester.tap(_row(sound));
      await tester.pumpAndSettle();
      final wave = _key("browser:wave:${sound.hash}");
      final rect = tester.getRect(wave);
      final drag = await tester.startGesture(
        rect.centerRight - Offset(rect.width * .25, 0),
      );
      await tester.pump(900.ms);
      await drag.moveBy(Offset(-rect.width * .5, 0));
      await tester.pump();
      await drag.up();
      await tester.pumpAndSettle();
      expect(studio.sourceRange(sound), (
        start: 50.ms,
        end: 150.ms,
      ), reason: "A reverse drag should select the middle half of the source");
      final adjust = await tester.startGesture(
        rect.centerLeft + Offset(rect.width * .25, 0),
      );
      await adjust.moveBy(Offset(rect.width * .2, 0));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await adjust.up();
      await tester.pumpAndSettle();
      expect(
        studio.sourceRange(sound)?.start,
        50.ms,
        reason: "Escape should discard a source edge drag",
      );
      await tester.tap(wave);
      await tester.pump();
      final preview = talk.audio.played.single.single;
      expect(
        preview.seek,
        50.ms,
        reason: "Listen starts at the marked source sample",
      );
      expect(preview.plays, 100.ms, reason: "The preview stops at Out");
      await tester.pump(200.ms);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      final clip = studio.placedAtTime(sound).single;
      expect(
        (clip.cutIn, clip.cutOut),
        (50.ms, 150.ms),
        reason: "A copied library sound should keep the selected variation",
      );
      await tester.tap(find.byTooltip("Clear source marks (Alt I)"));
      await tester.pumpAndSettle();
      expect(
        studio.sourceRange(sound),
        isNull,
        reason: "Clearing marks should restore normal insertion",
      );
      expect(
        studio.placedAtTime(sound).single.cutIn,
        50.ms,
        reason: "Clearing source marks cannot modify the earlier placement",
      );
    },
  );

  testWidgets(
    "source shortcuts and precise fields leave the talk range alone",
    (tester) async {
      await open(tester);
      await tester.tap(_row(talk.story));
      await tester.pumpAndSettle();
      final rect = tester.getRect(_key("browser:wave:${talk.story.hash}"));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: rect.center);
      await mouse.moveTo(rect.centerLeft + Offset(rect.width * .2, 0));
      await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
      await tester.pump();
      await mouse.moveTo(rect.centerLeft + Offset(rect.width * .8, 0));
      await tester.sendKeyEvent(LogicalKeyboardKey.keyO);
      await tester.pump();
      await mouse.removePointer();
      expect(studio.sourceRange(talk.story), (
        start: 13.seconds,
        end: 52.seconds,
      ), reason: "I and O use the source clock under the mouse");
      expect(
        leaked,
        isEmpty,
        reason: "Source marks must consume timeline shortcuts",
      );
      await tester.tap(find.byTooltip("Edit source In"));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), "00:14.123");
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(
        studio.sourceRange(talk.story)?.start,
        14123.ms,
        reason: "Long takes should accept millisecond precision",
      );
    },
  );

  testWidgets("the library tab shows the folder's groups", (tester) async {
    await open(tester);
    await tester.tap(_key("browser:tab:library"));
    await tester.pump();

    expect(
      _key("browser:group:library:whoosh"),
      findsOneWidget,
      reason: "the library should show its whoosh group",
    );
    for (final whoosh in talk.whooshes) {
      expect(
        _row(whoosh),
        findsOneWidget,
        reason: "${whoosh.name} should be listed in its group",
      );
    }
    expect(
      _row(talk.tick),
      findsNothing,
      reason: "the library tab should not list the talk's audio",
    );
  });

  testWidgets("a search looks through the talk and the library at once", (
    tester,
  ) async {
    await open(tester);
    await tester.enterText(_key("browser:search"), "WHO");
    await tester.pump();

    expect(
      _row(talk.whooshes.first),
      findsOneWidget,
      reason: "a search from the talk tab should find a library sound",
    );
    expect(
      find.text("Library: Whoosh"),
      findsOneWidget,
      reason: "a found group should say which source it is of",
    );
    expect(
      _row(talk.tick),
      findsNothing,
      reason: "a sound whose name lacks the search should be left out",
    );

    await tester.tap(find.byTooltip("Clear search"));
    await tester.pumpAndSettle();
    expect(
      _row(talk.tick),
      findsOneWidget,
      reason: "Clearing a cross library search should return to the active tab",
    );
    await tester.enterText(_key("browser:search"), "nothing like it");
    await tester.pump();
    expect(
      find.text("No matches"),
      findsOneWidget,
      reason: "a search that finds nothing should say so",
    );
  });

  testWidgets("a search finds a sound by a tag it got in Media", (
    tester,
  ) async {
    final labels = "${studio.session.file.folders.library}/media";
    File("$labels/${talk.jingle.hash}.json")
      ..createSync(recursive: true)
      ..writeAsStringSync(jsonEncode(const MediaLabels(tags: {"sunrise"})));
    await open(tester);
    await tester.enterText(_key("browser:search"), "sunrise");
    await tester.pump();
    expect(
      _row(talk.jingle),
      findsOneWidget,
      reason: "a tag should lead to its sound wherever Studio lists sounds",
    );
  });

  testWidgets("typing in the search reaches no shortcut around the browser", (
    tester,
  ) async {
    await open(tester);
    await tester.tap(_key("browser:search"));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS, character: "s");
    await tester.sendKeyEvent(LogicalKeyboardKey.space, character: " ");

    expect(
      leaked,
      isEmpty,
      reason: "a typed letter or space should not close or play the studio",
    );
  });

  testWidgets("a click chooses a sound without touching the inspector, and "
      "the button adds it at the playhead on its own track", (tester) async {
    await open(tester);
    expect(
      _key("browser:insert"),
      findsNothing,
      reason: "Placement controls appear only after choosing a source",
    );
    await tester.tap(_row(talk.tick));
    await tester.pump();
    expect(
      studio.selected,
      isNull,
      reason: "choosing in the browser should leave the inspector alone",
    );
    expect(
      _insertsOn("Sounds"),
      findsOneWidget,
      reason: "the button should name the track the sound already plays on",
    );

    await tester.tap(_key("browser:insert"));
    await tester.pump();
    final placed = studio.placedAtTime(talk.tick);
    expect(placed.map((clip) => clip.track), [
      ClipTrack.sound,
    ], reason: "the button should add the chosen sound to its own track");
    expect(
      placed.single.offset,
      studio.playhead,
      reason: "the button should add the chosen sound at the playhead",
    );
  });

  testWidgets("the track menu sends the chosen sound to another track", (
    tester,
  ) async {
    await open(tester);
    await tester.tap(_row(talk.jingle));
    await tester.pump();
    await tester.tap(_key("browser:track"));
    await tester.pumpAndSettle();
    expect(
      _key("browser:track:voice"),
      findsNothing,
      reason: "a stage's voice take is no track to add at a time to",
    );
    await tester.tap(_key("browser:track:music"));
    await tester.pumpAndSettle();

    expect(
      studio.placedAtTime(talk.jingle),
      isEmpty,
      reason: "choosing a track should add nothing yet",
    );
    await tester.tap(_key("browser:insert"));
    await tester.pump();
    expect(studio.placedAtTime(talk.jingle).map((clip) => clip.track), [
      ClipTrack.music,
    ], reason: "the button should add to the track its menu chose");

    await tester.tap(_row(talk.tick));
    await tester.pump();
    expect(
      _insertsOn("Sounds"),
      findsOneWidget,
      reason: "another sound should go back to its own track",
    );
  });

  testWidgets("the play button of a sound auditions it", (tester) async {
    await open(tester);
    await tester.tap(_key("browser:audition:${talk.jingle.hash}"));
    await tester.pump();

    expect(
      [
        for (final plays in talk.audio.played)
          [for (final play in plays) play.placed.sound.hash],
      ],
      [
        [talk.jingle.hash],
      ],
      reason: "the play button should play its sound alone",
    );
    expect(
      studio.placedAtTime(talk.jingle),
      isEmpty,
      reason: "an audition should add nothing to the timeline",
    );
    await tester.tap(_key("browser:audition:${talk.jingle.hash}"));
    await tester.pump();
    expect(
      studio.auditioning,
      isNull,
      reason: "A second click stops the preview",
    );
  });

  testWidgets("a secondary click offers an audition and every track a sound "
      "can be added to", (tester) async {
    await open(tester);
    await tester.tap(_row(talk.jingle), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    for (final track in insertTracks) {
      expect(
        _key("browser:menu:${track.name}"),
        findsOneWidget,
        reason: "the menu should offer the ${track.label} track",
      );
    }
    await tester.tap(_key("browser:menu:narration"));
    await tester.pumpAndSettle();
    expect(studio.placedAtTime(talk.jingle).map((clip) => clip.track), [
      ClipTrack.narration,
    ], reason: "a track of the menu should add the sound there");

    await tester.tap(_row(talk.jingle), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(_key("browser:menu:audition"));
    await tester.pumpAndSettle();
    expect(
      talk.audio.played.last.single.placed.sound.hash,
      talk.jingle.hash,
      reason: "the menu's audition should play the sound",
    );
    await tester.pump(8.seconds);
    expect(
      studio.auditioning,
      isNull,
      reason: "The preview stops when playback ends",
    );
  });

  testWidgets("a long sound of the talk is heard to its end", (tester) async {
    await open(tester);
    studio.audition(talk.story);
    await tester.pump();
    expect(
      talk.audio.played.last.single.plays,
      talk.story.length,
      reason: "all of the sound should be asked for",
    );
    await tester.pump(64.seconds);
    expect(
      studio.auditioning,
      isNotNull,
      reason: "it should still be heard a second before its end",
    );
    await tester.pump(2.seconds);
    expect(
      studio.auditioning,
      isNull,
      reason: "it should end when the sound does",
    );
  });

  testWidgets("the arrows choose and Enter adds at the playhead, a voice "
      "take as narration", (tester) async {
    await open(tester);
    await tester.tap(_row(talk.story));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(
      _insertsOn("Narration"),
      findsOneWidget,
      reason: "a stage's voice take should be offered as narration",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();

    expect(studio.placedAtTime(talk.voice).map((clip) => clip.track), [
      ClipTrack.narration,
    ], reason: "Down should choose the next sound and Enter should add it");

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(leaked, [
      LogicalKeyboardKey.space,
    ], reason: "Space on the list should still reach the studio's playback");
  });

  testWidgets("a sound drags out of the browser as its StudioSound", (
    tester,
  ) async {
    await open(tester);
    await tester.drag(
      _row(talk.jingle),
      tester.getCenter(_key("timeline")) - tester.getCenter(_row(talk.jingle)),
    );
    await tester.pump();

    expect(dropped.map((sound) => sound.hash), [
      talk.jingle.hash,
    ], reason: "a drop target should be handed the dragged sound");
    expect(
      studio.placedAtTime(talk.jingle),
      isEmpty,
      reason: "the browser should leave the drop to its target",
    );
  });

  testWidgets("a group folds away and opens again", (tester) async {
    await open(tester);
    final header = find.descendant(
      of: _key("browser:group:talk:Sounds"),
      matching: find.text("Sounds"),
    );
    await tester.tap(header);
    await tester.pump();
    expect(
      _row(talk.tick),
      findsNothing,
      reason: "a folded group should hide its sounds",
    );
    await tester.tap(header);
    await tester.pump();
    expect(
      _row(talk.tick),
      findsOneWidget,
      reason: "an opened group should show its sounds again",
    );
  });

  testWidgets("the import button asks for audio files", (tester) async {
    await open(tester);
    await tester.tap(_key("browser:import"));

    expect(imports, 1, reason: "the import button should call onImport");
  });

  Finder chosenRows() => find.byWidgetPredicate(
    (widget) =>
        widget is Semantics &&
        (widget.properties.selected ?? false) &&
        widget.properties.label != null,
  );

  testWidgets("Backspace and Delete on the list reach no shortcut around the "
      "browser", (tester) async {
    await open(tester);
    await tester.tap(_row(talk.tick));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);

    expect(
      leaked,
      isEmpty,
      reason: "a delete key on a browser row should not delete a clip",
    );
    expect(
      _row(talk.tick),
      findsOneWidget,
      reason: "a delete key should leave the chosen sound in the browser",
    );
  });

  group("with a sound the talk and two library groups share", () {
    setUp(() {
      studio.dispose();
      talk.delete();
      talk = _Talk(shared: true);
      studio = talk.studio();
    });

    testWidgets("a sound listed in several groups is chosen one row at a time "
        "and the arrows walk past it", (tester) async {
      await open(tester);
      await tester.enterText(_key("browser:search"), "whoosh");
      await tester.pump();
      final shared = _row(talk.whooshes.first);
      expect(
        shared,
        findsNWidgets(3),
        reason:
            "the shared whoosh should be listed for the talk and for both "
            "library groups",
      );

      await tester.tap(shared.first);
      await tester.pump();
      expect(
        chosenRows(),
        findsOneWidget,
        reason: "choosing one row should not highlight its sound elsewhere",
      );

      for (var step = 0; step < 3; step++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
      }
      expect(
        tester.widget<Semantics>(chosenRows()).properties.label,
        startsWith(talk.whooshes.last.name),
        reason: "Down should walk past every row of the shared sound",
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(
        find.descendant(
          of: _key("browser:group:library:whoosh"),
          matching: chosenRows(),
        ),
        findsOneWidget,
        reason: "Up should choose the row above, in the same group",
      );
    });
  });

  testWidgets("the keys are the studio's again after a drop, an insert and "
      "leaving the search", (tester) async {
    await open(tester);
    await tester.tap(_row(talk.jingle));
    await tester.pumpAndSettle();
    expect(
      around.hasPrimaryFocus,
      isFalse,
      reason: "a chosen row should hold the keys for the arrows",
    );

    await tester.drag(
      _row(talk.jingle),
      tester.getCenter(_key("timeline")) - tester.getCenter(_row(talk.jingle)),
    );
    await tester.pump();
    expect(
      around.hasPrimaryFocus,
      isTrue,
      reason: "after a drop the keys should act on the timeline",
    );

    await tester.tap(_row(talk.jingle));
    await tester.pump();
    await tester.tap(_key("browser:insert"));
    await tester.pump();
    expect(
      around.hasPrimaryFocus,
      isTrue,
      reason: "after an insert the keys should act on the placed clip",
    );

    await tester.tap(_key("browser:search"));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(
      around.hasPrimaryFocus,
      isTrue,
      reason: "Escape in an empty search should leave the search",
    );
    expect(
      leaked,
      isEmpty,
      reason: "leaving the search should not clear the studio's selection",
    );
  });

  testWidgets("Enter in the search moves to the first match", (tester) async {
    await open(tester);
    await tester.enterText(_key("browser:search"), "jing");
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();

    expect(
      studio.placedAtTime(talk.jingle),
      hasLength(1),
      reason: "Enter twice should choose the first match and then add it",
    );
  });

  testWidgets("the list is not drawn again while the playhead moves", (
    tester,
  ) async {
    await open(tester);
    final before = tester.widget(_row(talk.tick));
    studio.seek(400.ms, sound: false);
    await tester.pump();

    expect(
      tester.widget(_row(talk.tick)),
      same(before),
      reason: "a playhead move should leave the rows as they were built",
    );
  });

  testWidgets("a narrow, low panel keeps the chosen row in view above the "
      "insert button", (tester) async {
    await open(tester, size: const Size(240, 220));
    await tester.tap(_row(talk.story));
    await tester.pump();
    for (var step = 0; step < 3; step++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(
      tester.takeException(),
      isNull,
      reason: "the browser should fit 240 by 220 without overflowing",
    );
    final row = tester.getRect(_row(talk.jingle));
    final bar = tester.getRect(_key("browser:insert"));
    final search = tester.getRect(_key("browser:search"));
    expect(
      row.top >= search.bottom && row.bottom <= bar.top,
      isTrue,
      reason: "the last sound, chosen by the arrows, should scroll into view",
    );
    expect(
      bar.bottom <= 220 && bar.right <= 240,
      isTrue,
      reason: "the insert button should stay inside the panel",
    );
  });

  /// Types [words] in the search called [field] and searches Freesound for
  /// them.
  Future<void> searchOnline(
    WidgetTester tester,
    String words, {
    String field = "browser:search",
  }) async {
    await tester.enterText(_key(field), words);
    await tester.pumpAndSettle();
    await tester.tap(_key("freesound:search"));
    await tester.pumpAndSettle();
  }

  testWidgets("typing stays on this device until Freesound is asked for", (
    tester,
  ) async {
    final freesound = _Freesound(talk.folder);
    await open(tester, freesound: freesound);
    await tester.enterText(_key("browser:search"), "chime");
    await tester.pump(5.seconds);
    expect(
      freesound.asked,
      isEmpty,
      reason: "typing should send nothing, however long it pauses",
    );
    await tester.tap(find.text("Search Freesound for “chime”"));
    await tester.pumpAndSettle();
    expect(
      [for (final uri in freesound.asked) uri.queryParameters["query"]],
      ["chime"],
      reason: "a press should send the typed words and nothing else",
    );
    expect(
      find.descendant(
        of: find.byType(StudioBrowser),
        matching: _key("freesound:hit:7"),
      ),
      findsOneWidget,
      reason: "the results should be in the browser itself",
    );
    await tester.enterText(_key("browser:search"), "chimes");
    await tester.pumpAndSettle();
    expect(
      (freesound.asked.length, _key("freesound:hit:7").evaluate().length),
      (1, 0),
      reason: "other words should wait for a press of their own",
    );
  });

  testWidgets("the Library always shows the way to Freesound", (tester) async {
    await open(tester, freesound: _Freesound(talk.folder));
    await tester.tap(_key("browser:tab:library"));
    await tester.pumpAndSettle();
    expect(
      _key("browser:freesound"),
      findsOneWidget,
      reason: "Freesound should be there to find before anything is typed",
    );
  });

  testWidgets("Enter without a match goes to the button that searches", (
    tester,
  ) async {
    final freesound = _Freesound(talk.folder);
    await open(tester, freesound: freesound);
    await tester.enterText(_key("browser:search"), "chime");
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(
      freesound.asked,
      isEmpty,
      reason: "Enter in a search of this device should send nothing",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(
      freesound.asked,
      hasLength(1),
      reason: "Enter on the button should search",
    );
  });

  Future<void> openMedia(WidgetTester tester, FreesoundTransport over) async {
    tester.view.physicalSize = const Size(1200, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await open(tester, freesound: over);
    await tester.tap(_key("browser:media"));
    await tester.pumpAndSettle();
  }

  testWidgets("Media shows Freesound below the talk and the library", (
    tester,
  ) async {
    final freesound = _Freesound(talk.folder);
    await openMedia(tester, freesound);
    await searchOnline(tester, "whoosh", field: "media:search");
    expect(
      [for (final uri in freesound.asked) uri.queryParameters["query"]],
      ["whoosh"],
      reason: "a press should search Freesound for what is typed",
    );
    expect(
      tester.getTopLeft(_key("media:row:${talk.whooshes.first.hash}")).dy,
      lessThan(tester.getTopLeft(_key("media:hit:7")).dy),
      reason: "sounds that are here should stand above those of Freesound",
    );
    await tester.tap(find.text("This talk"));
    await tester.pumpAndSettle();
    await tester.enterText(_key("media:search"), "chime");
    await tester.pumpAndSettle();
    expect(
      freesound.asked,
      hasLength(1),
      reason: "a search of this talk should stay on this device",
    );
    await tester.tap(find.text("Freesound"));
    await tester.pumpAndSettle();
    expect(
      freesound.asked,
      hasLength(1),
      reason: "opening Freesound should not search by itself",
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(
      freesound.asked.last.queryParameters["query"],
      "chime",
      reason: "Enter in the search of Freesound should search it",
    );
    await tester.tap(_key("media:hit:7"));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    await tester.pump();
    expect(
      talk.previews,
      hasLength(1),
      reason: "Space should play the chosen result",
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip("Close Media"));
    await tester.pumpAndSettle();
  });

  testWidgets("Media saves a Freesound result in place, then inserts it", (
    tester,
  ) async {
    await openMedia(tester, _Freesound(talk.folder));
    await searchOnline(tester, "chime", field: "media:search");
    await tester.tap(_key("media:save:7"));
    await tester.pumpAndSettle();
    final chime = studio.layer.library.groupOf(Freesound.group).single;
    expect(
      _key("media:hit:7"),
      findsNothing,
      reason: "a saved result should no longer be offered to save",
    );
    expect(
      _key("media:row:${chime.hash}"),
      findsOneWidget,
      reason: "a saved result should show once, as the library's sound",
    );
    await tester.tap(_key("media:insert"));
    await tester.pumpAndSettle();
    expect(
      studio.placedAtTime(chime),
      hasLength(1),
      reason: "the saved sound should be chosen, ready to insert",
    );
  });

  testWidgets("Media saves and inserts a Freesound result in one press", (
    tester,
  ) async {
    await openMedia(tester, _Freesound(talk.folder));
    await searchOnline(tester, "chime", field: "media:search");
    await tester.tap(_key("media:insert"));
    await tester.pumpAndSettle();
    final chime = studio.layer.library.groupOf(Freesound.group).single;
    expect(
      studio.placedAtTime(chime).single.track,
      ClipTrack.sound,
      reason: "the result should be saved and stand on the Sounds track",
    );
    expect(
      find.byType(Dialog),
      findsNothing,
      reason: "Media should close once the sound is placed",
    );
  });

  testWidgets("a browser without a Freesound transport offers no search", (
    tester,
  ) async {
    await open(tester);
    await tester.tap(_key("browser:tab:library"));
    await tester.enterText(_key("browser:search"), "chime");
    await tester.pump();
    expect(
      _key("browser:freesound"),
      findsNothing,
      reason: "without a transport, as on the web, no search should show",
    );
  });

  testWidgets("a Freesound result is added to the library every talk shares, "
      "chosen in place and ready to insert", (tester) async {
    await open(
      tester,
      freesound: _Freesound(talk.folder),
      size: const Size(280, 560),
    );
    final before = studio.assets.length;
    await tester.tap(_key("browser:tab:library"));
    await searchOnline(tester, "chime");
    await tester.tap(_key("freesound:add:7"));
    await tester.pumpAndSettle();

    final library = StudioStore.open(
      talk.libraryFile,
      schema: StudioSchema.library,
    );
    addTearDown(library.close);
    final chime = library.library.groupOf(Freesound.group).single;
    expect(
      [chime.name, chime.source, chime.license, chime.author],
      ["Chime", "https://freesound.org/s/7/", "CC0-1.0", "maker"],
      reason: "the library should hold the sound with its credits",
    );
    expect(
      File("${talk.folder}/sounds/${chime.file}").existsSync(),
      isTrue,
      reason: "the library should hold the sound's audio",
    );
    expect(
      File(
        "${talk.folder}/sounds/${SoundLibrary.creditsFile}",
      ).readAsStringSync(),
      contains("https://freesound.org/s/7/"),
      reason: "the credits of the library should name the sound",
    );
    expect(
      studio.assets,
      hasLength(before),
      reason: "a shared sound should not be copied into the talk by itself",
    );
    expect(
      _key("freesound:hit:7"),
      findsNothing,
      reason: "an added result should turn into the library's own row",
    );
    expect(
      _row(chime),
      findsOneWidget,
      reason: "the added sound should show once, in place",
    );

    await tester.tap(_key("browser:insert"));
    await tester.pumpAndSettle();
    expect(
      studio.placedAtTime(chime),
      hasLength(1),
      reason: "the added sound should be chosen, ready to insert",
    );
  });

  testWidgets("a Freesound result at hand saves and inserts in one press", (
    tester,
  ) async {
    await open(tester, freesound: _Freesound(talk.folder));
    await tester.tap(_key("browser:tab:library"));
    await searchOnline(tester, "chime");
    expect(
      _key("browser:insert"),
      findsNothing,
      reason: "nothing should be offered to insert before a result is chosen",
    );
    await tester.tap(_key("freesound:play:7"));
    await tester.pumpAndSettle();
    expect(
      find.text("Save and insert"),
      findsOneWidget,
      reason: "a result that was heard should be ready to insert",
    );
    await tester.tap(_key("browser:track"));
    await tester.pumpAndSettle();
    await tester.tap(_key("browser:track:music"));
    await tester.pumpAndSettle();
    await tester.tap(_key("browser:insert"));
    await tester.pumpAndSettle();
    final library = StudioStore.open(
      talk.libraryFile,
      schema: StudioSchema.library,
    );
    addTearDown(library.close);
    final chime = library.library.groupOf(Freesound.group).single;
    expect(
      studio.placedAtTime(chime).single.track,
      ClipTrack.music,
      reason: "the saved sound should stand on the track that was chosen",
    );
  });

  Future<void> hover(WidgetTester tester, Finder row) async {
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(row));
    await tester.pumpAndSettle();
  }

  testWidgets("a row under the mouse inserts its sound at the playhead", (
    tester,
  ) async {
    await open(tester);
    final insert = _key("browser:insert:${talk.jingle.hash}");
    expect(
      insert,
      findsNothing,
      reason: "a row should offer to insert only under the mouse",
    );
    final height = tester.getSize(_row(talk.jingle)).height;
    await hover(tester, _row(talk.jingle));
    expect(
      tester.getSize(_row(talk.jingle)).height,
      height,
      reason: "the button should not make its row higher",
    );
    await tester.tap(insert);
    await tester.pumpAndSettle();
    expect(
      studio.placedAtTime(talk.jingle),
      hasLength(1),
      reason: "the row's button should place its sound once",
    );
    expect(
      around.hasPrimaryFocus,
      isTrue,
      reason: "the keys should be the studio's again after an insert",
    );
  });

  testWidgets("a Freesound row under the mouse saves and inserts", (
    tester,
  ) async {
    await open(tester, freesound: _Freesound(talk.folder));
    await tester.tap(_key("browser:tab:library"));
    await searchOnline(tester, "chime");
    await hover(tester, _key("freesound:hit:7"));
    await tester.tap(_key("freesound:insert:7"));
    await tester.pumpAndSettle();
    final library = StudioStore.open(
      talk.libraryFile,
      schema: StudioSchema.library,
    );
    addTearDown(library.close);
    final chime = library.library.groupOf(Freesound.group).single;
    expect(
      studio.placedAtTime(chime).single.track,
      ClipTrack.sound,
      reason: "the result should be saved and stand on the Sounds track",
    );
    expect(
      talk.previews,
      isEmpty,
      reason: "inserting from the row should play nothing",
    );
  });

  testWidgets("a result is heard as loud as it will be once placed", (
    tester,
  ) async {
    await open(tester, freesound: _Freesound(talk.folder));
    await tester.tap(_key("browser:tab:library"));
    await searchOnline(tester, "chime");
    await tester.tap(_key("freesound:play:7"));
    await tester.pumpAndSettle();
    await hover(tester, _key("freesound:hit:7"));
    await tester.tap(_key("freesound:insert:7"));
    await tester.pumpAndSettle();
    final placed = studio.timeline.clips.singleWhere(
      (clip) => clip.sound.name == "Chime",
    );
    expect(
      placed.level,
      isNot(0),
      reason: "the placed result should have a level of its own",
    );
    expect(
      talk.gains.single,
      closeTo(placed.gain, 1e-9),
      reason: "hearing a result should tell how loud it plays in the talk",
    );
  });

  testWidgets("a sound of the talk is heard with the slide, from a second "
      "before the playhead, which then goes back", (tester) async {
    await open(tester);
    studio.seek(3.seconds, sound: false);
    await tester.tap(_key("browser:try"));
    await tester.pump();
    await tester.tap(_key("browser:audition:${talk.jingle.hash}"));
    await tester.pump();
    expect(
      [studio.playing, studio.playhead, studio.auditioning?.hash],
      [true, 2.seconds, talk.jingle.hash],
      reason: "the slide should play from a second before the sound",
    );
    final heard = {
      for (final play in talk.audio.played.last)
        play.placed.sound.name: play.delay,
    };
    expect(
      heard,
      allOf(containsPair("jingle", 1.seconds), contains("story")),
      reason: "the talk should play under the sound at the playhead",
    );
    studio.advance(1500.ms);
    expect(
      studio.playhead,
      3500.ms,
      reason: "the slide should move on while the sound plays",
    );
    studio.advance(3600.ms);
    await tester.pump();
    expect(
      [studio.playing, studio.playhead, studio.auditioning],
      [false, 3.seconds, null],
      reason: "the playhead should be back once the talk stops",
    );
    expect(
      studio.placedAtTime(talk.jingle),
      isEmpty,
      reason: "trying a sound should place nothing",
    );

    await tester.tap(_key("browser:audition:${talk.jingle.hash}"));
    await tester.pump();
    await tester.tap(_key("browser:audition:${talk.jingle.hash}"));
    await tester.pump();
    expect(
      [studio.playing, studio.playhead, studio.auditioning],
      [false, 3.seconds, null],
      reason: "the same button should stop it and put the playhead back",
    );
  });

  testWidgets("the talk plays on for a second after a sound that is tried", (
    tester,
  ) async {
    await open(tester);
    studio
      ..seek(2.seconds, sound: false)
      ..triesSounds = true
      ..audition(talk.tick);
    await tester.pump();
    expect(
      talk.audio.played.last
          .firstWhere((play) => play.placed.sound.name == "story")
          .plays,
      2200.ms,
      reason: "the talk should be heard before, under and after the sound",
    );
    studio.advance(2100.ms);
    expect(
      (studio.playing, studio.playhead, studio.auditioning?.hash),
      (true, 3100.ms, talk.tick.hash),
      reason: "the slide should not stop with the sound",
    );
    studio.advance(100.ms);
    await tester.pumpAndSettle();
    expect(
      (studio.playing, studio.playhead, studio.auditioning),
      (false, 2.seconds, null),
      reason: "the playhead should go back a second after the sound",
    );
  });

  testWidgets("a Freesound result is heard with the slide, and Space stops "
      "both", (tester) async {
    await open(tester, freesound: _Freesound(talk.folder));
    studio.seek(400.ms, sound: false);
    await tester.tap(_key("browser:try"));
    await tester.tap(_key("browser:tab:library"));
    await searchOnline(tester, "chime");
    await tester.tap(_key("freesound:play:7"));
    for (var frame = 0; frame < 5; frame++) {
      await tester.pump(16.ms);
    }
    expect(
      [talk.backdrops.single?.lead, studio.playing, studio.playhead],
      [400.ms, true, Duration.zero],
      reason: "near the start the talk should play from its start",
    );
    expect(
      talk.backdrops.single?.clips.map((clip) => clip.placed.sound.name),
      contains("story"),
      reason: "the talk should be heard under the result",
    );
    expect(
      find.bySemanticsLabel(RegExp("^Stop")),
      findsWidgets,
      reason: "the result should show that it is being heard",
    );
    studio.togglePlay();
    await tester.pump();
    await tester.pump();
    expect(
      [studio.playing, studio.playhead],
      [false, 400.ms],
      reason: "stopping the talk should put the playhead back",
    );
    expect(
      find.bySemanticsLabel(RegExp("^Stop")),
      findsNothing,
      reason: "the result should not seem to play on",
    );
    await tester.pumpAndSettle();
  });

  testWidgets("Media, which hides the slide, plays sounds alone", (
    tester,
  ) async {
    await open(tester);
    await tester.tap(_key("browser:try"));
    await tester.tap(_key("browser:media"));
    await tester.pumpAndSettle();
    expect(
      studio.triesSounds,
      isFalse,
      reason: "the talk should not play where nobody sees it",
    );
    Navigator.of(tester.element(find.byType(Dialog))).pop();
    await tester.pumpAndSettle();
    expect(
      studio.triesSounds,
      isTrue,
      reason: "closing Media should leave the switch as it was",
    );
  });

  testWidgets("a sound that cannot be shared is refused without a trace", (
    tester,
  ) async {
    final file = studio.session.file;
    final sound = _sound("missing", 1.seconds);
    final sharing = expectLater(
      file.addToLibrary(sound, "${talk.folder}/missing.wav", group: "x"),
      throwsStateError,
      reason: "audio that is not there should fail the add",
    );
    await tester.pumpAndSettle();
    await sharing;
    expect(
      file.library.sounds,
      isNot(contains(sound.hash)),
      reason: "a failed add should leave no sound in the library",
    );
  });

  testWidgets("listening to a Freesound result and to the talk's audio take "
      "turns", (tester) async {
    await open(tester, freesound: _Freesound(talk.folder));
    await tester.tap(_key("browser:audition:${talk.jingle.hash}"));
    await tester.pump();
    await tester.tap(_key("browser:tab:library"));
    await searchOnline(tester, "chime");
    expect(
      studio.auditioning?.hash,
      talk.jingle.hash,
      reason: "a search should not stop what is heard",
    );
    await tester.tap(_key("freesound:play:7"));
    await tester.pump();
    await tester.pump();
    expect(
      studio.auditioning,
      isNull,
      reason: "the talk's audition should stop for the Freesound preview",
    );
    expect(
      talk.previews,
      hasLength(1),
      reason: "the pressed result should play through the studio's audio",
    );
    studio.togglePlay();
    await tester.pump();
    expect(
      find.byIcon(Icons.stop_rounded),
      findsNothing,
      reason: "a result should not look heard once the talk plays",
    );
    studio.togglePlay();
    await tester.pumpAndSettle();
  });
}
