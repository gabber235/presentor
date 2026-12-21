import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:math";
import "dart:ui" show AppExitResponse, PointerDeviceKind;

import "package:crypto/crypto.dart";
import "package:flutter/foundation.dart";
import "package:flutter/gestures.dart" show kSecondaryButton;
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/presentor_launcher.dart";
import "package:presentor_launcher/src/launcher_app.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_screen.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio/studio_session_io.dart";
import "package:presentor_launcher/src/studio_live_io.dart";
import "package:presentor_launcher/src/studio_live_none.dart" as none;
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_studio/testing.dart";

final _height = Signal.constant(0.0, debugLabel: "height");

class _Launch extends Slide {
  const _Launch();

  @override
  String get id => "Launch";

  @override
  Widget build(BuildContext context) => const Center(child: Text("launch"));

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("intro", (ref) sync* {
      yield* ref.beat("rise", 1.seconds, (time) => _height(1.0, time));
    });
    yield* ref.stage("orbit", (ref) sync* {
      yield* ref.beat("drift", 500.ms, (time) => _height(2.0, time));
    });
  }
}

const _orbit = "Launch/orbit";
const _drift = "$_orbit/drift";

const _deck = Deck(
  title: "Launch",
  slides: [_Launch()],
  designSize: Size(320, 180),
);

const _whoosh = SoundKind("whoosh", importance: SoundImportance.low);

class _Kinds extends Slide {
  const _Kinds();

  @override
  String get id => "Kinds";

  @override
  Widget build(BuildContext context) => const Center(child: Text("kinds"));

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    yield* ref.stage("hit", (ref) sync* {
      yield* ref.beat(
        "swoosh",
        600.ms,
        (time) => _height(1.0, time),
        sounds: const [_whoosh],
      );
    });
  }
}

const _kindDeck = Deck(
  title: "Kinds",
  slides: [_Kinds()],
  designSize: Size(320, 180),
);

/// Audio that plays nothing and remembers what it was asked to play and
/// whose waveforms it was asked for; the sounds of [missing] do not load.
class _Audio implements StudioAudio {
  final played = <List<ClipMix>>[];
  final missing = <String>{};
  int stops = 0;

  @override
  Future<List<StudioSound>> play(List<ClipMix> plays) async {
    played.add(plays);
    return [
      for (final play in plays)
        if (missing.contains(play.placed.sound.hash)) play.placed.sound,
    ];
  }

  @override
  Future<void> stop() async => stops++;

  final peaksAsked = <String, int>{};

  @override
  Future<List<double>?> peaks(PlacedClip placed, int count) async {
    final sound = placed.sound;
    peaksAsked.update(sound.hash, (asked) => asked + 1, ifAbsent: () => 1);
    if (missing.contains(sound.hash)) return null;
    return List.filled(count, 0.5);
  }

  @override
  Future<void> dispose() async {}
}

/// A recorder that writes a short tone as its take when stopped, after a
/// pause as the system's recorder takes, and lets go of its take when it is
/// disposed. A start waits for [starting] when it is set, and fails with
/// [failure] when that is set.
class _Recorder implements StudioRecorder {
  String? recording;

  /// What happened to it, in order: start, started, stop and dispose.
  final events = <String>[];
  int starts = 0;
  int stops = 0;
  Completer<bool>? starting;

  /// When set, a stop ends only once it completes.
  Completer<void>? stopping;
  Exception? failure;

  /// When set, letting go of the microphone fails with it.
  Exception? disposeFailure;

  @override
  Future<bool> start(String path) async {
    starts++;
    events.add("start");
    if (failure case final failure?) throw failure;
    final started = await (starting?.future ?? Future.value(true));
    events.add("started");
    if (started) recording = path;
    return started;
  }

  @override
  Future<String?> stop() async {
    stops++;
    events.add("stop");
    await (stopping?.future ?? Future<void>.value());
    final path = recording;
    recording = null;
    if (path == null) return null;
    File(path).writeAsBytesSync(
      wavOf([
        for (var i = 0; i < 24000; i++) (sin(i / 8) * 9000).round(),
      ], rate: 48000),
    );
    return path;
  }

  @override
  Stream<double> get level => const Stream.empty();

  @override
  Future<void> dispose() async {
    events.add("dispose");
    recording = null;
    if (disposeFailure case final failure?) throw failure;
  }
}

/// A studio file that writes through [_file] and, while [holding], holds
/// back what happened to the file until it is let go ([release]), as a
/// write that waits for another writer's lock does.
class _HeldFile implements StudioFile {
  _HeldFile(this._file) {
    _file.events.listen((event) {
      if (holding) {
        _held.add(event);
      } else {
        _events.add(event);
      }
    }, onDone: _events.close);
  }

  final StudioFile _file;
  final _events = StreamController<StudioFileEvent>.broadcast(sync: true);
  final _held = <StudioFileEvent>[];
  bool holding = false;

  /// Lets go of what was held back, in order, and holds no more.
  void release() {
    holding = false;
    for (final event in [..._held]) {
      _events.add(event);
    }
    _held.clear();
  }

  @override
  String get folder => _file.folder;

  @override
  AudioFolders get folders => _file.folders;

  @override
  SoundLibrary get library => _file.library;

  @override
  StudioRows get rows => _file.rows;

  @override
  Stream<StudioFileEvent> get events => _events.stream;

  @override
  void apply(StudioChange change) => _file.apply(change);

  @override
  Future<StudioSound> measure(String path, {required String name}) =>
      _file.measure(path, name: name);

  @override
  String takePath() => _file.takePath();

  @override
  void discardTake(String path) => _file.discardTake(path);

  @override
  Future<void> close() => _file.close();
}

/// A sound named [name] that lasts [length], with a made up hash.
StudioSound _sound(String name, Duration length) => StudioSound(
  hash: sha256.convert(utf8.encode(name)).toString(),
  name: name,
  format: "wav",
  length: length,
);

/// A talk folder with a studio file holding a voice on the intro and a
/// tick on the drift, owned as the launcher owns it ([StudioFiles]) on
/// this isolate and followed by hand: [follow] reads the file again, as
/// the owner does every frame after another process wrote it.
class _Talk {
  _Talk({bool library = false})
    : folder = Directory.systemTemp.createTempSync("studio_ui").path {
    if (library) _writeLibrary();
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
              id: "tick",
              track: ClipTrack.sound,
              key: _drift,
              sound: TalkSound(tick),
              offset: 100.ms,
            ),
          ])
            RowEdit.clip(clip.id, clip),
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

  /// The folder's sound library, beside the talk: a whoosh group of two
  /// tones, their audio in `sounds/audio`.
  String get libraryFile => "$folder/sounds/${SoundLibrary.file}";

  /// The whoosh sounds of the library, once written.
  final whooshes = <StudioSound>[];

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
      ]);
      audio[sound.hash] = made.path;
    }
    StudioStore.create(libraryFile, schema: StudioSchema.library)
      ..apply(StudioChange(edits, audio: audio), folder: sounds.path)
      ..close();
  }

  final String folder;
  late final StudioFiles files;
  final voice = _sound("voice", 1500.ms);
  final tick = _sound("tick", 200.ms);
  final audio = _Audio();
  late final recorder = _Recorder();

  String get db => "$folder/studio.db";

  /// The layer the owner follows.
  ValueListenable<StudioLayer> get layer => files.followed["launch"]!.live;

  /// How many sessions opened.
  int sessions = 0;

  /// A studio session of the talk, as S opens one: a writer of its file,
  /// with the talk's audio and recorder.
  StudioSession session() {
    sessions++;
    final writer = files.writerOf("launch");
    return StudioSession(
      file: held = _HeldFile(writer),
      audio: audio,
      recorder: recorder,
    );
  }

  /// The file of the last session, whose results can be held back.
  _HeldFile? held;

  /// What `presentor studio show` reads of the file now.
  StudioLayer read() => StudioStore.read(db, (store) => store.layer);

  void follow() => files.look();

  /// The takes left in the talk's build folder.
  List<FileSystemEntity> takes() {
    final takes = Directory("$folder/build/studio_takes");
    return takes.existsSync() ? takes.listSync() : const [];
  }

  void delete() {
    files.dispose();
    Directory(folder).deleteSync(recursive: true);
  }
}

Future<StudioController> _open(
  WidgetTester tester,
  _Talk talk, {
  Deck deck = _deck,
}) async {
  await tester.pumpWidget(
    TalkApp(
      deck: deck,
      themeMemory: ThemeModeMemory.none,
      studio: TalkStudio(talk.layer, openSession: talk.session),
    ),
  );
  await tester.pump();
  await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
  await tester.pump();
  final screen = tester.widget<StudioScreen>(find.byType(StudioScreen));
  return screen.controller;
}

/// [cues] on a clock that starts at [start].
List<StudioCue> _from(List<StudioCue> cues, Duration start) => [
  for (final (:key, :kind, :at) in cues) (key: key, kind: kind, at: at - start),
];

/// The talk's own sound a clip plays.
extension on StudioClip {
  StudioSound get played => switch (sound) {
    TalkSound(:final sound) => sound,
    final other => throw StateError("$id plays no sound of the talk: $other"),
  };
}

void main() {
  late _Talk talk;

  setUp(() => talk = _Talk());
  tearDown(() => talk.delete());

  test("a studio opened before the first read shows the talk's start "
      "layer and takes the read as no outside change", () async {
    final start = talk.read();
    final files = StudioFiles(
      {"launch": talk.db},
      start: {"launch": start},
      background: false,
      every: null,
    );
    addTearDown(files.dispose);
    final studio = StudioController(
      deck: _deck,
      session: StudioSession(
        file: files.writerOf("launch"),
        audio: _Audio(),
        recorder: _Recorder(),
      ),
    );
    addTearDown(studio.dispose);

    expect(
      studio.layer,
      start,
      reason: "before the first read the studio should show the start layer",
    );
    final tick = start.clips.singleWhere((clip) => clip.id == "tick");
    studio.setClip(tick.copyWith(gain: -3));
    await pumpEventQueue();

    expect(
      studio.toast,
      isNull,
      reason: "the first read should be no change by another process",
    );
    expect(
      studio.error,
      isNull,
      reason: "the edit sent before the first read should be written",
    );
    final written = talk.read();
    expect(
      written.clips.singleWhere((clip) => clip.id == "tick").gain,
      -3,
      reason: "the gain edit sent before the first read should be written",
    );
    expect(
      studio.layer,
      written,
      reason: "the studio should show what the file then holds",
    );
  });

  testWidgets("trackpad zoom stays under the pointer and panning never edits", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    final stage = find.byKey(const ValueKey("stage:Launch/intro"));
    final pivot = tester.getCenter(stage);
    final width = tester.getSize(stage).width;
    final pad = await tester.createGesture(kind: PointerDeviceKind.trackpad);
    await pad.panZoomStart(pivot);
    await pad.panZoomUpdate(pivot, scale: 2);
    await tester.pump();
    expect(
      tester.getSize(stage).width,
      closeTo(width * 2, 1),
      reason: "pinching should zoom the timeline",
    );
    expect(
      tester.getCenter(stage).dx,
      closeTo(pivot.dx, 1),
      reason: "the instant under the pointer stays fixed",
    );
    await pad.panZoomUpdate(pivot, scale: 2, pan: const Offset(-45, 0));
    await pad.panZoomEnd();
    await tester.pump();
    expect(
      tester.getCenter(stage).dx,
      closeTo(pivot.dx - 45, 1),
      reason: "the trackpad moves the timeline by its pan distance",
    );
    expect(
      studio.canUndo,
      isFalse,
      reason: "panning and zooming should never retime the stage",
    );
  });

  testWidgets("cancelling a drag restores the preview without a write", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    final original = studio.timeline.length;
    final edge = find.descendant(
      of: find.byKey(const ValueKey("stage:Launch/intro")),
      matching: find.byKey(const ValueKey("edge")),
    );
    final gesture = await tester.startGesture(tester.getCenter(edge));
    await gesture.moveBy(const Offset(80, 0));
    await tester.pump();
    expect(
      studio.timeline.length,
      original + 1.seconds,
      reason: "the edit should be visible before release",
    );
    await gesture.cancel();
    await tester.pump();
    expect(
      studio.timeline.length,
      original,
      reason: "a cancelled drag restores the old timeline",
    );
    expect(
      studio.canUndo,
      isFalse,
      reason: "a cancelled drag adds no undo entry",
    );
    expect(
      talk.read().settings.cells,
      isEmpty,
      reason: "a cancelled hold must never reach the file",
    );
  });

  testWidgets("selecting a loop clips audio and preserves overshoot", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    final ruler = find.byKey(const ValueKey("studio_ruler"));
    await tester.dragFrom(
      tester.getTopLeft(ruler) + const Offset(100, 12),
      const Offset(-80, 0),
    );
    await tester.pump();
    expect(studio.range, (
      start: 250.ms,
      end: 1250.ms,
    ), reason: "a reverse drag selects the same interval as a forward drag");
    await tester.tap(find.byTooltip("Loop range"));
    await tester.pump();
    expect(
      talk.audio.played.last.single.plays,
      1.seconds,
      reason: "audio must stop at the right boundary",
    );
    studio.advance(2120.ms);
    expect(
      studio.playhead,
      370.ms,
      reason: "a late tick keeps the elapsed part of the next pass",
    );
    expect(
      talk.audio.played.last.single.seek,
      370.ms,
      reason: "the voice resumes with the slide",
    );
    studio.togglePlay();
    await tester.pump();
    await tester.tap(find.byTooltip("Zoom to range"));
    await tester.pump();
    expect(
      tester.getSize(find.byKey(const ValueKey("studio_range"))).width,
      closeTo(tester.getSize(ruler).width, 1),
      reason: "zoom fills the ruler with the selected range",
    );
    await tester.tap(find.byTooltip("Fit talk"));
    await tester.pump();
    await tester.tap(find.byTooltip("Clear range"));
    await tester.pump();
    expect(
      studio.looping,
      isFalse,
      reason: "clearing the range stops repetition",
    );
    studio.seek(Duration.zero, sound: false);
    for (var i = 0; i < 60; i++) {
      studio.stepFrame(1);
    }
    expect(
      studio.playhead,
      1.seconds,
      reason: "sixty frame steps should land on one second without drift",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    expect(
      studio.playhead,
      Animator.timeOf(59),
      reason: "left arrow moves back one frame",
    );
  });

  testWidgets("a drag previews downstream clips before one undoable write", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    studio.seek(900.ms, sound: false);
    final original = studio.timeline.clips.last.start;
    final edge = find.descendant(
      of: find.byKey(const ValueKey("stage:Launch/intro")),
      matching: find.byKey(const ValueKey("edge")),
    );
    final gesture = await tester.startGesture(tester.getCenter(edge));
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump();
    expect(
      studio.playhead,
      900.ms,
      reason: "dragging a stage edge keeps the preview on the same instant",
    );
    expect(
      studio.timeline.clips.last.start,
      original + 1.seconds,
      reason: "the following sound moves with the preview",
    );
    expect(
      talk.read().settings.cells,
      isEmpty,
      reason: "pointer movement leaves the file alone",
    );
    await gesture.up();
    await tester.pump();
    expect(
      talk.read().settings.cells,
      isNotEmpty,
      reason: "release commits the new hold",
    );
    await studio.undo();
    await tester.pump();
    expect(
      studio.timeline.clips.last.start,
      original,
      reason: "one undo restores the entire drag",
    );
  });

  testWidgets(
    "studio panels reopen at the chosen size with the same selection",
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final studio = await _open(tester, talk);
      studio.select(const SelectedClip("tick"));
      await tester.pump();
      final inspector = find.byKey(const ValueKey("studio_inspector"));
      final ruler = find.byKey(const ValueKey("studio_ruler"));
      final grip = find.byKey(const ValueKey("resize_inspector"));
      final width = tester.getSize(inspector).width;
      final y = tester.getTopLeft(ruler).dy;
      final voice = find.byKey(const ValueKey("track:Voice"));
      final height = tester.getSize(voice).height;
      await tester.drag(grip, const Offset(-60, 0));
      await tester.pump();
      await tester.drag(
        find.byKey(const ValueKey("resize_timeline")),
        const Offset(0, -70),
      );
      await tester.pump();
      expect(
        tester.getSize(voice).height,
        greaterThan(height),
        reason: "the waveform should grow with the timeline",
      );
      for (final panel in ["inspector", "timeline"]) {
        await tester.tap(find.byTooltip("Hide $panel"));
        await tester.pump();
      }
      expect(
        inspector,
        findsNothing,
        reason: "the collapsed inspector should be hidden",
      );
      expect(
        ruler,
        findsNothing,
        reason: "the collapsed timeline should be hidden",
      );
      for (final panel in ["timeline", "inspector"]) {
        await tester.tap(find.byTooltip("Show $panel"));
        await tester.pump();
      }
      expect(
        tester.getSize(inspector).width,
        closeTo(width + 60, 1),
        reason: "reopening the inspector should keep its new width",
      );
      expect(
        tester.getTopLeft(ruler).dy,
        closeTo(y - 70, 1),
        reason: "reopening the timeline should keep its new height",
      );
      expect(
        find.byKey(const ValueKey("inspector_offset")),
        findsOneWidget,
        reason: "the same clip should still be selected",
      );
      await tester.tap(grip);
      await tester.pump(80.ms);
      await tester.tap(grip);
      await tester.pumpAndSettle();
      expect(
        tester.getSize(inspector).width,
        width,
        reason: "a double click should restore the default width",
      );
    },
  );

  testWidgets("the record shortcut stays visible in a narrow studio", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _open(tester, talk);

    final record = tester.getRect(find.text("record"));
    final studio = tester.getRect(find.byKey(const ValueKey("studio")));
    expect(
      studio.contains(record.bottomRight),
      isTrue,
      reason: "the last shortcut should fit inside the studio after wrapping",
    );
  });

  testWidgets("a tile from a kind shows its kind and a menu swaps it", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final kinds = _Talk(library: true);
    addTearDown(kinds.delete);
    final studio = await _open(tester, kinds, deck: _kindDeck);
    const key = "Kinds/hit/swoosh";

    final pick = studio.timeline.clips.singleWhere(
      (placed) => placed.clip.track == ClipTrack.pick,
    );
    expect(
      find.byTooltip("whoosh: ${pick.sound.name}"),
      findsOneWidget,
      reason: "the tile of an automatic pick should name its kind and sound",
    );

    final other = kinds.whooshes.firstWhere(
      (sound) => sound.hash != pick.sound.hash,
    );
    await tester.tap(
      find.byKey(const ValueKey("clip:$key:$key")),
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey("pick:${other.hash}")));
    await tester.pumpAndSettle();
    kinds.follow();
    await tester.pump();

    final pinned = kinds.read().clips.singleWhere(
      (clip) => clip.track == ClipTrack.pick,
    );
    expect(
      (pinned.track, pinned.id, pinned.sound),
      (ClipTrack.pick, key, PinnedSound(other.hash)),
      reason: "the menu should pin the other sound of the group in studio.db",
    );
    expect(
      File("${kinds.folder}/${other.file}").existsSync(),
      isFalse,
      reason: "a pin should name the library sound, with no copy in the talk",
    );
    expect(
      studio.timeline.clips
          .singleWhere((placed) => placed.clip.track == ClipTrack.pick)
          .sound
          .hash,
      other.hash,
      reason: "the timeline should play the pinned sound",
    );

    await tester.tap(
      find.byKey(const ValueKey("clip:$key:$key")),
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("pick:auto")));
    await tester.pumpAndSettle();
    kinds.follow();
    await tester.pump();
    expect(
      kinds.read().clips.where((clip) => clip.track == ClipTrack.pick),
      isEmpty,
      reason: "going back to the automatic pick should remove the pin row",
    );
  });

  testWidgets("a pinned pick's cut past its library sound is refused", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final kinds = _Talk(library: true);
    addTearDown(kinds.delete);
    final studio = await _open(tester, kinds, deck: _kindDeck);
    const key = "Kinds/hit/swoosh";
    studio.pin(key, kinds.whooshes.first);
    await tester.pumpAndSettle();
    kinds.follow();
    await tester.pump();
    final pinned = kinds.read().clips.singleWhere(
      (clip) => clip.track == ClipTrack.pick,
    );

    studio.setClip(pinned.copyWith(cutIn: () => 10.seconds));
    await tester.pumpAndSettle();
    kinds.follow();
    await tester.pump();
    expect(
      studio.error,
      contains("keeps nothing"),
      reason: "the studio should say the cut keeps nothing of the sound",
    );
    expect(
      kinds.read().clips.singleWhere((clip) => clip.track == ClipTrack.pick),
      pinned,
      reason: "a cut past the pinned sound should not be written",
    );
  });

  testWidgets("S opens and closes studio mode", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);

    expect(
      find.byKey(const ValueKey("studio")),
      findsOneWidget,
      reason: "S should open the studio over the presentation",
    );
    studio.seek(studio.timeline.stageOf(0, 1)!.start + 10.ms);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump();

    expect(
      find.byKey(const ValueKey("studio")),
      findsNothing,
      reason: "S again should close the studio",
    );
    final presentor = tester
        .widget<PresentationData>(find.byType(PresentationData))
        .presentor;
    expect(
      presentor.position.value,
      const PresentationPosition(0, 1),
      reason: "the presentation should go on from the stage at the playhead",
    );
  });

  testWidgets("without a session S opens nothing and nothing writes", (
    tester,
  ) async {
    await tester.pumpWidget(
      TalkApp(
        deck: _deck,
        themeMemory: ThemeModeMemory.none,
        studio: TalkStudio(talk.layer),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump();

    expect(
      find.byType(StudioScreen),
      findsNothing,
      reason: "a built app has no studio session, so no studio opens",
    );
    expect(
      none.followStudios({"launch": talk.db}),
      isEmpty,
      reason:
          "the web follows no file, so it never opens a session that writes",
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final phone = studioSessionOf(() => talk.files.writerOf("launch"));
    debugDefaultTargetPlatformOverride = null;
    expect(
      phone,
      isNull,
      reason: "only a desktop run from a talks folder writes the studio",
    );
  });

  testWidgets("the launcher's timeline is the film's", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    final timeline = studio.timeline;
    await tester.pumpWidget(const SizedBox());

    final filmed = _deck
        .withStudio(talk.read())
        .copyWith(autoplay: const Autoplay(loop: false));
    final cues = <StudioCue>[];
    final starts = <PresentationPosition, Duration>{};
    await tester.pumpWidget(MaterialApp(home: Builder(builder: filmed.build)));
    final presentor =
        tester.widget<PresentationData>(find.byType(PresentationData)).presentor
          ..addCueListener(cues.add);
    await tester.pump();
    final frame = (1000 / 60).ms;
    final start = presentor.elapsed;
    for (var count = 0; frame * count < timeline.length + 1.seconds; count++) {
      starts.putIfAbsent(
        presentor.position.value,
        () => presentor.elapsed - start,
      );
      await tester.pump(frame);
    }

    for (final stage in timeline.stages) {
      expect(
        ((starts[stage.position] ?? Duration.zero) - stage.start).abs(),
        lessThanOrEqualTo(frame),
        reason:
            "the studio should start ${stage.key} where the film shows it, "
            "within a frame",
      );
    }
    final heard = [
      for (final placed in placeClips(_from(cues, start), talk.read().clips))
        (placed.clip.id, placed.key),
    ];
    expect(
      [for (final placed in timeline.clips) (placed.clip.id, placed.key)],
      heard,
      reason: "the studio should place the clips the film plays",
    );
    final film = {
      for (final placed in placeClips(_from(cues, start), talk.read().clips))
        placed.clip.id: placed.start,
    };
    for (final placed in timeline.clips) {
      expect(
        (film[placed.clip.id]! - placed.start).abs(),
        lessThanOrEqualTo(frame),
        reason: "${placed.clip.id} should start where the film starts it",
      );
    }
  });

  testWidgets("play from the playhead plays each clip at its placed time", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    final tick = studio.timeline.clips.firstWhere(
      (placed) => placed.clip.id == "tick",
    );
    final voice = studio.timeline.clips.firstWhere(
      (placed) => placed.clip.track == ClipTrack.voice,
    );
    studio.seek(500.ms, sound: false);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();

    final plays = talk.audio.played.last;
    final byId = {for (final play in plays) play.placed.clip.id: play};
    expect(
      byId["Launch/intro"]?.delay,
      Duration.zero,
      reason: "the voice playing at the playhead starts at once",
    );
    expect(
      byId["Launch/intro"]?.seek,
      500.ms - voice.start,
      reason: "the voice starts as far into its sound as the playhead is",
    );
    expect(
      byId["tick"]?.delay,
      tick.start - 500.ms,
      reason: "the tick starts when the timeline places it, after the playhead",
    );
    expect(
      tick.start,
      studio.timeline.stageOf(0, 1)!.beats.single.start + 100.ms,
      reason: "the tick is placed 100 ms after its beat starts",
    );
    await tester.pump(200.ms);
    expect(
      studio.playhead,
      greaterThan(500.ms),
      reason: "the playhead moves on while it plays",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(talk.audio.stops, greaterThan(0), reason: "space again stops");
  });

  testWidgets("dragging a hold, a length or an offset writes studio.db", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    final orbit = studio.timeline.stageOf(0, 1)!;

    await tester.drag(
      find.descendant(
        of: find.byKey(const ValueKey("stage:Launch/orbit")),
        matching: find.byKey(const ValueKey("edge")),
      ),
      const Offset(80, 0),
    );
    await tester.pump();
    final hold = talk.read().settings.valueOf<Duration>(
      StudioSetting.hold,
      "Launch/orbit",
    );
    expect(
      hold,
      isNotNull,
      reason: "dragging the end of a stage should write its hold",
    );
    expect(
      (hold! - orbit.length - 1.seconds).inMilliseconds.abs(),
      lessThan(17),
      reason: "80 px at 80 px a second is a second longer, got $hold",
    );

    await tester.drag(
      find.descendant(
        of: find.byKey(const ValueKey("beat:Launch/intro/rise")),
        matching: find.byKey(const ValueKey("edge")),
      ),
      const Offset(-40, 0),
    );
    await tester.pump();
    final length = talk.read().settings.valueOf<Duration>(
      StudioSetting.length,
      "Launch/intro/rise",
    );
    expect(
      (length! - 500.ms).inMilliseconds.abs(),
      lessThan(17),
      reason: "40 px back should make the rise half a second, got $length",
    );

    final tick = find.byWidgetPredicate(
      (widget) =>
          widget.key is ValueKey<String> &&
          (widget.key! as ValueKey<String>).value.startsWith("clip:tick:"),
    );
    await tester.drag(tick, const Offset(24, 0));
    await tester.pump();
    final offset = talk
        .read()
        .clips
        .firstWhere((clip) => clip.id == "tick")
        .offset;
    expect(
      (offset - 400.ms).inMilliseconds.abs(),
      lessThan(17),
      reason:
          "dragging the tick 24 px should move it 300 ms later, got $offset",
    );
    expect(
      studio.timeline.stageOf(0, 1)!.length,
      greaterThan(orbit.length),
      reason: "the studio shows its own write at once",
    );
  });

  testWidgets(
    "dragging a sound onto voice links it and fixed time releases it",
    (tester) async {
      final studio = await _open(tester, talk);
      Finder block(String id) => find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith("clip:$id:"),
      );
      final before = studio.timeline.clips
          .firstWhere((p) => p.clip.id == "tick")
          .start;
      await tester.drag(
        block("tick"),
        tester.getCenter(block("Launch/intro")) -
            tester.getCenter(block("tick")),
      );
      await tester.pumpAndSettle();
      expect(
        studio.selectedClip?.parentId,
        "Launch/intro",
        reason: "dropping on a voice should follow it",
      );
      expect(
        studio.placement?.start,
        before,
        reason: "relinking should keep the audible position",
      );
      final voice = studio.voiceOf("Launch/intro")!;
      studio.setClip(voice.copyWith(offset: 200.ms));
      await tester.pump();
      expect(
        studio.placement?.start,
        before + 200.ms,
        reason: "the sound should follow the take",
      );
      await tester.tap(find.byKey(const ValueKey("placement")));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Fixed time").last);
      await tester.pumpAndSettle();
      studio.setClip(voice);
      await tester.pump();
      expect(
        studio.placement?.start,
        before + 200.ms,
        reason: "a fixed sound ignores subsequent edits to the voice",
      );
      expect(
        talk.read().clips.firstWhere((c) => c.id == "tick").key,
        StudioClip.fixed,
        reason: "the placement persists to studio.db",
      );
    },
  );

  testWidgets("snap catches the playhead and N releases it without rebinding", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    final tick = studio.timeline.clips.firstWhere((p) => p.clip.id == "tick");
    final block = find.byKey(ValueKey("clip:tick:${tick.key}"));
    studio.seek(tick.start + 350.ms, sound: false);
    await tester.pump();
    await tester.drag(block, const Offset(24, 0));
    await tester.pump();
    expect(
      studio.placement!.start,
      studio.playhead,
      reason: "the playhead is four pixels from the drop",
    );
    await studio.undo();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.pump();
    await tester.drag(block, const Offset(24, 0));
    await tester.pump();
    expect(
      studio.placement!.start,
      tick.start + 300.ms,
      reason: "without snapping 24 pixels should move the sound 300 ms",
    );
    expect(
      studio.selectedClip!.key,
      tick.clip.key,
      reason: "snapping should never replace the attachment",
    );
  });

  testWidgets(
    "source editing replaces the tracks and restores the talk clock",
    (tester) async {
      final studio = await _open(tester, talk);
      studio.seek(300.ms, sound: false);
      await tester.pump();
      final block = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith("clip:Launch/intro:"),
      );
      final ruler = find.byKey(const ValueKey("studio_ruler"));
      final top = tester.getTopLeft(ruler).dy;
      await tester.tap(block);
      await tester.pump(80.ms);
      await tester.tap(block);
      await tester.pump();
      final source = find.byKey(const ValueKey("source_view"));
      expect(
        ruler,
        findsNothing,
        reason: "source editing uses the timeline panel",
      );
      expect(
        tester.getTopLeft(source).dy,
        top,
        reason: "the preview should keep its height",
      );
      await tester.dragFrom(
        tester.getTopLeft(source) +
            Offset(16 + (tester.getSize(source).width - 32) / 12, 100),
        const Offset(50, 0),
      );
      await tester.pump();
      final trim = studio.selectedClip!;
      expect(
        trim.offset,
        greaterThan(Duration.zero),
        reason: "trimming the left edge preserves sample alignment",
      );
      await tester.drag(source, const Offset(25, 0));
      await tester.pump();
      final slipped = studio.selectedClip!;
      expect(
        slipped.offset,
        trim.offset,
        reason: "slipping leaves placement unchanged",
      );
      expect(
        slipped.cutIn,
        lessThan(trim.cutIn!),
        reason: "dragging right reveals earlier audio",
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(
        studio.playhead,
        300.ms,
        reason: "Escape restores the talk playhead",
      );
      expect(ruler, findsOneWidget, reason: "Escape restores the tracks");
      await studio.undo();
      expect(
        studio.selectedClip,
        trim,
        reason: "one undo reverses only the slip",
      );
    },
  );

  testWidgets("the side panel changes gain and cut", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    studio.select(const SelectedClip("Launch/intro"));
    await tester.pump();

    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey("inspector_in")),
        matching: find.byType(TextField),
      ),
      "200ms",
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey("inspector_out")),
        matching: find.byType(TextField),
      ),
      "1200ms",
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    final gain = find.byKey(const ValueKey("inspector_gain"));
    final drag = await tester.startGesture(tester.getCenter(gain));
    await drag.moveBy(const Offset(-60, 0));
    await tester.pump();
    final preview = tester.widget<Slider>(gain).value;
    expect(preview, lessThan(0), reason: "the thumb should follow the drag");
    expect(
      find.text("Gain ${preview.toStringAsFixed(1)} dB"),
      findsOneWidget,
      reason: "the readout should match the thumb before release",
    );
    expect(
      talk
          .read()
          .clips
          .firstWhere((clip) => clip.track == ClipTrack.voice)
          .gain,
      0,
      reason: "dragging should leave the saved gain alone until release",
    );
    await drag.up();
    await tester.pump();

    final voice = talk.read().clips.firstWhere(
      (clip) => clip.track == ClipTrack.voice,
    );
    expect(voice.cutIn, 200.ms, reason: "the cut in should be written");
    expect(voice.cutOut, 1200.ms, reason: "the cut out should be written");
    expect(
      voice.offset,
      200.ms,
      reason: "the retained voice samples stay in sync",
    );
    expect(voice.gain, preview, reason: "release should save the preview");
    expect(
      (studio.timeline.stageOf(0, 0)!.length - 1200.ms).abs(),
      lessThan(17.ms),
      reason: "the stage lasts through the offset and retained audio",
    );
  });

  testWidgets("the inspector shows a hold's own length", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    studio
      ..setHold(_orbit, 4010.ms)
      ..select(const SelectedStage(_orbit));
    await tester.pump();
    await tester.pump();

    final field = tester.widget<TextField>(
      find.descendant(
        of: find.byKey(const ValueKey("inspector_hold")),
        matching: find.byType(TextField),
      ),
    );
    expect(
      field.controller!.text,
      "4.01s",
      reason:
          "a hold of 4.01s should read as set, not as the whole frames it "
          "presses next on",
    );
    expect(
      studio.timeline.stageOf(0, 1)!.length,
      greaterThan(4010.ms),
      reason: "the stage itself presses next on the nearest whole frame",
    );
  });

  testWidgets("undo and redo restore the cells", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    studio.select(const SelectedStage("Launch/orbit"));
    await tester.pump();
    final before = studio.timeline.stageOf(0, 1)!.length;
    final code = (before.inMicroseconds / 1000).round().ms;

    await tester.sendKeyEvent(LogicalKeyboardKey.period);
    await tester.sendKeyEvent(LogicalKeyboardKey.period);
    await tester.pump();
    Duration? hold() => talk.read().settings.valueOf<Duration>(
      StudioSetting.hold,
      "Launch/orbit",
    );
    expect(hold(), code + 20.ms, reason: "two periods nudge 20 ms later");

    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.pump();
    expect(hold(), code + 10.ms, reason: "Z undoes the last nudge");
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.pump();
    expect(hold(), isNull, reason: "Z again gives the stage back to its code");

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(hold(), code + 10.ms, reason: "shift Z redoes the first nudge");
  });

  testWidgets("an agent's CLI change appears live with a toast", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);

    StudioStore.create(talk.db)
      ..apply(
        StudioChange([
          RowEdit.cell(StudioSetting.hold.on("Launch/orbit"), 4.seconds),
        ]),
      )
      ..close();
    talk.follow();
    await tester.pump();

    expect(
      (studio.timeline.stageOf(0, 1)!.length - 4.seconds).abs(),
      lessThan(17.ms),
      reason: "the timeline should follow the file another process wrote",
    );
    expect(
      find.textContaining("hold of Launch/orbit"),
      findsOneWidget,
      reason: "the toast should name what the agent changed",
    );
    await tester.pump(StudioController.toastTime + 100.ms);
    expect(
      find.byKey(const ValueKey("studio_toast")),
      findsNothing,
      reason: "the toast goes after a few seconds",
    );
  });

  testWidgets("recording a take adds a sound by content and a voice clip", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    studio.select(const SelectedStage("Launch/orbit"));
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pump();
    expect(studio.recording, isTrue, reason: "R records on the stage");
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.runAsync(() => Future<void>.delayed(50.ms));
    await tester.pump();

    final voice = talk.read().clips.where(
      (clip) => clip.track == ClipTrack.voice && clip.key == _orbit,
    );
    expect(voice, hasLength(1), reason: "the take is the orbit's voice");
    final file = File("${talk.folder}/${voice.single.played.file}");
    expect(
      file.existsSync(),
      isTrue,
      reason: "the take is copied into the talk's audio folder",
    );
    expect(
      voice.single.played.hash,
      file.sha256Hex,
      reason: "the take's sound is named by its content",
    );
    expect(
      voice.single.played.length,
      500.ms,
      reason: "24000 samples at 48 kHz are half a second",
    );
  });

  testWidgets("recording over a voice asks before replacing it", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    studio.select(const SelectedStage("Launch/intro"));
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pumpAndSettle();
    expect(
      find.text("Replace the voice?"),
      findsOneWidget,
      reason: "a stage with a voice asks before a new take replaces it",
    );
    await tester.tap(find.byKey(const ValueKey("replace_cancel")));
    await tester.pumpAndSettle();
    expect(studio.recording, isFalse, reason: "keeping it records nothing");

    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("replace_confirm")));
    await tester.pumpAndSettle();
    expect(studio.recording, isTrue, reason: "confirming starts the take");
  });

  testWidgets("the studio uses a dark canvas and launcher typography", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _open(tester, talk);

    final background = tester.widget<ColoredBox>(
      find.byKey(const ValueKey("studio")),
    );
    expect(
      background.color,
      const Color(0xFF101217),
      reason: "the canvas should recede behind the preview and controls",
    );
    final title = tester.widget<Text>(find.text("Launch").first);
    expect(
      title.style?.fontFamily,
      ibmPlexSansFamily,
      reason: "the studio's text is the chrome's typeface",
    );
    expect(
      find.byType(ChromeKeyHint),
      findsWidgets,
      reason: "the key hints are the chrome's key caps",
    );
    final playhead = tester.widget<ColoredBox>(
      find.descendant(
        of: find.byKey(const ValueKey("studio_playhead")),
        matching: find.byType(ColoredBox),
      ),
    );
    expect(
      playhead.color,
      ChromeColors.ink,
      reason: "the playhead is the chrome's red",
    );
  });

  testWidgets("an undo keeps what another process changed since", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    studio.select(const SelectedStage(_orbit));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.period);
    await tester.pump();
    studio.setLength(_drift, 300.ms);
    await tester.pump();

    StudioStore.create(talk.db)
      ..apply(
        StudioChange([RowEdit.cell(StudioSetting.hold.on(_orbit), 5.seconds)]),
      )
      ..close();
    talk.follow();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.pump();

    expect(
      talk.read().settings.valueOf<Duration>(StudioSetting.hold, _orbit),
      5.seconds,
      reason: "the agent's hold should survive the undo of the nudge",
    );
    expect(
      talk.read().settings.valueOf<Duration>(StudioSetting.length, _drift),
      isNull,
      reason: "the length nobody else changed should be undone",
    );
    expect(
      studio.toast,
      contains("Undo skipped hold of $_orbit"),
      reason: "the studio should say the undo skipped the hold",
    );
  });

  testWidgets("undo while an edit is still written undoes that edit and "
      "keeps its redo", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    final hold = StudioSetting.hold.on(_orbit);
    studio.setHold(_orbit, 3.seconds);
    await tester.pump();
    talk.held!.holding = true;
    studio.setHold(_orbit, 4.seconds);
    await tester.pump();

    var undone = false;
    unawaited(studio.undo().then((_) => undone = true));
    await tester.pump();
    talk.held!.release();
    await tester.pump();
    await tester.pump();

    expect(undone, isTrue, reason: "the undo should complete");
    expect(
      talk.read().settings.cells[hold],
      3.seconds,
      reason: "the undo should undo the nudge that was still written",
    );
    expect(
      studio.canRedo,
      isTrue,
      reason: "the nudge's late result should not clear the undo's redo",
    );
    await studio.redo();
    await tester.pump();
    expect(
      talk.read().settings.cells[hold],
      4.seconds,
      reason: "the redo should do the nudge again",
    );
  });

  testWidgets("a skipped undo of a field edit says what it skipped and "
      "completes", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    final tick = studio.layer.clips.singleWhere((clip) => clip.id == "tick");
    studio.setClip(tick.copyWith(gain: -3));
    await tester.pump();

    StudioStore.create(talk.db)
      ..apply(
        StudioChange([
          RowEdit.clipFields(tick.copyWith(gain: -9), {ClipField.gain}),
        ]),
      )
      ..close();
    talk.follow();
    await tester.pump();
    var undone = false;
    unawaited(studio.undo().then((_) => undone = true));
    await tester.pump();
    await tester.pump();

    expect(
      undone,
      isTrue,
      reason: "the undo should complete even though it was skipped",
    );
    expect(
      studio.toast,
      contains("Undo skipped gain of tick"),
      reason: "the studio should say the undo skipped the gain",
    );
    expect(
      talk.read().clips.singleWhere((clip) => clip.id == "tick").gain,
      -9,
      reason: "the agent's gain should stay",
    );
  });

  testWidgets("the studio never shows an undo the file then skips", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    studio.setHold(_orbit, 3.seconds);
    await tester.pump();

    StudioStore.create(talk.db)
      ..apply(
        StudioChange([RowEdit.cell(StudioSetting.hold.on(_orbit), 5.seconds)]),
      )
      ..close();
    talk.follow();
    await tester.pump();
    unawaited(studio.undo());

    expect(
      studio.layer.settings.valueOf<Duration>(StudioSetting.hold, _orbit),
      5.seconds,
      reason:
          "while the undo is written the studio should already show the "
          "agent's hold it keeps, not the hold of the code",
    );
    await tester.pump();
  });

  testWidgets("a missing audio file mutes only its clip and is said once", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    talk.audio.missing.add(talk.tick.hash);

    studio
      ..seek(Duration.zero, sound: false)
      ..togglePlay();
    await tester.pump();
    expect(
      [for (final play in talk.audio.played.last) play.placed.clip.id],
      containsAll(["Launch/intro", "tick"]),
      reason: "every clip is asked to play; the audio mutes the missing one",
    );
    expect(
      studio.toast,
      contains("Cannot play tick"),
      reason: "the studio should say which sound cannot play",
    );
    studio.togglePlay();
    await tester.pump(StudioController.toastTime);
    studio.togglePlay();
    await tester.pump();
    expect(
      studio.toast,
      isNull,
      reason: "a sound that still cannot play is said only once",
    );
    studio.togglePlay();

    talk.audio.missing.clear();
    studio.togglePlay();
    await tester.pump();
    talk.audio.missing.add(talk.tick.hash);
    studio
      ..togglePlay()
      ..togglePlay();
    await tester.pump();
    expect(
      studio.toast,
      contains("Cannot play tick"),
      reason: "a sound that played and went missing again is said again",
    );
    studio.togglePlay();
    await tester.pump(StudioController.toastTime);
  });

  test("a sound that does not load is loaded again once it is there", () async {
    var there = false;
    final loads = <String>[];
    final prepared = <String>[];
    const folders = AudioFolders(talk: "/talk", library: "/sounds");
    final sounds = SoundLoads<String>(
      folders,
      prepare: (placed) async {
        prepared.add(folders.pathOf(placed));
        return folders.pathOf(placed);
      },
      load: (path) async {
        loads.add(path);
        if (path.contains(talk.tick.hash) && !there) {
          throw const FileSystemException("not pulled");
        }
        return path;
      },
      exists: (path) => !path.contains(talk.voice.hash) || there,
    );
    PlacedClip placed(StudioSound sound, {int cents = 0}) => PlacedClip(
      StudioClip(
        id: sound.name,
        track: ClipTrack.sound,
        key: _drift,
        sound: TalkSound(sound),
      ),
      sound,
      _drift,
      Duration.zero,
      cents: cents,
    );

    expect(
      await sounds.of(placed(talk.voice)),
      isNull,
      reason: "a sound whose file is missing does not load",
    );
    expect(
      await sounds.of(placed(talk.tick)),
      isNull,
      reason: "a sound whose file does not load is left out",
    );
    there = true;
    expect(
      await sounds.of(placed(talk.voice)),
      "/talk/${talk.voice.file}",
      reason: "a sound loads once its file is there",
    );
    expect(
      await sounds.of(placed(talk.tick)),
      "/talk/${talk.tick.file}",
      reason: "a sound that failed to load is loaded again",
    );
    await sounds.of(placed(talk.tick));
    expect(
      loads.where((path) => path.contains(talk.tick.hash)),
      hasLength(2),
      reason: "a sound that loaded is loaded only once",
    );

    final shifted = "/talk/${AudioFolders.pitched}/${talk.tick.hash}_24.wav";
    expect(
      await sounds.of(placed(talk.tick, cents: 24)),
      shifted,
      reason:
          "a shifted pick should load its rendered shift, played at its own "
          "speed",
    );
    await sounds.of(placed(talk.tick, cents: 24));
    expect(
      (prepared.where((path) => path == shifted).length, loads.last),
      (1, shifted),
      reason:
          "a shift should be rendered and loaded once, apart from its source",
    );
  });

  testWidgets("scrubbing plays the sound under the playhead for a moment", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    final voice = studio.timeline.clips.firstWhere(
      (placed) => placed.clip.track == ClipTrack.voice,
    );

    studio.seek(voice.start + 300.ms);
    await tester.pump();
    final scrub = talk.audio.played.last.single;
    expect(scrub.placed.clip.id, "Launch/intro", reason: "the voice sounds");
    expect(scrub.delay, Duration.zero, reason: "a scrub sounds at once");
    expect(scrub.seek, 300.ms, reason: "from the playhead into the voice");
    expect(
      scrub.plays,
      ClipMix.scrubLength,
      reason: "a scrub sounds for its length",
    );

    studio.seek(voice.end - 50.ms);
    await tester.pump();
    expect(
      talk.audio.played.last.single.plays,
      50.ms,
      reason: "a scrub at the end of a clip stops where the clip ends",
    );
    final count = talk.audio.played.length;
    studio.seek(voice.start + 10.ms, sound: false);
    await tester.pump();
    expect(
      talk.audio.played,
      hasLength(count),
      reason: "a seek without sound plays nothing",
    );
  });

  Future<StudioController> recordOrbit(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    studio.select(const SelectedStage(_orbit));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pump();
    return studio;
  }

  void expectKept(String how) {
    expect(
      talk.read().clips.where(
        (clip) => clip.track == ClipTrack.voice && clip.key == _orbit,
      ),
      hasLength(1),
      reason: "closing the studio with $how should keep the take as the voice",
    );
    expect(
      talk.recorder.recording,
      isNull,
      reason: "closing the studio with $how should turn the microphone off",
    );
    expect(
      talk.takes(),
      isEmpty,
      reason: "closing the studio with $how should leave no take behind",
    );
  }

  testWidgets("closing the studio with S while recording keeps the take", (
    tester,
  ) async {
    final studio = await recordOrbit(tester);
    expect(studio.recording, isTrue, reason: "R records on the stage");

    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.runAsync(() => Future<void>.delayed(50.ms));
    await tester.pump();

    expect(find.byType(StudioScreen), findsNothing, reason: "S closes it");
    expectKept("S");
  });

  testWidgets("closing the studio with its button while recording keeps "
      "the take", (tester) async {
    await recordOrbit(tester);

    await tester.tap(find.byKey(const ValueKey("studio_toggle")));
    await tester.runAsync(() => Future<void>.delayed(50.ms));
    await tester.pump();

    expectKept("its button");
  });

  testWidgets("leaving the talk with Escape while recording keeps the take", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      LauncherApp(
        talks: const [_deck],
        themeMemory: ThemeModeMemory.none,
        studios: {_deck: TalkStudio(talk.layer, openSession: talk.session)},
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump();
    final studio =
        tester.widget<StudioScreen>(find.byType(StudioScreen)).controller
          ..select(const SelectedStage(_orbit));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pump();
    expect(studio.recording, isTrue, reason: "R records on the stage");

    Actions.invoke(
      tester.element(find.byType(TalkView)),
      const DismissIntent(),
    );
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(50.ms));
    await tester.pump();

    expect(
      find.byType(StudioScreen),
      findsNothing,
      reason: "Escape goes back to the picker",
    );
    expectKept("Escape");
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("a second R while the recorder starts starts nothing", (
    tester,
  ) async {
    talk.recorder.starting = Completer();
    final studio = await recordOrbit(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pump();

    expect(
      talk.recorder.starts,
      1,
      reason: "R while the first start is pending should not start again",
    );
    talk.recorder.starting!.complete(true);
    await tester.pump();
    expect(studio.recording, isTrue, reason: "the first start records");
  });

  testWidgets("closing the studio while the recorder starts stops it", (
    tester,
  ) async {
    talk.recorder.starting = Completer();
    await recordOrbit(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump();
    talk.recorder.starting!.complete(true);
    await tester.runAsync(() => Future<void>.delayed(50.ms));
    await tester.pump();

    expect(
      talk.recorder.recording,
      isNull,
      reason: "a start that completes after the studio closed is stopped",
    );
    expect(talk.recorder.stops, 1, reason: "the recorder is stopped once");
    expect(
      talk.recorder.events,
      ["start", "started", "stop", "dispose"],
      reason:
          "the session should let go of the recorder only after the start "
          "that was pending completed and was stopped",
    );
    expect(
      talk.read().clips.where((clip) => clip.key == _orbit),
      isEmpty,
      reason: "a take that never began records nothing",
    );
    expect(talk.takes(), isEmpty, reason: "its take file is removed");
  });

  testWidgets("a recorder that fails to start shows an error", (tester) async {
    talk.recorder.failure = Exception("no input device");
    final studio = await recordOrbit(tester);

    expect(studio.recording, isFalse, reason: "nothing records");
    expect(
      studio.error,
      contains("no input device"),
      reason: "the studio should say why the microphone did not start",
    );
    expect(
      find.byKey(const ValueKey("studio_error")),
      findsOneWidget,
      reason: "the error shows in the top bar",
    );
  });

  testWidgets("holding a nudge key says nothing of the studio's own edits", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    studio.select(const SelectedStage(_orbit));
    await tester.pump();
    final code = studio.selectedStage!.length;

    for (var repeat = 0; repeat < 6; repeat++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.period);
      talk.follow();
    }
    await tester.pump();

    expect(
      studio.toast,
      isNull,
      reason: "an own edit should never be told as another process's change",
    );
    expect(
      talk.read().settings.valueOf<Duration>(StudioSetting.hold, _orbit),
      code + 60.ms,
      reason: "every repeat of the key should move the hold on",
    );
    expect(
      studio.layer,
      talk.read(),
      reason: "the studio should show what the file holds",
    );
  });

  testWidgets("an own edit builds the timeline once, as it is sent", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    studio.select(const SelectedStage(_orbit));
    await tester.pump();

    studio.nudge(1);
    final sent = studio.timeline;
    await tester.pump();

    expect(
      talk.read().settings.valueOf<Duration>(StudioSetting.hold, _orbit),
      studio.selectedStage!.hold,
      reason: "the nudge should be written by now",
    );
    expect(
      identical(studio.timeline, sent),
      isTrue,
      reason:
          "the write of an own edit that holds what was sent should not "
          "build the timeline again",
    );
  });

  testWidgets("an outside change between two own edits gets its toast", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    studio.select(const SelectedStage(_orbit));
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.period);
    await tester.pump();
    StudioStore.create(talk.db)
      ..apply(
        StudioChange([
          RowEdit.cell(StudioSetting.hold.on("Launch/intro"), 4.seconds),
        ]),
      )
      ..close();
    await tester.sendKeyEvent(LogicalKeyboardKey.period);
    await tester.pump();

    expect(
      studio.layer.settings.cells[StudioSetting.hold.on("Launch/intro")],
      4.seconds,
      reason: "the outside change should show",
    );
    expect(
      studio.toast,
      contains("hold of Launch/intro"),
      reason:
          "an outside change should get its toast also when an own write "
          "brings it before the owner looked",
    );
  });

  testWidgets("an agent's gain change survives a studio nudge of that clip", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    studio.select(const SelectedClip("tick"));
    await tester.pump();

    StudioStore.create(talk.db)
      ..update(
        (held) => StudioChange([
          RowEdit.clip(
            "tick",
            held.layer.clips
                .firstWhere((clip) => clip.id == "tick")
                .copyWith(gain: -6),
          ),
        ]),
      )
      ..close();
    await tester.sendKeyEvent(LogicalKeyboardKey.period);
    await tester.pump();

    final tick = talk.read().clips.firstWhere((clip) => clip.id == "tick");
    expect(
      (tick.offset, tick.gain),
      (110.ms, -6.0),
      reason: "the nudge should move the tick and keep the agent's gain",
    );
  });

  testWidgets("a take survives a write that fails", (tester) async {
    final studio = await recordOrbit(tester);
    studio.setLength(_drift, 300.ms);
    await tester.pump();
    File(talk.db).renameSync("${talk.db}.away");

    await tester.runAsync(() async {
      await studio.stopRecording();
    });
    await tester.pump();

    expect(
      talk.takes(),
      hasLength(1),
      reason: "the take should stay in build/studio_takes",
    );
    expect(
      studio.error,
      allOf(
        contains(talk.takes().single.path),
        contains("presentor studio clip add"),
      ),
      reason: "the studio should say where the take is and how to add it",
    );
  });

  testWidgets("an undo that cannot be written keeps its entry", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    studio.select(const SelectedStage(_orbit));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.period);
    await tester.pump();
    File(talk.db).renameSync("${talk.db}.away");

    await tester.runAsync(studio.undo);
    expect(
      studio.canUndo,
      isTrue,
      reason: "an undo that failed should keep its entry",
    );
    File("${talk.db}.away").renameSync(talk.db);
    unawaited(studio.undo());
    await tester.pump();
    expect(
      talk.read().settings.valueOf<Duration>(StudioSetting.hold, _orbit),
      isNull,
      reason: "the next undo should undo the nudge the failed one kept",
    );
  });

  testWidgets("a redo that cannot be written keeps its entry", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    studio.select(const SelectedStage(_orbit));
    await tester.pump();
    final code = studio.selectedStage!.length;
    await tester.sendKeyEvent(LogicalKeyboardKey.period);
    await tester.pump();
    unawaited(studio.undo());
    await tester.pump();
    File(talk.db).renameSync("${talk.db}.away");

    await tester.runAsync(studio.redo);
    expect(
      studio.canRedo,
      isTrue,
      reason: "a redo that failed should keep its entry",
    );
    File("${talk.db}.away").renameSync(talk.db);
    unawaited(studio.redo());
    await tester.pump();
    expect(
      talk.read().settings.valueOf<Duration>(StudioSetting.hold, _orbit),
      code + 10.ms,
      reason: "the next redo should bring back the nudge the failed one kept",
    );
  });

  testWidgets("the app going away while recording keeps the take", (
    tester,
  ) async {
    final studio = await recordOrbit(tester);
    expect(studio.recording, isTrue, reason: "R records on the stage");

    await tester.pumpWidget(const SizedBox());
    await tester.pump(10.ms);
    await tester.runAsync(() => Future<void>.delayed(100.ms));
    await tester.pump(10.ms);

    expect(
      talk.read().clips.where(
        (clip) => clip.track == ClipTrack.voice && clip.key == _orbit,
      ),
      hasLength(1),
      reason: "the take should be kept when the app goes away",
    );
    expect(
      talk.takes(),
      isEmpty,
      reason: "the kept take should leave no file behind",
    );
  });

  testWidgets("quitting the app while recording keeps the take", (
    tester,
  ) async {
    await recordOrbit(tester);

    late final AppExitResponse response;
    await tester.runAsync(
      () async => response = await tester.binding.handleRequestAppExit(),
    );
    await tester.pump(10.ms);

    expect(response, AppExitResponse.exit, reason: "the app should still quit");
    expect(
      talk.read().clips.where(
        (clip) => clip.track == ClipTrack.voice && clip.key == _orbit,
      ),
      hasLength(1),
      reason: "the take should be the stage's voice before the app quits",
    );
    expect(
      talk.takes(),
      isEmpty,
      reason: "the kept take should leave no file behind",
    );
  });

  testWidgets("quitting while the studio closes keeps the take", (
    tester,
  ) async {
    await recordOrbit(tester);
    final stopping = talk.recorder.stopping = Completer<void>();

    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    int? voices;
    AppExitResponse? response;
    unawaited(
      tester.binding.handleRequestAppExit().then((answer) {
        voices = talk
            .read()
            .clips
            .where(
              (clip) => clip.track == ClipTrack.voice && clip.key == _orbit,
            )
            .length;
        response = answer;
      }),
    );
    for (var frame = 0; frame < 5; frame++) {
      await tester.runAsync(() => Future<void>.delayed(10.ms));
      await tester.pump(10.ms);
    }
    expect(
      response,
      isNull,
      reason: "the app should wait while the closing studio stops the take",
    );

    stopping.complete();
    for (var frame = 0; frame < 20 && response == null; frame++) {
      await tester.runAsync(() => Future<void>.delayed(10.ms));
      await tester.pump(10.ms);
    }

    expect(response, AppExitResponse.exit, reason: "the app should still quit");
    expect(
      voices,
      1,
      reason: "the take should be the stage's voice before the app quits",
    );
  });

  testWidgets("a session whose microphone fails to let go still closes", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    talk.recorder.disposeFailure = Exception("the microphone is gone");
    await _open(tester, talk);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.runAsync(() => Future<void>.delayed(10.ms));
    await tester.pump();

    expect(
      tester.takeException(),
      isNull,
      reason: "a part that fails to let go should not fail the app",
    );
    expect(
      talk.files.writers,
      0,
      reason: "the file should be let go even when the microphone was not",
    );
    AppExitResponse? response;
    await tester.runAsync(() async {
      response = await tester.binding.handleRequestAppExit();
    });
    expect(
      response,
      AppExitResponse.exit,
      reason: "the app should still quit after a studio that failed to close",
    );
  });

  testWidgets("quitting while a session fails to let go still quits", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    talk.recorder.disposeFailure = Exception("the microphone is gone");
    await _open(tester, talk);

    AppExitResponse? response;
    await tester.runAsync(() async {
      response = await tester.binding.handleRequestAppExit();
    });

    expect(
      response,
      AppExitResponse.exit,
      reason: "the app should quit even when the open studio fails to end",
    );
    expect(
      talk.files.writers,
      0,
      reason: "the file should be let go even when the microphone was not",
    );
  });

  testWidgets("every S opens a writer of the file and closes it again", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    studio.select(const SelectedStage(_orbit));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.period);
    await tester.pump();
    final connections = StudioStore.connections;

    for (var open = 0; open < 3; open++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.pump();
      tester
          .widget<StudioScreen>(find.byType(StudioScreen))
          .controller
          .setHold(_orbit, (open + 1).seconds);
      await tester.pump();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pump();
    await tester.pump();

    expect(talk.sessions, 4, reason: "every S should open its own session");
    expect(
      talk.files.writers,
      0,
      reason: "every closed session should close its writer of the file",
    );
    expect(
      StudioStore.connections,
      connections,
      reason: "sessions should write through the one store of the file",
    );
  });

  testWidgets("a waveform is read again once its file arrives", (tester) async {
    talk.audio.missing.add(talk.voice.hash);
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    await tester.pump();
    final asked = talk.audio.peaksAsked[talk.voice.hash] ?? 0;

    talk.audio.missing.clear();
    studio.seek(10.ms, sound: false);
    await tester.pump();
    await tester.pump();

    expect(
      talk.audio.peaksAsked[talk.voice.hash],
      greaterThan(asked),
      reason: "a waveform that could not be read should be read again",
    );
  });

  test("one describer says what changed and what was skipped", () {
    final hold = StudioSetting.hold.on(_orbit);
    final before = StudioLayer(Overrides({hold: 2.seconds}), const []);
    final after = StudioLayer(Overrides({hold: 3500.ms}), const []);

    expect(
      describeChange(before.changeTo(after)),
      "hold of $_orbit 2000ms → 3500ms",
      reason:
          "a change between two layers says what each cell was and is, as "
          "the CLI writes it",
    );
    expect(
      describeChange(StudioChange([RowEdit.cell(hold, 2.seconds)])),
      "hold of $_orbit",
      reason: "a change that does not say what was names only the cell",
    );
    final sound = _sound("tick", 200.ms);
    final tick = StudioClip(
      id: "tick",
      track: ClipTrack.sound,
      key: _drift,
      sound: TalkSound(sound),
    );
    expect(
      describeChange(
        StudioChange([
          RowEdit.clipFields(tick.copyWith(gain: -3), {
            ClipField.gain,
          }, were: tick.copyWith(gain: -9)),
        ]),
      ),
      "gain of tick -9dB → -3dB",
      reason: "a patch of a column says that column, also one an undo skipped",
    );
  });
}
