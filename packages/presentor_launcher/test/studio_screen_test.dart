import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:math";
import "dart:ui" show AppExitResponse, PointerDeviceKind;

import "package:crypto/crypto.dart";
import "package:flutter/foundation.dart";
import "package:flutter/gestures.dart"
    show PointerScrollEvent, kSecondaryButton;
import "package:flutter/rendering.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/presentor_launcher.dart";
import "package:presentor_launcher/src/launcher_app.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_screen.dart";
import "package:presentor_launcher/src/studio/studio_selection.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio/studio_session_io.dart";
import "package:presentor_launcher/src/studio/studio_time.dart";
import "package:presentor_launcher/src/studio_live_io.dart";
import "package:presentor_launcher/src/studio_live_none.dart" as none;
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_studio/testing.dart";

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

const _orbit = "Launch/orbit";
const _drift = "$_orbit/drift";

const _deck = Deck(
  title: "Launch",
  slides: [_Launch()],
  designSize: Size(320, 180),
);

const _whoosh = SoundKind("whoosh", importance: SoundImportance.low);

class _Kinds extends Slide {
  const _Kinds([
    this.kind = _whoosh,
    this.length = const Duration(milliseconds: 600),
  ]);

  final SoundKind kind;
  final Duration length;

  @override
  String get id => "Kinds";

  @override
  Widget build(BuildContext context) => const Center(child: Text("kinds"));

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("hit", (ref) sync* {
      yield ref.beat(
        "swoosh",
        length,
        (time) => _height(1.0, time),
        sounds: [kind],
      );
    });
  }
}

const _kindDeck = Deck(
  title: "Kinds",
  slides: [_Kinds()],
  designSize: Size(320, 180),
);

const _chimeDeck = Deck(
  title: "Chime",
  slides: [_Kinds(SoundKind("chime"))],
  designSize: Size(320, 180),
);

const _slideDeck = Deck(
  title: "Slide",
  slides: [_Kinds(_whoosh, Duration(milliseconds: 300))],
  designSize: Size(320, 180),
);

const _strokeDeck = Deck(
  title: "Stroke",
  slides: [
    _Kinds(
      SoundKind("whoosh", ending: SoundEnding.beat),
      Duration(milliseconds: 60),
    ),
  ],
  designSize: Size(320, 180),
);

/// A slide too long to play within a frame.
class _LongSlide extends Slide {
  const _LongSlide();

  @override
  String get id => "Long";

  @override
  Widget build(BuildContext context) => const Center(child: Text("long"));

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    for (final name in ["one", "two", "three"]) {
      yield ref.stage(name, (ref) sync* {
        for (var part = 0; part < 4; part++) {
          yield ref.beat("part$part", 2.minutes, (time) => _height(1, time));
        }
      });
    }
  }
}

class _Overlaps extends Slide {
  const _Overlaps();

  @override
  String get id => "Overlaps";

  @override
  Widget build(BuildContext context) => const Center(child: Text("both"));

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("both", (ref) sync* {
      yield [
        Beat("long", 2.seconds, (time) => _height(1, time)),
        Beat("short", 500.ms, wait).delayed(500.ms),
      ].all();
    });
    yield ref.stage("alone", (ref) sync* {
      yield ref.beat("later", 40.seconds, (time) => _height(2, time));
    });
  }
}

const _overlapDeck = Deck(
  title: "Overlaps",
  slides: [_Overlaps()],
  designSize: Size(320, 180),
);

const _longDeck = Deck(
  title: "Long",
  slides: [_LongSlide()],
  designSize: Size(320, 180),
);

/// Audio that plays nothing and remembers what it was asked to play and
/// whose waveforms it was asked for; the sounds of [missing] do not load.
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
  StudioFileBroken? get broken => _file.broken;

  @override
  Future<void> repair() => _file.repair();

  @override
  Future<StudioSound> measure(String path, {required String name}) =>
      _file.measure(path, name: name);

  @override
  Future<void> addToLibrary(StudioSound sound, String path, {String? group}) =>
      _file.addToLibrary(sound, path, group: group);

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
const _halfSecond = Offset(40, 0);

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
  /// tones that swell for 100 ms, their audio in `sounds/audio`.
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
              (sin(2 * pi * hertz * i / 48000) * 8000 * min(1, i / 4800))
                  .round(),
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
  final audio = RecordingStudioAudio();
  late final recorder = _Recorder();

  String get db => "$folder/studio.db";

  /// The layer the owner follows.
  ValueListenable<StudioLayer> get layer => files.followed["launch"]!.live;

  /// How many sessions opened.
  int sessions = 0;
  Future<StudioSound> Function(String)? readAudio;

  /// A studio session of the talk, as S opens one: a writer of its file,
  /// with the talk's audio and recorder.
  StudioSession session() {
    sessions++;
    final writer = files.writerOf("launch");
    return StudioSession(
      readAudio: readAudio ?? (path) async => File(path).measured(name: "new"),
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

/// Scrolls the wheel by [delta] over the timeline's voice track, or at [at].
Future<void> _wheel(WidgetTester tester, Offset delta, {Offset? at}) async {
  await tester.sendEventToBinding(
    PointerScrollEvent(
      position:
          at ?? tester.getCenter(find.byKey(const ValueKey("track:Voice"))),
      scrollDelta: delta,
    ),
  );
  await tester.pump();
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

/// The box to type in of the field called [label].
Finder _typedIn(String label) => find.descendant(
  of: find.byWidgetPredicate(
    (widget) => widget is KnobEntry<String> && widget.edit.label == label,
    description: "the field $label",
  ),
  matching: find.byType(TextField),
);

void main() {
  late _Talk talk;

  setUp(() => talk = _Talk());
  tearDown(() => talk.delete());

  Finder clipBlock(String id) => find.byWidgetPredicate(
    (w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith("clip:$id:"),
  );

  testWidgets("go to time and mark a range from the keyboard", (tester) async {
    final studio = await _open(tester, talk);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey("seek_time"));
    await tester.enterText(field, "00:00.450");
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(studio.playhead, 450.ms, reason: "The clock accepts a precise time");
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("studio_time")));
    await tester.pumpAndSettle();
    await tester.enterText(field, "1.2");
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyO);
    await tester.pumpAndSettle();
    expect(
      studio.range,
      (start: 450.ms, end: 1200.ms),
      reason: "I and O mark a range without pulling the head back to its start",
    );
    expect(
      studio.playhead,
      1200.ms,
      reason: "Typing seconds uses the same clock",
    );
    await tester.ensureVisible(find.text("voice").first);
    await tester.pumpAndSettle();
    await tester.tap(find.text("voice").first);
    await tester.pumpAndSettle();
    expect(
      studio.placement!.clip.track,
      ClipTrack.voice,
      reason: "At playhead selects the audible take",
    );
  });

  testWidgets(
    "source view protects the clip and uses source time for seeking",
    (tester) async {
      final studio = await _open(tester, talk);
      studio.select(const SelectedClip("Launch/intro"));
      studio.setClip(
        studio.selectedClip!.copyWith(
          cutIn: () => 400.ms,
          cutOut: () => 900.ms,
        ),
      );
      studio.openWaveform(at: 100.ms);
      await tester.pumpAndSettle();
      expect(
        find.text("Source  00:00.500"),
        findsOneWidget,
        reason: "The clock matches the source ruler, including the cut",
      );
      expect(
        find.byKey(const ValueKey("inspector_offset")),
        findsNothing,
        reason: "The waveform edits samples and keeps placement fixed",
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(
        studio.waveform,
        isNotNull,
        reason: "Backspace or Delete must not silently remove a recording",
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
      await tester.pumpAndSettle();
      final field = find.byKey(const ValueKey("seek_time"));
      await tester.enterText(field, "0.65");
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(
        studio.playhead,
        250.ms,
        reason: "650 ms in the source is 250 ms on the talk clock",
      );
      final p = studio.placement!;
      studio.preview(studio.sourceEdit(p, -300.ms, ClipField.cutIn));
      expect(
        studio.placement!.start,
        Duration.zero,
        reason: "Revealing previous samples cannot push the start before zero",
      );
      studio.preview(null);
      await tester.sendKeyEvent(LogicalKeyboardKey.period);
      await tester.pump();
      expect(
        studio.selectedClip!.cutIn,
        390.ms,
        reason: "Nudging in source view slips the waveform",
      );
      expect(
        studio.placement!.start,
        Duration.zero,
        reason: "Slipping leaves placement untouched",
      );
    },
  );

  testWidgets("a cut dragged in the waveform keeps the one someone else made", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    studio
      ..select(const SelectedClip("Launch/intro"))
      ..setClip(
        studio.selectedClip!.copyWith(
          cutIn: () => 400.ms,
          cutOut: () => 900.ms,
        ),
      )
      ..openWaveform(at: 100.ms);
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey("source_view"))),
      kind: PointerDeviceKind.mouse,
    );
    for (var i = 0; i < 3; i++) {
      await gesture.moveBy(const Offset(-15, 0));
      await tester.pump();
    }
    final shown = studio.selectedClip!.cutIn;
    expect(shown, isNot(400.ms), reason: "The drag should slip the cut");
    StudioStore.open(talk.db)
      ..apply(
        StudioChange([
          RowEdit.clipFields(
            studio.layer.clips
                .singleWhere((clip) => clip.id == "Launch/intro")
                .withValues({ClipField.cutIn: 123.ms}),
            {ClipField.cutIn},
          ),
        ]),
      )
      ..close();
    talk.follow();
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(
      studio.selectedClip!.cutIn,
      shown,
      reason: "The cut should be where it was let go",
    );
    expect(
      StudioStore.read(
        talk.db,
        (store) => store.conflicts,
      ).firstWhere((one) => one.column == ClipField.cutIn.columnName).versions,
      [shown!.inMilliseconds, 123],
      reason: "Both cuts should be there to choose",
    );
  });

  testWidgets("manual split in the source keeps the editor and return time", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    studio
      ..select(const SelectedClip("Launch/intro"))
      ..seek(200.ms, sound: false)
      ..openWaveform(at: 600.ms)
      ..split();
    await tester.pumpAndSettle();
    expect(
      studio.waveform?.start,
      600.ms,
      reason: "The editor follows the right piece at the cut",
    );
    expect(studio.playhead, 600.ms, reason: "The source head stays on the cut");
    studio.closeWaveform();
    expect(
      studio.playhead,
      200.ms,
      reason: "Back restores the previous talk time",
    );
  });

  testWidgets("audio edits reuse the play unless a hold changes", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    final play = studio.play;
    studio
      ..select(const SelectedClip("tick"))
      ..nudge(1);
    await tester.pumpAndSettle();
    expect(
      studio.play,
      same(play),
      reason: "An audio offset does not recompile the deck",
    );
    studio.setHold("Launch/intro", 3.seconds);
    await tester.pumpAndSettle();
    expect(
      studio.play,
      isNot(same(play)),
      reason: "Changing the timing must rebuild the play",
    );
  });

  testWidgets(
    "importing a credited sound again keeps its credits and the selection",
    (tester) async {
      final studio = await _open(tester, talk);
      studio.select(const SelectedClip("tick"));
      final wav = File("${talk.folder}/save.wav")
        ..writeAsBytesSync(
          wavOf([
            for (var i = 0; i < 9600; i++)
              if (i.isEven) 4000 else -4000,
          ], rate: 48000),
        );
      final sound = wav
          .measuredWav(name: "Space")
          .withCredits(source: "own", license: "CC0-1.0", author: "author");
      StudioStore.create(talk.db)
        ..apply(
          StudioChange(
            [RowEdit.sound(sound.hash, sound)],
            audio: {sound.hash: wav.path},
          ),
          folder: talk.folder,
        )
        ..close();
      talk.follow();
      await tester.pumpAndSettle();
      await studio.importAudio([wav.path]);
      await tester.pumpAndSettle();
      expect(
        studio.assets.where((s) => s.hash == sound.hash).single,
        sound,
        reason: "The original name and credits survive reuse",
      );
      expect(
        studio.selected,
        const SelectedClip("tick"),
        reason: "A source import does not take selection away from the editor",
      );
    },
  );

  testWidgets("placement search accepts a time and the fixed clock", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    for (var i = 0; i < 9; i++) {
      studio.insert(talk.tick, ClipTrack.sound, (100 * i).ms);
    }
    await tester.pumpAndSettle();
    studio.select(const SelectedClip("tick"));
    await tester.pumpAndSettle();
    final position = studio.placement!.start;
    await tester.tap(find.byKey(const ValueKey("placement")));
    await tester.pumpAndSettle();
    final search = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(search, "00:00.500");
    await tester.pumpAndSettle();
    expect(
      find.textContaining("tick · 00:00.500"),
      findsOneWidget,
      reason: "The time separates uses of the same recording",
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(
      studio.placement!.clip.parentId,
      isNotNull,
      reason: "Enter attaches the selected effect to the result",
    );
    expect(
      studio.placement!.start,
      position,
      reason: "Choosing a target must not move the clip",
    );
  });

  testWidgets("gain accepts a precise value and returns focus to shortcuts", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    studio.select(const SelectedClip("tick"));
    await tester.pumpAndSettle();
    String shown(double decibels) =>
        "${decibels.toStringAsFixed(1).replaceFirst("-", "−")} dB";
    final level = studio.placement!.level;
    expect(
      find.text(shown(level)),
      findsOneWidget,
      reason: "An effect nobody changed should show the level it is heard at",
    );
    expect(
      tester.widget<Slider>(find.byKey(const ValueKey("inspector_gain"))).value,
      closeTo(level, 1e-9),
      reason: "The slider should stand at the level that is heard",
    );
    await tester.tap(find.text(shown(level)));
    await tester.pumpAndSettle();
    await tester.enterText(_typedIn("Volume"), "${level - 7.3}");
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(
      studio.placement!.clip.gain,
      -7.3,
      reason: "Numeric entry supports steps smaller than the slider",
    );
    expect(
      find.text(shown(level - 7.3)),
      findsOneWidget,
      reason: "The readout should follow the change",
    );
    await tester.tap(find.byTooltip("Back to automatic"));
    await tester.pumpAndSettle();
    expect(
      studio.placement!.clip.gain,
      0,
      reason: "Reset should leave the effect at its automatic level",
    );
    await studio.undo();
    await tester.pumpAndSettle();
    expect(
      studio.placement!.clip.gain,
      -7.3,
      reason: "Undo should restore the precise gain",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(
      studio.playing,
      isTrue,
      reason: "Space resumes playback after submitting",
    );
    studio.togglePlay();
  });

  group("the rows of the timeline", () {
    Finder track(String name) => find.byKey(ValueKey("track:$name"));

    testWidgets("scroll up and down under the stages, and sideways in time", (
      tester,
    ) async {
      final studio = await _open(tester, talk);
      studio.setHold(_orbit, 60.seconds);
      await tester.pump();
      final stage = find.byKey(const ValueKey("stage:Launch/intro"));
      final before = tester.getTopLeft(stage);
      final voice = tester.getTopLeft(track("Voice"));
      final music = tester.getTopLeft(track("Music"));

      await _wheel(tester, const Offset(3, 30));
      expect(
        tester.getTopLeft(track("Voice")) - voice,
        const Offset(0, -30),
        reason: "scrolling down should bring up the tracks below",
      );
      expect(
        tester.getTopLeft(stage),
        before,
        reason: "the stages should stay, and a slight slant not move the time",
      );

      await _wheel(tester, const Offset(0, 4000));
      final panel = tester.getRect(find.byType(StudioScreen));
      expect(
        tester.getRect(track("Music")).bottom,
        lessThan(panel.bottom),
        reason: "the last track should come wholly in sight",
      );
      expect(
        tester.getTopLeft(track("Music")).dy,
        lessThan(music.dy),
        reason: "it should have come up",
      );

      await tester.pump(1.seconds);
      final pad = await tester.createGesture(kind: PointerDeviceKind.trackpad);
      final at = tester.getCenter(stage);
      final rows = tester.getTopLeft(track("Music"));
      await pad.panZoomStart(at);
      await pad.panZoomUpdate(at, pan: const Offset(-40, 4));
      await pad.panZoomUpdate(at, pan: const Offset(-60, 30));
      await pad.panZoomEnd();
      await tester.pump();
      expect(
        tester.getTopLeft(stage).dx,
        closeTo(before.dx - 60, .01),
        reason: "two fingers sideways should move the time",
      );
      expect(
        tester.getTopLeft(track("Music")),
        rows,
        reason: "a gesture that began sideways should leave the rows alone",
      );
    });

    testWidgets("grow one at a time with Option, in place, and by hand", (
      tester,
    ) async {
      await _open(tester, talk);
      final sounds = tester.getRect(track("Sounds"));
      final voice = tester.getRect(track("Voice"));
      final at = Offset(voice.center.dx, voice.top + voice.height * .75);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await _wheel(tester, const Offset(0, -150), at: at);
      final grown = tester.getRect(track("Voice"));
      expect(
        grown.height,
        closeTo(voice.height * exp(.6), .01),
        reason: "Option and scrolling up should make the row taller",
      );
      expect(
        grown.top + grown.height * .75,
        closeTo(at.dy, .5),
        reason: "what lies under the pointer should stay under it",
      );
      expect(
        tester.getRect(track("Sounds")).height,
        sounds.height,
        reason: "the other tracks should keep their height",
      );
      final stages = tester.getRect(track("Stages"));
      await _wheel(tester, const Offset(0, -150), at: stages.center);
      expect(
        tester.getRect(track("Stages")).height,
        greaterThan(stages.height * 1.5),
        reason: "the stages should grow too when they are pointed at",
      );
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);

      final grip = find.byKey(const ValueKey("grow:Stages"));
      await tester.tap(grip);
      await tester.pump(50.ms);
      await tester.tap(grip);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(track("Stages")).height,
        stages.height,
        reason: "a double tap on the grip should put the height back",
      );
      await tester.drag(
        grip,
        const Offset(0, 20),
        kind: PointerDeviceKind.touch,
        touchSlopY: 0,
      );
      await tester.pump(500.ms);
      expect(
        tester.getRect(track("Stages")).height,
        closeTo(stages.height + 20, 1),
        reason: "the grip should work without a keyboard",
      );
    });

    testWidgets("give each sound that overlaps a whole row, in sight", (
      tester,
    ) async {
      final studio = await _open(tester, talk);
      final one = tester.getSize(track("Sounds")).height;
      studio.insert(
        talk.voice,
        ClipTrack.sound,
        studio.placement?.start ?? 1.seconds,
      );
      await tester.pumpAndSettle();
      studio.insert(talk.voice, ClipTrack.sound, 1100.ms);
      await tester.pumpAndSettle();
      final block = tester.getRect(clipBlock(studio.placement!.clip.id));
      expect(
        block.height,
        one,
        reason: "a sound should not shrink when others play with it",
      );
      expect(
        tester.getRect(track("Beats")).bottom,
        lessThan(block.bottom),
        reason: "a sound just placed should be scrolled into sight",
      );
    });
  });

  testWidgets("a clip fades by the dots at its corners and by typing", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    studio
      ..toggleSnap()
      ..insert(talk.voice, ClipTrack.music, Duration.zero);
    await tester.pumpAndSettle();
    final id = studio.placement!.clip.id;
    final fadeIn = find.descendant(
      of: clipBlock(id),
      matching: find.byKey(const ValueKey("fade_in_ms")),
    );
    StudioClip saved() => talk.read().clips.singleWhere((c) => c.id == id);

    final drag = await tester.startGesture(tester.getCenter(fadeIn));
    await drag.moveBy(const Offset(40, 0));
    await tester.pump();
    await tester.pump();
    expect(
      studio.placement!.fadeIn,
      500.ms,
      reason: "the fade should follow the dot, 80 pixels a second",
    );
    expect(
      saved().fadeIn,
      Duration.zero,
      reason: "the drag should be saved only once it is let go",
    );
    await drag.up();
    await tester.pumpAndSettle();
    expect(saved().fadeIn, 500.ms, reason: "letting go should save the fade");
    expect(
      studio.placement!.start,
      Duration.zero,
      reason: "a fade should leave the clip where it is",
    );

    final typed = find.descendant(
      of: find.byKey(const ValueKey("inspector_fade_out")),
      matching: find.byType(TextField),
    );
    await tester.enterText(typed, "60");
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(
      saved().fadeOut,
      studio.placement!.played - 500.ms,
      reason: "a fade out should take no more than the fade in leaves",
    );
    await tester.enterText(typed, "0.3 s");
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(saved().fadeOut, 300.ms, reason: "plain seconds should be read");

    await tester.dragFrom(tester.getCenter(fadeIn), const Offset(-38, 0));
    await tester.pumpAndSettle();
    expect(
      saved().fadeIn,
      Duration.zero,
      reason: "a dot all but back at the side should take the fade away",
    );

    studio
      ..setClip(studio.placement!.clip.copyWith(fadeIn: 200.ms))
      ..seek(700.ms, sound: false)
      ..split();
    await tester.pumpAndSettle();
    final parts = [
      for (final p in studio.timeline.clips)
        if (p.clip.track == ClipTrack.music) p,
    ]..sort((a, b) => a.start.compareTo(b.start));
    expect(
      [for (final p in parts) (p.fadeIn, p.fadeOut)],
      [(200.ms, Duration.zero), (Duration.zero, 300.ms)],
      reason: "a split should keep each fade at the end it was on",
    );
  });

  testWidgets("a slowed sound keeps its speed when it is split or lifted", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    studio.insert(talk.voice, ClipTrack.sound, Duration.zero);
    await tester.pumpAndSettle();
    final whole = studio.placement!;
    studio.setSpeed(whole, .5);
    await tester.pumpAndSettle();
    final slow = studio.placement!;
    expect(slow.stretch, .5, reason: "the sound should play at half speed");
    final id = slow.clip.id;
    final others = {
      for (final p in studio.timeline.clips)
        if (p.clip.id != id) p.clip.id,
    };
    final middle = slow.start + (slow.end - slow.start) * .75;
    final source = slow.sourceAt(middle);

    studio
      ..seek(middle, sound: false)
      ..split();
    await tester.pumpAndSettle();
    List<PlacedClip> parts() => [
      for (final p in studio.timeline.clips)
        if (!others.contains(p.clip.id)) p,
    ]..sort((a, b) => a.start.compareTo(b.start));
    expect(
      [for (final p in parts()) p.stretch],
      [closeTo(.5, .01), closeTo(.5, .01)],
      reason: "both pieces should play as fast as the whole did",
    );
    expect(
      [
        (parts().first.end - parts().last.start).inMilliseconds.abs(),
        (parts().last.end - slow.end).inMilliseconds.abs(),
        (parts().last.part.start - source).inMilliseconds.abs(),
      ],
      everyElement(lessThan(5)),
      reason: "the pieces should meet where the sound was split",
    );

    final last = parts().last;
    studio
      ..selectPlacement(last)
      ..selectRange(last.start, last.start + 100.ms)
      ..lift();
    await tester.pumpAndSettle();
    final left = parts().last;
    expect(
      [
        (left.start - last.start - 100.ms).inMilliseconds.abs(),
        (left.end - last.end).inMilliseconds.abs(),
        (left.part.start - last.sourceAt(last.start + 100.ms)).inMilliseconds
            .abs(),
      ],
      everyElement(lessThan(5)),
      reason: "what is left should play where and as fast as it did",
    );
  });

  testWidgets("a sideways preview followed by a lane change moves only once", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    studio
      ..toggleSnap()
      ..insert(talk.voice, ClipTrack.narration, 200.ms);
    await tester.pumpAndSettle();
    final block = clipBlock(studio.placement!.clip.id);
    final start = tester.getCenter(block);
    final drag = await tester.startGesture(start);
    await drag.moveBy(const Offset(80, 0));
    await tester.pump();
    await tester.pump();
    final preview = studio.placement!.start;
    expect(
      preview,
      1200.ms,
      reason: "The initial horizontal drag previews one second of motion",
    );
    final target = tester.getCenter(find.byKey(const ValueKey("track:Music")));
    await drag.moveTo(Offset(start.dx + 80, target.dy));
    await drag.up();
    await tester.pumpAndSettle();
    expect(
      studio.placement!.start,
      preview,
      reason: "Changing lanes must not apply the horizontal distance twice",
    );
    expect(
      studio.placement!.clip.track,
      ClipTrack.music,
      reason: "The lane change commits on release",
    );
  });

  testWidgets(
    "lifting the visible tail of a music handover leaves no extra piece",
    (tester) async {
      final studio = await _open(tester, talk);
      studio.insert(talk.voice, ClipTrack.music, Duration.zero);
      final first = studio.placement!;
      studio.insert(talk.voice, ClipTrack.music, 500.ms);
      await tester.pumpAndSettle();
      studio.selectPlacement(first);
      final end = studio.placement!.end;
      expect(
        end,
        800.ms,
        reason: "The earlier piece ends after the handover fade",
      );
      studio
        ..selectRange(400.ms, end)
        ..lift();
      await tester.pumpAndSettle();
      expect(
        studio.placement!.end,
        400.ms,
        reason: "The selected visible end is trimmed",
      );
      expect(
        studio.layer.clips.where((c) => c.track == ClipTrack.music),
        hasLength(2),
        reason: "The hidden part must not take over again",
      );
    },
  );

  for (final (way, name, track) in [
    ("the menu", "Voice", ClipTrack.narration),
    ("a drag", "Sounds", ClipTrack.sound),
  ]) {
    testWidgets("looping music that stops at a key leaves Music by $way", (
      tester,
    ) async {
      final studio = await _open(tester, talk);
      final stop = studio.timeline.stages.last;
      studio.insert(talk.voice, ClipTrack.music, stop.start - 300.ms);
      await tester.pumpAndSettle();
      final id = studio.placement!.clip.id;
      studio.setClip(
        studio.placement!.clip.copyWith(
          loop: true,
          until: () => stop.key,
          handover: 100.ms,
        ),
      );
      await tester.pumpAndSettle();
      final music = studio.placement!;
      expect(
        music.fadeAt,
        isNotNull,
        reason: "the music should stop at the key before its sound ends",
      );
      if (way == "the menu") {
        await tester.tap(clipBlock(id), buttons: kSecondaryButton);
        await tester.pumpAndSettle();
        await tester.tap(find.text("Move to $name"));
      } else {
        final lane = tester.getCenter(find.byKey(ValueKey("track:$name")));
        await tester.drag(
          clipBlock(id),
          Offset(0, lane.dy - tester.getCenter(clipBlock(id)).dy),
        );
      }
      await tester.pumpAndSettle();
      final moved = studio.placement!;
      expect(moved.clip.track, track, reason: "it should be on the new track");
      expect(
        (moved.clip.loop, moved.clip.until),
        (false, null),
        reason: "only music loops or stops at a key",
      );
      expect(
        (moved.start, moved.end),
        (music.start, music.end),
        reason: "it should be heard exactly when it was",
      );
      expect(
        moved.end - moved.fadeOut,
        music.fadeAt,
        reason: "it should fade out from the key it stopped at",
      );
      expect(
        talk.read().clips.firstWhere((clip) => clip.id == id).track,
        track,
        reason: "the move should be in the studio file",
      );
    });
  }

  testWidgets("a vertical drag changes tracks and leaves the timing alone", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    final before = studio.timeline.clips.firstWhere((p) => p.clip.id == "tick");
    final tick = clipBlock("tick");
    final dy =
        tester.getCenter(find.byKey(const ValueKey("track:Voice"))).dy -
        tester.getCenter(tick).dy;
    await tester.drag(tick, Offset(0, dy));
    await tester.pumpAndSettle();
    final moved = studio.placement!;
    expect(
      moved.clip.track,
      ClipTrack.narration,
      reason: "Voice accepts continuous narration",
    );
    expect(
      moved.start,
      before.start,
      reason: "A vertical move never snaps sideways",
    );
    expect(moved.key, before.key, reason: "The cue stays attached");
    expect(moved.sound, before.sound, reason: "Moving reuses the source");
    expect(
      talk.read().clips.firstWhere((c) => c.id == "tick").track,
      ClipTrack.narration,
      reason: "The new track must persist in the studio file",
    );
    await studio.undo();
    await tester.pumpAndSettle();
    expect(
      studio.placement!.clip,
      before.clip,
      reason: "One undo restores all fields",
    );
  });

  testWidgets(
    "a manual narration cut follows its source and keeps children in sync",
    (tester) async {
      final studio = await _open(tester, talk);
      final length = studio.timeline.length;
      studio.insert(talk.voice, ClipTrack.narration, 100.ms);
      final id = studio.selectedClip!.id;
      studio.setClip(
        studio.layer.clips
            .firstWhere((c) => c.id == "tick")
            .copyWith(key: StudioClip.attachedTo(id), offset: 910.ms),
      );
      studio.seek(600.ms, sound: false);
      await tester.pumpAndSettle();
      expect(
        studio.timeline.length,
        length,
        reason: "Inserting narration leaves stage holds alone",
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();
      final right = studio.placement!;
      final left = studio.timeline.clips.firstWhere((p) => p.clip.id == id);
      final child = studio.timeline.clips.firstWhere(
        (p) => p.clip.id == "tick",
      );
      expect(
        right.start,
        600.ms,
        reason: "The right half begins exactly at the cursor",
      );
      expect(
        left.end,
        right.start,
        reason: "Playback is continuous across the cut",
      );
      expect(
        right.from,
        500.ms,
        reason: "The right half starts within the same recording",
      );
      expect(
        child.clip.parentId,
        right.clip.id,
        reason: "A later sound follows the right half",
      );
      expect(
        child.start,
        1010.ms,
        reason: "A split never shifts attached sounds",
      );
      expect(
        studio.assets,
        hasLength(2),
        reason: "The cut does not duplicate any source",
      );
      expect(
        tester
            .getRect(clipBlock(id))
            .overlaps(tester.getRect(clipBlock("Launch/intro"))),
        isFalse,
        reason: "Both overlapping recordings must be reachable",
      );
      studio.removePlacement();
      await tester.pumpAndSettle();
      expect(
        studio.timeline.clips.firstWhere((p) => p.clip.id == "tick").start,
        child.start,
        reason: "Removing the parent keeps the child audible at the same time",
      );
      await studio.undo();
      await studio.undo();
      await tester.pumpAndSettle();
      expect(
        studio.layer.clips.firstWhere((c) => c.id == "tick").parentId,
        id,
        reason: "Undoing the cut also restores the original attachment",
      );
      expect(
        studio.layer.clips,
        hasLength(3),
        reason: "The right piece is removed on undo",
      );
    },
  );

  testWidgets("importing and reusing a recording keeps one local copy", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    final wav = File("${talk.folder}/new.wav")
      ..writeAsBytesSync(
        wavOf([
          for (var i = 0; i < 48000; i++)
            if (i.isEven) 4000 else -4000,
        ], rate: 48000),
      );
    final importing = studio.importAudio([wav.path, wav.path]);
    expect(
      studio.importStatus,
      contains("1 of 2"),
      reason: "A batch reports progress before its first file finishes",
    );
    await importing;
    expect(
      studio.importStatus,
      isNull,
      reason: "The batch indicator clears when the write completes",
    );
    await tester.pumpAndSettle();
    final source = studio.assets.singleWhere((s) => s.name == "new");
    final saved = File("${talk.folder}/${source.file}");
    expect(
      saved.readAsBytesSync(),
      wav.readAsBytesSync(),
      reason: "A source without a placement is stored in the talk",
    );
    await studio.importAudio([wav.path], track: ClipTrack.music, at: 400.ms);
    await tester.pumpAndSettle();
    expect(
      studio.assets,
      hasLength(3),
      reason: "Repeated imports reuse the same hash",
    );
    expect(
      studio.placement!.start,
      400.ms,
      reason: "An external drop starts where the pointer landed",
    );
    wav.deleteSync();
    await studio.undo();
    await tester.pumpAndSettle();
    expect(
      saved.existsSync(),
      isTrue,
      reason: "The source is independent of the original path",
    );
    expect(
      studio.assets,
      contains(source),
      reason: "Undoing a placement keeps the imported recording",
    );
  });

  testWidgets("dragging from the browser places the file at the drop point", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    await tester.tap(find.byTooltip("Show audio"));
    await tester.pumpAndSettle();
    final row = find.byKey(ValueKey("browser:sound:${talk.tick.hash}"));
    await _wheel(tester, const Offset(0, 400));
    final band = tester.getRect(find.byKey(const ValueKey("track:Music")));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    final wave = find.byKey(ValueKey("browser:wave:${talk.tick.hash}"));
    await tester.ensureVisible(wave);
    await tester.pumpAndSettle();
    final rect = tester.getRect(wave);
    await tester.dragFrom(
      rect.centerLeft + Offset(rect.width * .25, 0),
      Offset(rect.width * .5, 0),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    final start = tester.getCenter(row);
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(26, 0));
    await tester.pump();
    await gesture.moveTo(Offset(band.left + 40, band.center.dy));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(
      studio.placement?.start,
      500.ms,
      reason: "The drop uses the timeline scale",
    );
    expect(
      studio.placement?.clip.track,
      ClipTrack.music,
      reason: "The target lane sets the role",
    );
    expect(
      studio.placement?.sound,
      talk.tick,
      reason: "A browser drag reuses its source",
    );
    expect(
      studio.placement!.from,
      50.ms,
      reason: "The dragged clip should start at the marked sample",
    );
    expect(
      studio.placement!.played,
      100.ms,
      reason: "A drop on Music should retain just the selected part",
    );
    final saved = talk.read().clips.singleWhere(
      (c) => c.id == studio.placement!.clip.id,
    );
    expect(
      (saved.cutIn, saved.cutOut),
      (50.ms, 150.ms),
      reason: "The source cut should survive reopening the talk",
    );
    await tester.tap(find.byTooltip("Show inspector"));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey("studio_inspector")),
      findsOneWidget,
      reason: "The inspector stays accessible on small screens",
    );
  });

  testWidgets("a library drag can reach later audio without zooming out", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    studio.setHold(_orbit, 60.seconds);
    await tester.pump();
    await tester.tap(find.byTooltip("Show audio"));
    await tester.pumpAndSettle();
    final row = find.byKey(ValueKey("browser:sound:${talk.tick.hash}"));
    await tester.ensureVisible(row);
    await _wheel(tester, const Offset(0, 400));
    final band = tester.getRect(find.byKey(const ValueKey("track:Music")));
    final gesture = await tester.startGesture(tester.getCenter(row));
    await gesture.moveBy(const Offset(26, 0));
    await tester.pump();
    await gesture.moveTo(band.centerRight - const Offset(4, 0));
    await tester.pump();
    await tester.pump(500.ms);
    await tester.pump(500.ms);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(
      studio.placement!.start,
      greaterThan((band.width / 80 + 3).seconds),
      reason:
          "Holding the source near an edge should reach past the visible timeline",
    );
    expect(
      studio.placement!.clip.track,
      ClipTrack.music,
      reason: "A scrolled drop keeps the chosen lane",
    );
  });

  testWidgets("import progress and clip labels use a readable source title", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ready = Completer<StudioSound>();
    talk.readAudio = (_) => ready.future;
    final studio = await _open(tester, talk);
    const name = "starlink_score_music_only_polished";
    const title = "Starlink score music only polished";
    final wav = File("${talk.folder}/$name.wav")
      ..writeAsBytesSync(
        wavOf([
          for (var i = 0; i < 48000 * 5; i++) (sin(i / 10) * 9000).round(),
        ], rate: 48000),
      );
    final pending = studio.importAudio([wav.path], track: ClipTrack.music);
    await tester.pump();
    expect(
      find.text("Importing"),
      findsOneWidget,
      reason: "The current action should be visible",
    );
    expect(
      find.text(title),
      findsOneWidget,
      reason: "The progress indicator should show a readable title",
    );
    expect(
      find.byTooltip("$name.wav"),
      findsOneWidget,
      reason: "Hover reveals the exact source file",
    );
    ready.complete(wav.measuredWav(name: name));
    await pending;
    await tester.pumpAndSettle();
    expect(
      find.text("Importing"),
      findsNothing,
      reason: "Progress disappears when the file is saved",
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey("track:Music")),
        matching: find.text(title),
      ),
      findsOneWidget,
      reason: "The timeline should use the readable title",
    );
    expect(
      studio.placement?.sound.name,
      name,
      reason: "Presentation metadata preserves the original name",
    );
  });

  testWidgets("the audio picker tolerates cancellation, failure and retry", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    await tester.tap(find.byTooltip("Show audio"));
    await tester.pumpAndSettle();
    final button = find.byKey(const ValueKey("browser:import"));
    final pending = Completer<List<String>?>();
    var calls = 0;
    final wav = File("${talk.folder}/picker.wav")
      ..writeAsBytesSync(wavOf(List.filled(48000, 3000), rate: 48000));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel("plugins.flutter.io/file_selector"),
      (call) async {
        calls++;
        if (calls == 1) return pending.future;
        if (calls == 2) throw PlatformException(code: "unavailable");
        return [wav.path];
      },
    );
    await tester.tap(button);
    await tester.tap(button);
    expect(calls, 1, reason: "Only one native sheet can be open");
    pending.complete(null);
    await tester.pumpAndSettle();
    expect(studio.error, isNull, reason: "Cancelling is a normal exit");
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(
      studio.error,
      contains("file picker"),
      reason: "A native failure should offer an alternative",
    );
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(
      studio.assets.map((s) => s.name),
      contains("new"),
      reason: "A new attempt should still import audio",
    );
  });

  testWidgets("the desktop drop channel imports directly onto Voice", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    final wav = File("${talk.folder}/voice.wav")
      ..writeAsBytesSync(
        wavOf([
          for (var i = 0; i < 48000; i++)
            if (i.isEven) 4000 else -4000,
        ], rate: 48000),
      );
    final band = tester.getRect(find.byKey(const ValueKey("track:Voice")));
    Future<void> send(String event, List<Object> values) async {
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        "desktop_drop",
        const StandardMethodCodec().encodeMethodCall(MethodCall(event, values)),
        (_) {},
      );
      await tester.pump();
    }

    await send("entered", [band.left + 40, band.center.dy]);
    await send("performOperation_macos", [
      for (final path in [wav.path, "${talk.folder}/unreadable.wav"])
        {
          "path": path,
          "apple-bookmark": null,
          "isDirectory": false,
          "fromPromise": false,
        },
    ]);
    await tester.pumpAndSettle();
    expect(
      studio.placement?.start,
      500.ms,
      reason:
          "The desktop pointer uses the same timeline scale as a browser drag",
    );
    expect(
      studio.placement?.clip.track,
      ClipTrack.narration,
      reason: "The Voice lane never infers stages from silence",
    );
    expect(
      studio.toast,
      contains("unreadable.wav"),
      reason: "One damaged file should not discard its valid neighbours",
    );
    expect(
      studio.assets.map((s) => s.name),
      contains("new"),
      reason: "The file is available in the browser too",
    );
  });

  testWidgets("monitor mix changes live and solo restores prior mutes", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    final before = talk.read();
    final sounds = find.byKey(const ValueKey("monitor:Sounds"));
    final voice = find.byKey(const ValueKey("monitor:Voice"));
    studio.togglePlay();
    await tester.pump();
    await tester.tap(sounds);
    await tester.pump();
    expect(
      talk.audio.played.last.single.placed.clip.track,
      ClipTrack.voice,
      reason: "Muting Sounds restarts only the audible mix",
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.tap(sounds);
    await tester.pump();
    expect(
      talk.audio.played.last.single.placed.clip.track,
      ClipTrack.sound,
      reason: "Solo should temporarily bypass the lane mute",
    );
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.tap(sounds);
    await tester.pump();
    expect(
      talk.audio.played.last.single.placed.clip.track,
      ClipTrack.voice,
      reason: "Leaving solo restores exactly the previous lanes",
    );
    studio.togglePlay();
    await tester.pump();
    await tester.tap(voice, buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text("Hear all tracks"));
    await tester.pumpAndSettle();
    expect(
      studio.monitorMix,
      hasLength(3),
      reason: "The lane menu restores the mix",
    );
    expect(
      talk.read(),
      before,
      reason: "Preview controls leave the saved talk untouched",
    );
    expect(
      studio.canUndo,
      isFalse,
      reason: "Listening does not displace a real edit from undo",
    );
  });

  testWidgets("solo preview starts under the head and Space stops it", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    studio
      ..select(const SelectedClip("Launch/intro"))
      ..seek(500.ms, sound: false);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip("Listen"));
    await tester.pump();
    expect(
      talk.audio.played.last.single.seek,
      500.ms,
      reason: "Listen starts at the selected point in the take",
    );
    expect(
      studio.listening,
      isTrue,
      reason: "The transport should show a stop button during audition",
    );
    final calls = talk.audio.played.length;
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(studio.listening, isFalse, reason: "Space ends the audition");
    expect(
      talk.audio.played,
      hasLength(calls),
      reason: "Stopping must not play the full mix",
    );
    expect(
      studio.playhead,
      500.ms,
      reason: "Auditioning does not disturb the edit point",
    );
  });

  testWidgets("Delete with a disjoint range leaves the selected clip intact", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    studio.insert(talk.tick, ClipTrack.sound, Duration.zero);
    final original = studio.placement!.clip;
    studio.selectRange(400.ms, 800.ms);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    expect(
      studio.layer.clips,
      contains(original),
      reason: "A range outside a clip never deletes the whole clip",
    );
  });

  testWidgets("muting keeps an editable placement out of playback", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    await tester.tap(clipBlock("tick"), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text("Mute"));
    await tester.pumpAndSettle();
    expect(
      clipBlock("tick"),
      findsOneWidget,
      reason: "A muted clip stays visible",
    );
    final p = studio.placement!;
    expect(p.clip.muted, isTrue, reason: "The mute survives a database write");
    expect([p].mixFrom(p.start), isEmpty, reason: "Muting silences playback");
    studio.listen();
    await tester.pump();
    expect(
      talk.audio.played.last.single.placed.clip.id,
      "tick",
      reason: "Solo preview remains available when muted",
    );
    await tester.tap(clipBlock("tick"), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text("Unmute"));
    await tester.pumpAndSettle();
    expect(
      studio.placement!.clip.muted,
      isFalse,
      reason: "A muted clip can be unmuted without undo",
    );
  });

  testWidgets("trim keeps children synced and moving still carries them", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    studio.insert(talk.voice, ClipTrack.narration, Duration.zero);
    final p = studio.placement!;
    studio.setClip(
      studio.layer.clips
          .firstWhere((c) => c.id == "tick")
          .copyWith(key: StudioClip.attachedTo(p.clip.id), offset: 800.ms),
    );
    await tester.pumpAndSettle();
    Duration child() =>
        studio.timeline.clips.singleWhere((c) => c.clip.id == "tick").start;
    studio.preview(studio.sourceEdit(p, 50.ms, ClipField.cutIn));
    studio.preview(studio.sourceEdit(p, 150.ms, ClipField.cutIn));
    expect(
      child(),
      800.ms,
      reason: "A live trim must not move existing followers",
    );
    studio.commitPreview();
    await tester.pumpAndSettle();
    expect(
      child(),
      800.ms,
      reason: "Trimming does not shift audio that should line up with speech",
    );
    studio.nudge(1);
    await tester.pumpAndSettle();
    expect(
      child(),
      810.ms,
      reason: "Moving the entire recording carries its followers",
    );
    await studio.undo();
    await studio.undo();
    expect(
      studio.placement!.from,
      Duration.zero,
      reason: "The first edit restores the source cut",
    );
    expect(
      child(),
      800.ms,
      reason: "The first edit restores the attachment too",
    );
    studio
      ..seek(400.microseconds, sound: false)
      ..split();
    expect(
      studio.layer.clips,
      hasLength(3),
      reason:
          "A cut shorter than storage precision cannot duplicate a recording",
    );
  });

  testWidgets("Escape abandons a drag and system shortcuts do not edit", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    final before = studio.layer;
    final gesture = await tester.startGesture(
      tester.getCenter(clipBlock("tick")),
    );
    await gesture.moveBy(const Offset(35, 0));
    await tester.pump();
    expect(studio.previewing, isTrue, reason: "A drag is in progress");
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await gesture.moveBy(const Offset(15, 0));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(
      studio.layer,
      before,
      reason: "Pointer release after Escape must not write an edit",
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pumpAndSettle();
    expect(
      find.byType(StudioScreen),
      findsOneWidget,
      reason: "The system save command must not close Studio",
    );
    expect(
      studio.snapping,
      isTrue,
      reason: "Modified N does not toggle the magnet",
    );
  });

  testWidgets("trackpad movement over the waveform cannot edit a take", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    studio.select(const SelectedClip("Launch/intro"));
    final original = studio.selectedClip!;
    studio.openWaveform();
    await tester.pumpAndSettle();
    final pad = await tester.createGesture(kind: PointerDeviceKind.trackpad);
    final at = tester.getCenter(find.byKey(const ValueKey("source_view")));
    await pad.panZoomStart(at);
    await pad.panZoomUpdate(at, pan: const Offset(50, 0));
    await pad.panZoomEnd();
    await tester.pumpAndSettle();
    expect(
      studio.selectedClip,
      original,
      reason: "Navigating the waveform cannot change the recording",
    );
    expect(
      studio.canUndo,
      isFalse,
      reason: "A scroll must not create even a no-op source edit",
    );
  });

  testWidgets(
    "lifting a range edits one take and preserves every other clock",
    (tester) async {
      final studio = await _open(tester, talk);
      studio.insert(talk.voice, ClipTrack.narration, 100.ms);
      final original = studio.placement!;
      studio.selectRange(400.ms, 800.ms);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      final takes = studio.timeline.clips.where(
        (p) => p.clip.track == ClipTrack.narration,
      );
      expect(takes.map((p) => (p.start, p.end)), [
        (100.ms, 400.ms),
        (800.ms, 1600.ms),
      ], reason: "Lifting leaves a gap exactly the length of the range");
      expect(
        takes.last.from,
        700.ms,
        reason: "The tail keeps its sync with the original source",
      );
      expect(
        studio.voiceOf("Launch/intro"),
        isNotNull,
        reason: "Other audio under the range remains unchanged",
      );
      await studio.undo();
      await tester.pumpAndSettle();
      expect(
        studio.layer.clips,
        contains(original.clip),
        reason: "One undo restores the entire recording",
      );
    },
  );

  testWidgets("the last stage grows only when requested", (tester) async {
    final studio = await _open(tester, talk);
    final before = studio.timeline.length;
    final starts = studio.timeline.stages.map((s) => s.start).toList();
    studio.insert(talk.voice, ClipTrack.narration, before - 400.ms);
    await tester.pumpAndSettle();
    expect(
      studio.timeline.length,
      before,
      reason: "Adding a recording never changes the talk",
    );
    await tester.ensureVisible(find.text("Extend final stage"));
    await tester.tap(find.text("Extend final stage"));
    await tester.pumpAndSettle();
    expect(
      studio.timeline.length,
      greaterThanOrEqualTo(studio.audioEnd),
      reason: "The video can include the entire take",
    );
    expect(
      studio.timeline.stages.map((s) => s.start),
      starts,
      reason: "Extending the end cannot move earlier stages",
    );
    await studio.undo();
    expect(
      studio.timeline.length,
      before,
      reason: "The last hold is one undoable edit",
    );
  });

  testWidgets("explicit stage takes convert without losing attachments", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    final start = studio.timeline.stages.last.start;
    studio.insert(talk.voice, ClipTrack.narration, start);
    final id = studio.placement!.clip.id;
    studio.setClip(
      studio.layer.clips
          .firstWhere((c) => c.id == "tick")
          .copyWith(key: StudioClip.attachedTo(id), offset: 230.ms),
    );
    await tester.pumpAndSettle();
    studio.useAsTake();
    await tester.pumpAndSettle();
    expect(
      studio.placement!.clip.id,
      _orbit,
      reason: "Only an explicit conversion gives this recording a stage",
    );
    final length = studio.timeline.length;
    studio.moveTo(studio.placement!, ClipTrack.music);
    await tester.pumpAndSettle();
    final child = studio.timeline.clips.singleWhere((c) => c.clip.id == "tick");
    expect(
      child.clip.parentId,
      studio.placement!.clip.id,
      reason: "Followers transfer even if the primary key changes",
    );
    expect(
      child.start,
      start + 230.ms,
      reason: "Role changes do not move a follower",
    );
    expect(
      studio.timeline.length,
      length,
      reason: "A stage previously held by voice keeps its timing",
    );
    await studio.undo();
    await tester.pumpAndSettle();
    expect(
      studio.voiceOf(_orbit),
      isNotNull,
      reason: "Undo brings back the original stage take",
    );
  });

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
        audio: RecordingStudioAudio(),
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

  testWidgets("dragging blank track space pans without seeking or editing", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    final stage = find.byKey(const ValueKey("stage:Launch/intro"));
    final pivot = tester.getCenter(stage);
    final pad = await tester.createGesture(kind: PointerDeviceKind.trackpad);
    await pad.panZoomStart(pivot);
    await pad.panZoomUpdate(pivot, scale: 3);
    await pad.panZoomEnd();
    await tester.pump();
    await _wheel(tester, const Offset(0, 400));
    final origin = tester.getCenter(stage);
    final blank = tester.getCenter(find.byKey(const ValueKey("track:Music")));
    final head = studio.playhead;
    final selected = studio.selected;
    await tester.dragFrom(
      blank,
      const Offset(-75, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    expect(
      tester.getCenter(stage).dx,
      closeTo(origin.dx - 75, 1),
      reason: "Dragging left should reveal later material",
    );
    expect(
      studio.playhead,
      head,
      reason: "A pan should leave the playhead alone",
    );
    expect(
      studio.selected,
      selected,
      reason: "Panning should preserve selection",
    );
    expect(
      studio.canUndo,
      isFalse,
      reason: "A pan should leave the edit history unchanged",
    );
    await tester.dragFrom(
      blank,
      const Offset(75, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    expect(
      tester.getCenter(stage).dx,
      closeTo(origin.dx, 1),
      reason: "Dragging right should return to the original view",
    );
    await tester.tapAt(blank);
    await tester.pump();
    expect(
      studio.playhead,
      isNot(head),
      reason: "A click in the same lane should still seek",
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

  testWidgets("range handles keep the opposite edge and cancel cleanly", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    studio.selectRange(500.ms, 2.seconds);
    await tester.pump();
    final left = find.byKey(const ValueKey("range_start"));
    final right = find.byKey(const ValueKey("range_end"));
    await tester.drag(left, const Offset(40, 0));
    await tester.pump();
    expect(
      studio.range,
      (start: 1.seconds, end: 2.seconds),
      reason:
          "Dragging the left grip should preserve the end and the grab offset",
    );
    final gesture = await tester.startGesture(tester.getCenter(right));
    await gesture.moveBy(const Offset(-100, 0));
    await tester.pump();
    expect(
      studio.range!.end,
      1.seconds + 1.frames,
      reason: "Crossing the other edge should keep one frame selected",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await gesture.up();
    await tester.pump();
    expect(studio.range, (
      start: 1.seconds,
      end: 2.seconds,
    ), reason: "Escape should restore the range before the second drag");
    await tester.drag(right, const Offset(-40, 0));
    await tester.pump();
    expect(studio.range, (
      start: 1.seconds,
      end: 1500.ms,
    ), reason: "Dragging the right grip should preserve the start");
  });

  testWidgets("the compact clip controls share history with the inspector", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    studio.select(const SelectedClip("Launch/intro"));
    await tester.pump();
    await tester.tap(find.byTooltip("Hide inspector"));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip("Mute clip"));
    await tester.pumpAndSettle();
    expect(
      studio.selectedClip!.muted,
      isTrue,
      reason: "The compact mute action should edit the selected clip",
    );
    await tester.tap(find.byTooltip("Undo (Z)"));
    await tester.pumpAndSettle();
    expect(
      studio.selectedClip!.muted,
      isFalse,
      reason: "The toolbar should undo the same saved mute",
    );
    await tester.tap(find.text("Edit waveform"));
    await tester.pumpAndSettle();
    expect(
      studio.waveform,
      isNotNull,
      reason: "The waveform should open directly from the strip",
    );
    await tester.tap(find.byTooltip("Go to clip end"));
    await tester.pumpAndSettle();
    expect(
      studio.playhead,
      studio.waveform!.end,
      reason: "Skip should reach the selected clip edge in the source view",
    );
  });

  testWidgets(
    "a plain ruler drag scrubs without marking or replacing a range",
    (tester) async {
      final studio = await _open(tester, talk);
      final ruler = tester.getRect(find.byKey(const ValueKey("studio_ruler")));
      await tester.dragFrom(
        ruler.centerLeft + const Offset(24, 0),
        const Offset(56, 0),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      expect(
        studio.playhead,
        1.seconds,
        reason: "The playhead should land under the pointer",
      );
      expect(
        studio.range,
        isNull,
        reason: "Scrubbing should not mark an interval",
      );
      studio.selectRange(200.ms, 1200.ms);
      await tester.pump();
      final before = studio.range;
      await tester.dragFrom(
        ruler.centerLeft + const Offset(55, 0),
        const Offset(65, 0),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      expect(
        studio.range,
        before,
        reason: "A previous selection should survive a scrub",
      );
    },
  );

  testWidgets("selecting a loop clips audio and preserves overshoot", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    final ruler = find.byKey(const ValueKey("studio_ruler"));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.dragFrom(
      tester.getTopLeft(ruler) + const Offset(100, 12),
      const Offset(-80, 0),
    );
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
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
      59.frames,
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
      await tester.drag(grip, const Offset(-60, 0));
      await tester.pump();
      await tester.drag(
        find.byKey(const ValueKey("resize_timeline")),
        const Offset(0, -70),
      );
      await tester.pump();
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
    final controller = await _open(tester, talk);
    controller.select(const SelectedStage(_orbit));
    await tester.pump();
    final record = tester.getRect(find.text("record"));
    final studio = tester.getRect(find.byKey(const ValueKey("studio")));
    expect(
      studio.contains(record.bottomRight),
      isTrue,
      reason: "the last shortcut should fit inside the studio after wrapping",
    );
  });

  testWidgets("a pick keeps its hit on its moment when dragged and trimmed", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final kinds = _Talk(library: true);
    addTearDown(kinds.delete);
    final studio = await _open(tester, kinds, deck: _kindDeck);
    const key = "Kinds/hit/swoosh";
    PlacedClip pick() => studio.timeline.clips.singleWhere(
      (placed) => placed.clip.track == ClipTrack.pick,
    );

    final before = pick();
    expect(
      (before.lands, before.start, before.lead > 50.ms),
      (before.at, before.at - before.lead, true),
      reason: "a tone that swells should start before its beat, to hit on it",
    );

    await tester.timedDrag(
      find.byKey(const ValueKey("clip:$key:$key")),
      const Offset(120, 0),
      200.ms,
    );
    await tester.pumpAndSettle();
    final moved = pick();
    expect(
      (moved.lands - before.lands > 20.ms, moved.lead, moved.lands - moved.at),
      (true, before.lead, moved.clip.offset),
      reason: "a drag should move the moment it lands on, not how it starts",
    );

    studio.setClip(
      studio.trimmedStart(moved, moved.clip.copyWith(cutIn: () => 40.ms)),
    );
    await tester.pumpAndSettle();
    final trimmed = pick();
    expect(
      (trimmed.lands, trimmed.start),
      (moved.lands, moved.start + 40.ms),
      reason: "cutting its start should leave the rest of the sound in place",
    );
  });

  testWidgets("a tile from a kind shows its kind and the chooser swaps it", (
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
    await tester.tap(find.byKey(ValueKey("choose:${other.hash}")));
    await tester.pumpAndSettle();
    expect(
      kinds.read().clips.pickRowOf(key),
      isNull,
      reason: "listening to a sound should not choose it yet",
    );
    await tester.tap(find.byKey(const ValueKey("choose:use")));
    await tester.pumpAndSettle();
    kinds.follow();
    await tester.pump();

    final pinned = kinds.read().clips.singleWhere(
      (clip) => clip.track == ClipTrack.pick,
    );
    expect(
      (pinned.track, pinned.id, pinned.sound),
      (ClipTrack.pick, key, PinnedSound(other.hash)),
      reason: "the chooser should pin the sound that was taken in studio.db",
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
    await tester.tap(find.byKey(const ValueKey("choose:auto")));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("choose:use")));
    await tester.pumpAndSettle();
    kinds.follow();
    await tester.pump();
    expect(
      kinds.read().clips.where((clip) => clip.track == ClipTrack.pick),
      isEmpty,
      reason: "going back to the automatic pick should remove the pin row",
    );
  });

  group("how long an automatic sound plays", () {
    const key = "Kinds/hit/swoosh";
    late _Talk kinds;
    late StudioController studio;

    Future<void> open(WidgetTester tester, Deck deck) async {
      await tester.binding.setSurfaceSize(const Size(1600, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      kinds = _Talk(library: true);
      addTearDown(kinds.delete);
      studio = await _open(tester, kinds, deck: deck);
      studio.selectPlacement(
        studio.timeline.clips.singleWhere((placed) => placed.kind != null),
      );
      await tester.pumpAndSettle();
    }

    PlacedClip pick() => studio.timeline.clips.singleWhere(
      (placed) => placed.clip.track == ClipTrack.pick,
    );

    testWidgets("it ends with its beat until a side is dragged", (
      tester,
    ) async {
      await open(tester, _strokeDeck);
      final before = pick();
      expect(
        (before.isCut, before.end),
        (true, before.beatEnd),
        reason: "a kind that ends with its beat should stop where it ends",
      );
      expect(
        find.byKey(const ValueKey("beat_span")),
        findsOneWidget,
        reason: "the selected sound should show how long its beat lasts",
      );

      final grip = find.byKey(const ValueKey("grip:out_ms"));
      final drag = await tester.startGesture(tester.getCenter(grip));
      await drag.moveBy(const Offset(-2, 0));
      await drag.moveBy(const Offset(-6, 0));
      await tester.pump();
      final heard = pick();
      expect(
        heard.end,
        lessThan(before.end),
        reason: "the side should follow the pointer",
      );
      expect(
        find.text(
          "${((heard.end - heard.start).inMilliseconds / 1000).toStringAsFixed(2)} s",
        ),
        findsWidgets,
        reason: "a drag should say how long the sound gets",
      );
      await drag.up();
      await tester.pumpAndSettle();
      kinds.follow();
      await tester.pump();
      final row = kinds.read().clips.pickRowOf(key)!;
      expect(
        (row.sound, row.cutOut != null, pick().start),
        (PinnedSound(before.sound.hash), true, before.start),
        reason: "a cut should stay with the sound it was made in",
      );

      await tester.tap(find.byKey(const ValueKey("inspector_fit_cut")));
      await tester.pumpAndSettle();
      expect(
        (pick().end, pick().clip.cutOut),
        (before.beatEnd, null),
        reason: "cut should put the end back at the end of the beat",
      );
    });

    testWidgets("the fade knob and the side are apart", (tester) async {
      await open(tester, _kindDeck);
      for (var press = 0; press < 3; press++) {
        await tester.tap(find.byTooltip("Zoom in"));
        await tester.pumpAndSettle();
      }
      final block = tester.getRect(
        find.byKey(const ValueKey("clip:$key:$key")),
      );
      final grip = tester.getRect(find.byKey(const ValueKey("grip:out_ms")));
      final knob = tester.getRect(find.byKey(const ValueKey("fade_out_ms")));
      expect(
        (grip.left >= block.right - .5, knob.center.dx < block.right),
        (true, true),
        reason: "the side should stand outside the clip and the fade in it",
      );
      await tester.dragFrom(knob.center, const Offset(-30, 0));
      await tester.pumpAndSettle();
      expect(
        (pick().fadeOut > Duration.zero, pick().clip.cutOut),
        (true, null),
        reason: "the knob should fade the sound and leave its length",
      );
    });

    testWidgets("a part of it is chosen in its waveform", (tester) async {
      await open(tester, _strokeDeck);
      final before = pick();
      final heard = before.part;
      await tester.tap(find.text("Edit waveform"));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey("source_view")),
        findsOneWidget,
        reason: "an automatic sound should open in the waveform editor",
      );

      final out = tester.getCenter(find.byKey(const ValueKey("source_out")));
      await tester.dragFrom(out, const Offset(40, 0));
      await tester.pumpAndSettle();
      final longer = pick();
      expect(
        (longer.part.start, longer.part.end > heard.end, longer.isCut),
        (heard.start, true, false),
        reason: "the side should follow the pointer past the end of the beat",
      );
      expect(
        longer.clip.sound,
        PinnedSound(before.sound.hash),
        reason: "a part should stay with the sound it was chosen in",
      );

      final into = tester.getCenter(find.byKey(const ValueKey("source_in")));
      await tester.dragFrom(into, const Offset(60, 0));
      await tester.pumpAndSettle();
      final later = pick();
      expect(
        (later.part.start > heard.start, later.part.end, later.lands),
        (true, longer.part.end, before.lands),
        reason: "the part should play at the moment of the sound",
      );

      final sides = [
        for (final side in ["source_in", "source_out"])
          tester.getCenter(find.byKey(ValueKey(side))),
      ];
      await tester.dragFrom(
        (sides.first + sides.last) / 2,
        const Offset(30, 0),
      );
      await tester.pumpAndSettle();
      final slipped = pick();
      expect(
        (
          slipped.part.start < later.part.start,
          slipped.part.end - slipped.part.start,
        ),
        (true, later.part.end - later.part.start),
        reason: "a drag inside should choose another part as long",
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey("inspector_fit_cut")));
      await tester.pumpAndSettle();
      expect(
        pick().end,
        before.beatEnd,
        reason: "cut should have it stop with its beat again",
      );
    });

    testWidgets("a part of a stretched sound still fills its beat", (
      tester,
    ) async {
      await open(tester, _slideDeck);
      studio.setFit(pick(), ClipFit.stretch);
      await tester.pumpAndSettle();
      final before = pick();
      final source = before.part;
      expect(
        (source.start, source.end),
        (before.clip.fromIn(before.sound), before.clip.toIn(before.sound)),
        reason: "a stretched sound should show all it plays of the recording",
      );
      expect(
        (before.timeAt(before.sourceAt(before.lands)) - before.lands).abs(),
        lessThan(1.ms),
        reason: "the talk and the recording should agree on a moment",
      );
      studio.setPart(before, ClipField.cutOut, source.end - 30.ms);
      await tester.pumpAndSettle();
      expect(
        (pick().fit, (pick().end - pick().beatEnd!).abs() < 5.ms),
        (ClipFit.stretch, true),
        reason: "the part should be stretched to the beat",
      );
    });

    testWidgets("a part that leaves out the hit starts at its moment", (
      tester,
    ) async {
      await open(tester, _kindDeck);
      final before = pick();
      expect(
        before.lead,
        greaterThan(50.ms),
        reason: "the whole sound should start before its moment",
      );
      studio.setPart(before, ClipField.cutOut, 40.ms);
      await tester.pumpAndSettle();
      expect(
        (pick().start, pick().lands),
        (before.lands, before.lands),
        reason: "without its hit it should start on the moment",
      );
    });

    testWidgets("the chooser goes on to the waveform", (tester) async {
      await open(tester, _kindDeck);
      final other = kinds.whooshes.firstWhere(
        (sound) => sound.hash != pick().sound.hash,
      );
      await tester.tap(find.byKey(const ValueKey("inspector_choose")));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey("choose:${other.hash}")));
      await tester.pump(100.ms);
      await tester.tap(find.byKey(const ValueKey("choose:edit")));
      await tester.pumpAndSettle();
      expect(
        (
          find.byKey(const ValueKey("sound_chooser")).evaluate().length,
          studio.waveform?.sound.hash,
        ),
        (0, other.hash),
        reason: "the sound just chosen should open in the waveform editor",
      );
    });

    testWidgets("a sound tried here plays its movement to the end", (
      tester,
    ) async {
      await open(tester, _slideDeck);
      final before = pick();
      final beat = studio.timeline.stages.single.beats.single;
      studio
        ..triesSounds = true
        ..choosing = before.key
        ..audition(before.sound);
      await tester.pump();
      final last = [before.end, beat.end].reduce((a, b) => a > b ? a : b);
      expect(
        beat.end > before.end,
        isTrue,
        reason: "the movement should outlast its sound here",
      );
      studio.advance(last + 900.ms - studio.playhead);
      expect(
        (studio.trying, studio.playhead),
        (true, last + 900.ms),
        reason: "the slide should show the whole movement and a moment more",
      );
      studio.advance(200.ms);
      await tester.pumpAndSettle();
      expect(
        (studio.trying, studio.playhead),
        (false, before.lands),
        reason: "the playhead should then go back to the moment",
      );
      studio.choosing = null;
      await tester.pumpAndSettle();
    });

    testWidgets("it plays slower or faster on its moment", (tester) async {
      await open(tester, _kindDeck);
      final before = pick();
      final slider = find.byKey(const ValueKey("inspector_speed"));
      await tester.ensureVisible(slider);
      final drag = await tester.startGesture(tester.getCenter(slider));
      await drag.moveBy(const Offset(20, 0));
      await drag.moveBy(const Offset(20, 0));
      await tester.pump();
      expect(
        (pick().stretch > 1, pick().played < before.played, studio.canUndo),
        (true, true, false),
        reason: "the clip should show its new length before the drag ends",
      );
      await drag.up();
      await tester.pumpAndSettle();
      expect(
        (pick().stretch > 1, studio.canUndo),
        (true, true),
        reason: "the end of the drag should keep the speed as one edit",
      );

      await tester.tap(find.text("${pick().stretch.toStringAsFixed(2)}×"));
      await tester.pumpAndSettle();
      await tester.enterText(_typedIn("Speed"), "9");
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(
        find.text("Enter 0.25 to 4×."),
        findsOneWidget,
        reason: "a speed out of reach should say what is possible",
      );
      await tester.enterText(_typedIn("Speed"), "0,5");
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      final slow = pick();
      expect(
        (slow.stretch, slow.lands, slow.part, slow.clip.sound),
        (.5, before.lands, before.part, PinnedSound(before.sound.hash)),
        reason: "half the speed should play the same part on the same moment",
      );
      expect(
        (slow.played - before.played * 2).abs(),
        lessThan(3.ms),
        reason: "half the speed should take twice as long",
      );

      studio.setPart(slow, ClipField.cutOut, slow.part.end - 40.ms);
      await tester.pumpAndSettle();
      expect(
        (
          (pick().stretch - .5).abs() < .01,
          (slow.played - pick().played - 80.ms).abs() < 3.ms,
        ),
        (true, true),
        reason: "a part chosen later should keep the speed",
      );

      studio.setSpeed(pick(), 1);
      await tester.pumpAndSettle();
      expect(
        (pick().stretch, pick().clip.fit, pick().clip.length),
        (1.0, null, null),
        reason: "a speed of one should play the sound as recorded",
      );
    });

    testWidgets("a sound cut by its beat keeps its part at another speed", (
      tester,
    ) async {
      await open(tester, _strokeDeck);
      final before = pick();
      studio.setSpeed(before, 2);
      await tester.pumpAndSettle();
      final fast = pick();
      expect(
        (
          (fast.part.end - before.part.end).abs() < 2.ms,
          (fast.played * 2 - before.played).abs() < 4.ms,
          fast.lands,
          fast.fadeOut,
        ),
        (true, true, before.lands, before.fadeOut * .5),
        reason: "what was heard should play in half the time",
      );
      studio.setSpeed(fast, 1);
      await tester.pumpAndSettle();
      expect(
        ((pick().played - before.played).abs() < 2.ms, pick().stretch),
        (true, 1.0),
        reason: "as recorded, the same part should last as long as before",
      );
    });

    testWidgets("it stretches to its beat", (tester) async {
      await open(tester, _slideDeck);
      final before = pick();
      await tester.tap(find.byKey(const ValueKey("inspector_fit_stretch")));
      await tester.pumpAndSettle();
      final after = pick();
      expect(
        (after.end - after.beatEnd!).abs(),
        lessThan(5.ms),
        reason: "a stretched sound should end when its beat does",
      );
      expect(
        (after.lands, after.sound),
        (before.lands, before.sound),
        reason: "it should still hit on its moment, with the same sound",
      );
    });
  });

  testWidgets("a sound of the talk can be chosen for a beat", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final kinds = _Talk(library: true);
    addTearDown(kinds.delete);
    final recorded = File("${kinds.folder}/tock.wav")
      ..writeAsBytesSync(
        wavOf([for (var i = 0; i < 9600; i++) i % 90], rate: 48000),
      );
    final tock = recorded.measuredWav(name: "tock");
    StudioStore.open(kinds.db)
      ..apply(
        StudioChange(
          [RowEdit.sound(tock.hash, tock)],
          audio: {tock.hash: recorded.path},
        ),
        folder: kinds.folder,
      )
      ..close();
    kinds.follow();
    final studio = await _open(tester, kinds, deck: _kindDeck);
    studio.selectPlacement(
      studio.timeline.clips.singleWhere((placed) => placed.kind != null),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("inspector_choose")));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey("choose:search")), "tock");
    await tester.pump(100.ms);
    await tester.tap(find.byKey(ValueKey("choose:${tock.hash}")));
    await tester.pump(100.ms);
    expect(
      kinds.audio.played.last.map((mix) => mix.placed.sound.hash),
      contains(tock.hash),
      reason: "choosing a sound should let the presenter hear it",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(
      (
        find.byKey(const ValueKey("sound_chooser")).evaluate().length,
        studio.timeline.clips.singleWhere((p) => p.kind != null).sound.hash,
        studio.layer.library.sounds.containsKey(tock.hash),
        studio.layer.library.groupOf("whoosh").contains(tock),
      ),
      (0, tock.hash, true, false),
      reason: "Enter should use it here only, and keep it in the library",
    );
  });

  testWidgets("a sound that cannot be used keeps the chooser open", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final kinds = _Talk(library: true);
    addTearDown(kinds.delete);
    final studio = await _open(tester, kinds, deck: _kindDeck);
    studio.selectPlacement(
      studio.timeline.clips.singleWhere((placed) => placed.kind != null),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("inspector_choose")));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey("choose:search")), "tick");
    await tester.pump(100.ms);
    final lost = File("${kinds.folder}/${kinds.tick.file}");
    if (lost.existsSync()) lost.deleteSync();
    await tester.tap(find.byKey(ValueKey("choose:${kinds.tick.hash}")));
    await tester.pump(100.ms);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    for (var frame = 0; frame < 30; frame++) {
      await tester.pump(16.ms);
    }
    expect(
      (
        find.byKey(const ValueKey("sound_chooser")).evaluate().length,
        studio.error != null,
        studio.timeline.clips.singleWhere((p) => p.kind != null).sound.hash ==
            kinds.tick.hash,
      ),
      (1, true, false),
      reason: "the chooser should stay to say what went wrong",
    );
  });

  testWidgets("music loops, stops at a beat and fades over", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk)
      ..insert(talk.tick, ClipTrack.music, Duration.zero);
    await tester.pumpAndSettle();
    PlacedClip music() => studio.timeline.clips.singleWhere(
      (p) => p.clip.track == ClipTrack.music,
    );
    await tester.ensureVisible(find.byKey(const ValueKey("inspector_loop")));
    await tester.tap(find.byKey(const ValueKey("inspector_loop")));
    await tester.pumpAndSettle();
    expect(
      (music().loops, music().end),
      (true, studio.timeline.length),
      reason: "a loop should play until the talk ends",
    );
    expect(
      find.byKey(const ValueKey("grip:out_ms")),
      findsNothing,
      reason: "a loop has no end of its own to drag",
    );
    final round = music().kept;
    studio.setSpeed(music(), 2);
    await tester.pumpAndSettle();
    expect(
      (music().loops, (music().kept * 2 - round).abs() < 3.ms, music().end),
      (true, true, studio.timeline.length),
      reason: "a faster loop should play shorter rounds until the talk ends",
    );
    studio.setSpeed(music(), 1);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey("inspector_until")));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Stage · orbit"));
    await tester.pumpAndSettle();
    final orbit = studio.timeline.stages.last.start;
    expect(
      (music().fadeAt, music().end),
      (orbit, orbit + music().clip.handover),
      reason: "the music should fade out where the stage starts",
    );
  });

  testWidgets("a kind without sounds shows where one belongs and takes one", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final kinds = _Talk(library: true);
    addTearDown(kinds.delete);
    final studio = await _open(tester, kinds, deck: _chimeDeck);
    final spot = find.byKey(const ValueKey("silent:Kinds/hit/swoosh"));
    expect(
      find.descendant(of: spot, matching: find.textContaining("chime")),
      findsOneWidget,
      reason: "the empty spot should name the kind of sound that belongs there",
    );

    await tester.tap(spot);
    await tester.pumpAndSettle();
    final saved = kinds.whooshes.first;
    await tester.tap(find.byKey(ValueKey("choose:${saved.hash}")));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("choose:everywhere")));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("choose:use")));
    await tester.pumpAndSettle();
    kinds.follow();
    await tester.pumpAndSettle();
    expect(
      studio.timeline.clips.singleWhere((p) => p.kind != null).sound.hash,
      saved.hash,
      reason: "a sound given to the kind should play at the beat by itself",
    );
    expect(
      studio.layer.library.groupOf("whoosh"),
      contains(saved),
      reason: "the sound should stay in the kinds it was in",
    );
    expect(spot, findsNothing, reason: "the spot should be filled");
  });

  testWidgets("one automatic sound can stay silent and play again", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final kinds = _Talk(library: true);
    addTearDown(kinds.delete);
    final studio = await _open(tester, kinds, deck: _kindDeck);
    const key = "Kinds/hit/swoosh";
    await tester.tap(
      find.byKey(const ValueKey("clip:$key:$key")),
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("choose:silent")));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("choose:use")));
    await tester.pumpAndSettle();
    expect(
      (studio.timeline.clips.length, studio.timeline.silentHits.single.muted),
      (0, true),
      reason: "the beat should play nothing and say it is muted",
    );

    await tester.tap(find.byKey(const ValueKey("silent:$key")));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("choose:auto")));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey("choose:use")));
    await tester.pumpAndSettle();
    kinds.follow();
    await tester.pump();
    expect(
      (studio.timeline.silentHits.length, kinds.read().clips.pickRowOf(key)),
      (0, null),
      reason: "playing again should leave no change behind",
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
          ..listen((event) {
            if (event case PresentationCue(:final cue)) cues.add(cue);
          });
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

  testWidgets("Shift moves the border of two stages and nothing after it", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    final (intro, orbit) = (
      studio.timeline.stages.elementAt(0),
      studio.timeline.stages.elementAt(1),
    );
    final end = studio.timeline.length;
    final edge = find.descendant(
      of: find.byKey(const ValueKey("stage:Launch/intro")),
      matching: find.byKey(const ValueKey("edge")),
    );

    final hand = await tester.startGesture(
      tester.getCenter(edge),
      kind: PointerDeviceKind.mouse,
    );
    await hand.moveBy(const Offset(20, 0));
    await hand.moveBy(const Offset(20, 0));
    await tester.pump();
    expect(
      studio.timeline.length,
      end + 500.ms,
      reason: "without Shift everything after it moves along",
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(
      (studio.timeline.stages.elementAt(1).start, studio.timeline.length),
      (orbit.start + 500.ms, end),
      reason: "pressing Shift during the drag keeps the end in place",
    );
    await hand.up();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    await tester.pump();
    expect(
      studio.timeline.stages.elementAt(1).speed,
      1,
      reason: "the next stage gives what it was held, not its motion",
    );
    expect(
      studio.timeline.length,
      end,
      reason: "letting go keeps what the drag showed",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.pump();
    await tester.pump();
    expect(
      (studio.timeline.stages.elementAt(0).end, studio.timeline.length),
      (intro.end, end),
      reason: "one undo takes both stages back",
    );
  });

  testWidgets("no border drag moves what comes after the next stage", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    final (intro, orbit) = (
      studio.timeline.stages.elementAt(0),
      studio.timeline.stages.elementAt(1),
    );
    for (final by in [-9000, -1003, -217, -8, 9, 333, 1711, 3500, 9000]) {
      studio
        ..previewAll(studio.borderEdit(intro, orbit, intro.length + by.ms))
        ..commitPreview();
      await tester.pump();
      await tester.pump();
      expect(
        studio.timeline.stages.elementAt(1).end,
        orbit.end,
        reason: "the end of the next stage should stay for a move of $by ms",
      );
      expect(
        studio.timeline.stages.elementAt(1).start,
        allOf(greaterThan(intro.start), lessThan(orbit.end)),
        reason: "both stages should be left with some time",
      );
      await studio.undo();
      await tester.pump();
    }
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
    "Shift dragging a sound onto voice links it and fixed time releases it",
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
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.drag(
        block("tick"),
        tester.getCenter(block("Launch/intro")) -
            tester.getCenter(block("tick")),
      );
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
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

  testWidgets("a plain drag onto the stages or beats links a sound", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    Finder tick() => find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith("clip:tick:"),
    );
    final before = studio.timeline.clips
        .firstWhere((p) => p.clip.id == "tick")
        .start;
    for (final (block, key) in [
      ("stage:Launch/orbit", "Launch/orbit"),
      ("beat:Launch/intro/rise", "Launch/intro/rise"),
    ]) {
      final target = tester.getRect(find.byKey(ValueKey(block)));
      final gesture = await tester.startGesture(
        tester.getCenter(tick()),
        kind: PointerDeviceKind.mouse,
      );
      await gesture.moveBy(const Offset(0, -20));
      await gesture.moveTo(target.centerLeft + const Offset(4, 0));
      await tester.pump();
      expect(
        find.textContaining("Link to "),
        findsOneWidget,
        reason: "the drag should say what it will link to at $block",
      );
      await gesture.up();
      await tester.pumpAndSettle();
      expect(
        studio.selectedClip?.key,
        key,
        reason: "letting go on $block should have the sound follow it",
      );
      expect(
        studio.placement?.start,
        before,
        reason: "linking should keep when the sound is heard",
      );
    }
  });

  testWidgets("dragging a beat makes it wait and the inspector undoes it", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    const rise = "Launch/intro/rise";
    Duration? wait() =>
        talk.read().settings.valueOf<Duration>(StudioSetting.wait, rise);
    TimelineBeat beat() => studio.timeline.stages
        .expand((stage) => stage.beats)
        .firstWhere((beat) => beat.key == rise);
    final before = beat();
    final next = studio.timeline.stageOf(0, 1)!.start;

    await tester.drag(find.byKey(const ValueKey("beat:$rise")), _halfSecond);
    await tester.pumpAndSettle();
    expect(
      (wait()! - 500.ms).inMilliseconds.abs(),
      lessThan(17),
      reason: "40 px at 80 px a second should be half a second of wait",
    );
    expect(
      (beat().start, beat().length),
      (before.start + wait()!, before.length),
      reason: "the beat should start later and last as long as it did",
    );
    expect(
      find.byKey(const ValueKey("wait:$rise")),
      findsOneWidget,
      reason: "the timeline should show the wait",
    );
    expect(
      studio.timeline.stageOf(0, 1)!.start,
      greaterThanOrEqualTo(next),
      reason: "the next stage should never come sooner for a wait",
    );

    final once = wait()!;
    await tester.drag(find.byKey(const ValueKey("beat:$rise")), _halfSecond);
    await tester.pumpAndSettle();
    expect(
      (wait()! - once - 500.ms).inMilliseconds.abs(),
      lessThan(17),
      reason: "a second drag should go on from where the first one left it",
    );

    await tester.drag(
      find.byKey(const ValueKey("beat:$rise")),
      -_halfSecond * 4,
    );
    await tester.pumpAndSettle();
    expect(
      (wait(), beat().start),
      (Duration.zero, before.start),
      reason: "dragging back past the start should leave no wait",
    );
    studio.unset(StudioSetting.wait.on(rise));
    await tester.pumpAndSettle();
    expect(
      (wait(), beat()),
      (null, before),
      reason: "giving the wait back should leave the code's timing",
    );

    studio.setWait(rise, 300.ms);
    await tester.pumpAndSettle();
    expect(wait(), 300.ms, reason: "a wait set by value should be written");
    expect(
      find.byKey(const ValueKey("inspector_wait")),
      findsOneWidget,
      reason: "the inspector of the beat should show its wait",
    );
  });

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

  Future<StudioController> openWide(WidgetTester tester) {
    tester.view
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return _open(tester, talk);
  }

  for (final (place, spot) in [
    ("the timeline", find.byKey(const ValueKey("studio_ruler"))),
    ("the slide", find.text("launch")),
  ]) {
    testWidgets("Space plays after a click from the search to $place", (
      tester,
    ) async {
      final studio = await openWide(tester);
      await tester.tap(
        find.byKey(const ValueKey("browser:search")),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      await tester.tapAt(
        tester.getCenter(spot.first),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump(400.ms);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(
        studio.playing,
        isTrue,
        reason: "leaving the search should give the keys back to the studio",
      );
      studio.togglePlay();
      await tester.pump();
    });
  }

  testWidgets("a click on the timeline takes the keys from the sound list", (
    tester,
  ) async {
    final studio = await openWide(tester);
    await tester.tap(find.byKey(ValueKey("browser:sound:${talk.tick.hash}")));
    await tester.pump(400.ms);
    await tester.tap(find.byKey(const ValueKey("studio_ruler")));
    await tester.pump(400.ms);
    studio.seek(100.ms, sound: false);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.pump();
    expect(
      studio.range,
      isNotNull,
      reason: "I should mark the timeline that was clicked, not the sound",
    );
  });

  for (final (from, spot) in [
    ("the search", "browser:search"),
    ("the sound list", "browser:sound:"),
  ]) {
    for (final clicks in [true, false]) {
      if (!clicks && from == "the search") continue;
      testWidgets("Escape leaves the waveform from $from, clicked: $clicks", (
        tester,
      ) async {
        final studio = await openWide(tester);
        studio
          ..select(const SelectedClip("Launch/intro"))
          ..openWaveform();
        await tester.pumpAndSettle();
        final key = spot.endsWith(":") ? "$spot${talk.tick.hash}" : spot;
        await tester.tap(
          find.byKey(ValueKey(key)),
          kind: PointerDeviceKind.mouse,
        );
        await tester.pump(400.ms);
        if (clicks) {
          await tester.tap(
            find.byKey(const ValueKey("source_view")),
            kind: PointerDeviceKind.mouse,
          );
          await tester.pump(400.ms);
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        expect(
          studio.waveform,
          isNull,
          reason: "one Escape should go back to the timeline",
        );
      });
    }
  }

  group("the speed of a stage", () {
    Finder edge(String key) => find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.byKey(const ValueKey("edge")),
    );

    double? speedOf(_Talk talk) =>
        talk.read().settings.valueOf<double>(StudioSetting.speed, _orbit);

    testWidgets("dragging a stage below its motion plays it faster, and "
        "dragging it out again slows it before it holds", (tester) async {
      await tester.binding.setSurfaceSize(const Size(1600, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final studio = await _open(tester, talk);
      TimelineStage orbit() => studio.timeline.stageOf(0, 1)!;
      studio.setHold(_orbit, orbit().rests);
      await tester.pumpAndSettle();
      final beat = orbit().beats.single.length;

      await tester.drag(edge("stage:$_orbit"), const Offset(-20, 0));
      await tester.pumpAndSettle();
      expect(
        speedOf(talk),
        closeTo(2, .1),
        reason: "half the time should need twice the speed",
      );
      expect(
        orbit().length,
        lessThan(300.ms),
        reason: "the stage should end where it was dragged",
      );
      expect(
        orbit().beats.single.length,
        lessThan(beat * .6),
        reason: "the beats should shrink along",
      );
      expect(
        find.textContaining("orbit  "),
        findsOneWidget,
        reason: "the block should say how fast it plays",
      );

      await tester.drag(edge("stage:$_orbit"), const Offset(80, 0));
      await tester.pumpAndSettle();
      expect(
        speedOf(talk),
        isNull,
        reason: "a stage with room again should play as written",
      );
      expect(
        orbit().beats.single.length,
        beat,
        reason: "the beats should be back at their own length",
      );
      expect(
        orbit().length,
        greaterThan(orbit().rests + 500.ms),
        reason: "the rest of the drag should hold the stage",
      );
    });

    testWidgets("undo puts back the hold and the speed of one drag at once", (
      tester,
    ) async {
      final studio = await _open(tester, talk);
      final before = talk.read().settings;
      studio.setHold(_orbit, 250.ms);
      await tester.pumpAndSettle();
      expect(speedOf(talk), 2, reason: "the stage should play faster");
      await studio.undo();
      await tester.pumpAndSettle();
      expect(
        talk.read().settings,
        before,
        reason: "one undo should take back the whole drag",
      );
    });

    testWidgets("the inspector sets it and keeps a held stage as long", (
      tester,
    ) async {
      final studio = await _open(tester, talk);
      studio
        ..setHold(_orbit, 3.seconds)
        ..select(const SelectedStage(_orbit));
      await tester.pumpAndSettle();
      studio.setStageSpeed(studio.timeline.stageOf(0, 1)!, 2);
      await tester.pumpAndSettle();
      final orbit = studio.timeline.stageOf(0, 1)!;
      expect(
        (orbit.speed, orbit.length),
        (2, 3.seconds),
        reason: "the motion should be faster in a stage as long as before",
      );
      expect(
        find.byKey(const ValueKey("inspector_speed")),
        findsOneWidget,
        reason: "a selected stage should offer its speed",
      );
      await tester.tap(find.byTooltip("Back to its own speed"));
      await tester.pumpAndSettle();
      expect(speedOf(talk), isNull, reason: "the reset should clear the speed");
    });

    testWidgets("a beat of a faster stage takes the length it is dragged to", (
      tester,
    ) async {
      final studio = await _open(tester, talk);
      studio.setHold(_orbit, 250.ms);
      await tester.pumpAndSettle();
      studio.setLength(_drift, 400.ms);
      await tester.pumpAndSettle();
      expect(
        studio.timeline.stageOf(0, 1)!.beats.single.length,
        400.ms,
        reason: "the block should be as long as it was made",
      );
    });
  });

  testWidgets("overlapping beats take a row each while they are in sight", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk, deck: _overlapDeck);
    await tester.pumpAndSettle();
    Rect rect(String key) => tester.getRect(find.byKey(ValueKey(key)));
    double height() => rect("track:Beats").height;
    final open = height();
    final long = rect("beat:Overlaps/both/long");
    final short = rect("beat:Overlaps/both/short");
    expect(
      short.top,
      greaterThanOrEqualTo(long.bottom),
      reason: "a beat that plays along with another should lie below it",
    );
    expect(
      rect("track:Beats").bottom,
      greaterThanOrEqualTo(short.bottom),
      reason: "the track should be tall enough for both",
    );
    final voice = rect("track:Voice").top;

    Future<void> pan(double dx) => tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(find.byKey(const ValueKey("track:Voice"))),
        scrollDelta: Offset(dx, 0),
      ),
    );
    await pan(900);
    await tester.pump();
    await tester.pump(110.ms);
    expect(
      height(),
      allOf(lessThan(open), greaterThan(22)),
      reason: "the rows should close smoothly, not in a jump",
    );
    await tester.pumpAndSettle();
    expect(
      height(),
      22,
      reason: "one row is enough once the overlap is out of sight",
    );
    expect(
      rect("track:Voice").top,
      lessThan(voice),
      reason: "the tracks below should move up",
    );

    await pan(-900);
    await tester.pumpAndSettle();
    expect(height(), open, reason: "the rows should open again in sight");
    expect(studio.playhead, Duration.zero, reason: "panning should not seek");
  });

  testWidgets("dragging a stage follows the pointer before the talk is "
      "played again", (tester) async {
    final studio = await _open(tester, talk, deck: _longDeck);
    await tester.pumpAndSettle();
    final stages = studio.timeline.stages.toList();
    final played = studio.play;
    for (var step = 1; step <= 5; step++) {
      final hold = stages.first.length + 1.seconds * step;
      studio.preview(studio.holdEdit(stages.first.key, hold));
      await tester.pump(16.ms);
      expect(
        studio.timeline.stages.first.length,
        hold,
        reason: "the dragged stage should follow in the same frame",
      );
      expect(
        studio.timeline.stages.last.start,
        stages.last.start + 1.seconds * step,
        reason: "the stages after it should move along",
      );
      expect(
        studio.play,
        same(played),
        reason: "a drag should not wait for the talk to be played again",
      );
    }
    final dragged = studio.timeline;
    studio.commitPreview();
    await tester.pumpAndSettle();
    expect(
      studio.play,
      isNot(same(played)),
      reason: "the talk should be played again once the drag ended",
    );
    expect(
      studio.timeline,
      dragged,
      reason: "the played talk should have the times the drag showed",
    );
  });

  testWidgets("a stage that only shifts along with a drag keeps its content", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    await tester.pumpAndSettle();
    final first = studio.timeline.stages.first;
    final last = studio.timeline.stages.last;
    Finder label(TimelineStage stage) => find.descendant(
      of: find.byKey(ValueKey("stage:${stage.key}")),
      matching: find.byType(Text),
    );
    final dragged = tester.widget(label(first));
    final shifted = tester.widget(label(last));
    final left = tester.getTopLeft(label(last)).dx;
    studio.preview(studio.holdEdit(first.key, first.length + 200.ms));
    await tester.pump();
    expect(
      tester.getTopLeft(label(last)).dx,
      greaterThan(left),
      reason: "the last stage should move along with the drag",
    );
    expect(
      tester.widget(label(last)),
      same(shifted),
      reason: "a stage that only moves should not be built again",
    );
    expect(
      tester.widget(label(first)),
      isNot(same(dragged)),
      reason: "the stage that got longer should be built again",
    );
    studio.preview(null);
    await tester.pumpAndSettle();
  });

  testWidgets("an export gets a talk that is played to its end", (
    tester,
  ) async {
    final studio = await _open(tester, talk, deck: _longDeck);
    await tester.pumpAndSettle();
    final stage = studio.timeline.stages.first;
    studio.setHold(stage.key, stage.length + 1.seconds);
    final flushed = studio.flush();
    expect(
      studio.play.steps(0).first.hold,
      stage.length + 1.seconds,
      reason: "waiting for the edits should finish the play of them",
    );
    await tester.pumpAndSettle();
    await flushed;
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

  testWidgets("the zoomed waveform follows a seek beyond its window", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    studio
      ..select(const SelectedClip("Launch/intro"))
      ..openWaveform(at: 200.ms);
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byTooltip("Zoom into source"));
      await tester.pumpAndSettle();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pumpAndSettle();
    final cursor = tester.getCenter(
      find.byKey(const ValueKey("source_cursor")),
    );
    expect(
      tester
          .getRect(find.byKey(const ValueKey("source_view")))
          .contains(cursor),
      isTrue,
      reason:
          "Going to the end should reveal the edit point without resetting zoom",
    );
  });

  testWidgets("slipping a zoomed clip keeps both trim handles anchored", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    studio.select(const SelectedClip("Launch/intro"));
    studio.setClip(
      studio.selectedClip!.copyWith(cutIn: () => 400.ms, cutOut: () => 900.ms),
    );
    studio.openWaveform();
    await tester.pumpAndSettle();
    final ruler = find.byKey(const ValueKey("source_ruler"));
    final left = find.byKey(const ValueKey("source_in"));
    final right = find.byKey(const ValueKey("source_out"));
    await tester.tap(ruler);
    await tester.pump();
    expect(
      (studio.playhead - studio.placement!.start - 250.ms).abs(),
      lessThan(1.ms),
      reason: "A short cut should open centered with a little context",
    );
    await tester.tap(find.byTooltip("Zoom into source"));
    await tester.pumpAndSettle();
    final a = tester.getCenter(left).dx;
    final b = tester.getCenter(right).dx;
    await tester.drag(
      find.byKey(const ValueKey("source_view")),
      const Offset(45, 0),
    );
    await tester.pumpAndSettle();
    expect(
      studio.selectedClip!.cutIn,
      lessThan(400.ms),
      reason: "A rightward slip should bring earlier samples into view",
    );
    expect(
      tester.getCenter(left).dx,
      closeTo(a, .01),
      reason: "The in point stays fixed on screen during slip",
    );
    expect(
      tester.getCenter(right).dx,
      closeTo(b, .01),
      reason: "The out point stays fixed on screen during slip",
    );
    await tester.tap(find.byTooltip("Fit source"));
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(right).dx - tester.getCenter(left).dx,
      lessThan(tester.getSize(ruler).width / 3),
      reason: "Fit source reveals the rest of the original recording",
    );
  });

  testWidgets("leaving a trim field keeps its time, and Escape does not", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    studio
      ..select(const SelectedClip("Launch/intro"))
      ..openWaveform();
    await tester.pumpAndSettle();
    final field = find.descendant(
      of: find.byKey(const ValueKey("inspector_in")),
      matching: find.byType(TextField),
    );
    String displayed() => tester.widget<TextField>(field).controller!.text;
    final original = displayed();
    await tester.enterText(field, "320ms");
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(
      displayed(),
      original,
      reason: "Escape discards the draft without leaving the source view",
    );
    await tester.enterText(field, "oops");
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(
      displayed(),
      "oops",
      reason: "An invalid entry stays available for correction",
    );
    await tester.tapAt(const Offset(400, 200));
    await tester.pumpAndSettle();
    expect(
      (
        displayed(),
        tester.widget<TextField>(field).decoration!.errorText == null,
        studio.selectedClip!.cutIn,
      ),
      ("oops", false, null),
      reason: "a time that does not read should stay, saying why it is no time",
    );
    expect(
      tester
          .renderObject<RenderParagraph>(
            find.descendant(
              of: field,
              matching: find.textContaining("Try 1.5s"),
            ),
          )
          .didExceedMaxLines,
      isFalse,
      reason: "how to write a time should be readable to its end",
    );
    await tester.tap(field);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(
      displayed(),
      original,
      reason: "Escape should put the time in effect back",
    );
    for (final (typed, leave) in [
      ("320ms", () => tester.tapAt(const Offset(400, 200))),
      ("340ms", () => tester.sendKeyEvent(LogicalKeyboardKey.tab)),
    ]) {
      await tester.tap(field);
      await tester.enterText(field, typed);
      await leave();
      await tester.pumpAndSettle();
      expect(
        displayed(),
        studioTime(StudioValue.duration.parse(typed) as Duration),
        reason: "leaving the field should keep the typed time",
      );
    }
    expect(
      studio.selectedClip!.cutIn,
      340.ms,
      reason: "the clip should play from the time that shows",
    );
  });

  testWidgets("the side panel changes gain and cut", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    studio.select(const SelectedClip("Launch/intro"));
    await tester.pump();

    expect(
      find.byKey(const ValueKey("inspector_in")),
      findsNothing,
      reason: "The basic inspector hides source trim fields",
    );
    await tester.tap(find.text("Edit waveform"));
    await tester.pumpAndSettle();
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
      find.text("${preview.toStringAsFixed(1).replaceFirst("-", "−")} dB"),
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

  testWidgets(
    "a failed start stops the transport instead of looping silently",
    (tester) async {
      final studio = await _open(tester, talk);
      final first = talk.audio.loading = Completer<void>();
      studio.togglePlay();
      first.completeError(StateError("Audio device disconnected"));
      await tester.pump();
      await tester.pump(500.ms);
      expect(
        studio.playing,
        isFalse,
        reason: "An unavailable device must stop playback",
      );
      expect(
        studio.playhead,
        Duration.zero,
        reason: "A retry should start at the same time",
      );
      expect(
        studio.error,
        contains("device disconnected"),
        reason: "The presenter should see why playback stopped",
      );
    },
  );

  testWidgets("the clock waits for the current mix after a seek", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    final first = talk.audio.loading = Completer<void>();
    studio.togglePlay();
    await tester.pump(500.ms);
    expect(
      studio.playhead,
      Duration.zero,
      reason: "A cold decode must not put the slide ahead of narration",
    );
    final next = talk.audio.loading = Completer<void>();
    studio.seek(400.ms);
    first.complete();
    await tester.pump(500.ms);
    studio.advance(100.ms);
    expect(
      studio.playhead,
      400.ms,
      reason: "An older load cannot release the new playback clock",
    );
    next.complete();
    await tester.pump();
    await tester.pump(100.ms);
    expect(
      studio.playhead,
      500.ms,
      reason: "Time advances only after the new mix starts",
    );
    studio.togglePlay();
    await tester.pump();
  });

  testWidgets("a stage can end on narration without splitting the audio", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    final start = studio.timeline.stageOf(0, 1)!.start;
    studio
      ..select(const SelectedStage(_orbit))
      ..seek(start + 1103.ms, sound: false);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey("stage_end_here")));
    await tester.pump();
    expect(
      studio.selectedStage!.hold,
      1103.ms,
      reason:
          "The hold should preserve the exact distance from the stage start",
    );
    await tester.tap(find.byTooltip("Go to start"));
    await tester.pump();
    expect(
      studio.playhead,
      start,
      reason: "The start time should seek to the selected stage",
    );
    expect(
      find.byKey(const ValueKey("stage_end_here")),
      findsNothing,
      reason: "The action should hide when it would erase the stage",
    );
    await tester.tap(find.byTooltip("Go to end"));
    await tester.pump();
    expect(
      studio.playhead,
      studio.selectedStage!.end,
      reason: "The end time should seek to the frame boundary",
    );
  });

  testWidgets("export waits for an edit and can retry after a failed save", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    talk.held!.holding = true;
    studio.setHold(_orbit, 3210.ms);
    await tester.pump();
    final failed = expectLater(
      studio.flush(),
      throwsStateError,
      reason: "A rejected pending edit must stop the film",
    );
    expect(
      talk.held!._held,
      hasLength(1),
      reason: "One save should still be waiting for acknowledgement",
    );
    talk.held!._held[0] = const StudioFileFailed("Disk full");
    talk.held!.release();
    await tester.pump();
    await failed;
    studio.setHold(_orbit, 3220.ms);
    await tester.pump();
    await studio.flush();
    expect(
      studio.selectedStage,
      isNull,
      reason: "Saving should leave the selection alone",
    );
    expect(
      talk.read().settings.valueOf<Duration>(StudioSetting.hold, _orbit),
      3220.ms,
      reason: "A retry should read the latest saved timing",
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
      "00:04.010",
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

  testWidgets("a studio file that broke is put back with one button", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final studio = await _open(tester, talk);
    await tester.pump();
    final whole = File(talk.db).readAsBytesSync();
    final before = studio.layer;
    File(talk.db).writeAsBytesSync(whole.sublist(0, whole.length ~/ 2));
    studio.setHold(_orbit, 4.seconds);
    await tester.pump();
    await tester.pump();

    expect(
      find.byKey(const ValueKey("studio_broken_file")),
      findsOneWidget,
      reason: "the presenter should see that the talk's times do not read",
    );
    await tester.tap(find.byKey(const ValueKey("studio_repair")));
    await tester.pump();
    await tester.pump();
    expect(
      find.byKey(const ValueKey("studio_broken_file")),
      findsNothing,
      reason: "the file should read again",
    );
    expect(
      studio.layer,
      before,
      reason: "the studio should show what the copy holds",
    );
    await tester.pumpAndSettle(StudioController.toastTime);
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
      find.textContaining("hold of orbit"),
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
      contains("Undo skipped hold of orbit"),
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
      contains("Undo skipped volume of tick"),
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

  test("a long effect sequence uses voices only near the playhead", () {
    final clip = StudioClip(
      id: "hit",
      track: ClipTrack.sound,
      key: StudioClip.fixed,
      sound: TalkSound(talk.tick),
    );
    final mix = [
      for (var i = 999; i >= 0; i--)
        PlacedClip(clip, talk.tick, clip.key, (i * 100).ms),
    ].mixFrom(Duration.zero);
    final queue = StudioPlaybackQueue(mix);
    expect(
      queue.capacity,
      lessThan(24),
      reason: "A thousand cues need only a short window of voices",
    );
    final played = <ClipMix>[];
    var elapsed = Duration.zero;
    for (var i = 0; i < 1000; i++) {
      played.addAll(queue.take(elapsed));
      final active = played.where((p) => p.delay + p.plays > elapsed);
      expect(
        active.length,
        lessThanOrEqualTo(queue.capacity),
        reason: "No queued voice may evict another at $elapsed",
      );
      final wait = queue.refillAfter(elapsed);
      if (wait == null) break;
      elapsed += wait;
    }
    expect(
      played,
      orderedEquals(mix.reversed),
      reason: "Every cue must be scheduled once, in chronological order",
    );
  });

  test("the audio clock remains active across gaps and skips expired cues", () {
    final clip = StudioClip(
      id: "hit",
      track: ClipTrack.sound,
      key: StudioClip.fixed,
      sound: TalkSound(talk.tick),
    );
    final mix = [
      for (final second in [1, 45, 80, 81, 82])
        PlacedClip(clip, talk.tick, clip.key, second.seconds),
    ].mixFrom(Duration.zero);
    final queue = StudioPlaybackQueue(mix);
    final first = queue.take(Duration.zero).toList();
    for (var wake = 0; wake < 5; wake++) {
      expect(
        queue.take(50.ms),
        isEmpty,
        reason: "A stalled device cannot consume another future voice",
      );
    }
    expect(
      first,
      orderedEquals(mix.take(2)),
      reason: "A pending voice should bridge a long gap",
    );
    expect(
      queue.refillAfter(Duration.zero),
      lessThan(45.seconds),
      reason: "The following cue must be queued before the engine goes idle",
    );
    expect(
      queue.take(80500.ms),
      orderedEquals(mix.skip(3)),
      reason: "An expired effect must not play late after a stall",
    );
    expect(
      queue.refillAfter(80500.ms),
      isNull,
      reason: "No timer is needed after the last group",
    );
  });

  test("a closing audio cache drains loads already in progress", () async {
    final clip = StudioClip(
      id: "hit",
      track: ClipTrack.sound,
      key: StudioClip.fixed,
      sound: TalkSound(talk.tick),
    );
    final gate = Completer<String>();
    final cache = SoundLoads<String>(
      const AudioFolders(talk: "/talk", library: "/library"),
      prepare: (_) async => "sound.wav",
      load: (_) => gate.future,
      exists: (_) => true,
    );
    final source = cache.of(
      PlacedClip(clip, talk.tick, clip.key, Duration.zero),
    );
    final pending = cache.drain();
    gate.complete("loaded");
    await pending;
    expect(
      cache.loaded,
      ["loaded"],
      reason: "A source that arrives during close must be included in disposal",
    );
    await source;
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

  testWidgets("closing while the microphone still finishes keeps the voice", (
    tester,
  ) async {
    final studio = await recordOrbit(tester);
    final finishing = talk.recorder.stopping = Completer<void>();
    final stopping = studio.stopRecording();
    await tester.pump();
    expect(
      find.text("Saving voice"),
      findsOneWidget,
      reason: "the presenter should see that the voice is not saved yet",
    );
    var flushed = false;
    unawaited(studio.flush().then((_) => flushed = true));
    final ending = studio.end();
    await tester.pump();
    expect(
      (talk.recorder.events.contains("dispose"), flushed),
      (false, false),
      reason: "neither closing nor an export should overtake the voice",
    );
    finishing.complete();
    await tester.runAsync(() => ending);
    expect(await stopping, isNotNull, reason: "the voice should be placed");
    expectKept("the microphone still busy");
  });

  testWidgets("a voice someone else recorded meanwhile stays to choose", (
    tester,
  ) async {
    final studio = await recordOrbit(tester);
    final theirs = StudioClip(
      track: ClipTrack.voice,
      key: _orbit,
      sound: TalkSound(
        StudioSound(
          hash: "d" * 64,
          name: "theirs",
          format: "wav",
          length: 2.seconds,
        ),
      ),
    );
    StudioStore.open(talk.db)
      ..apply(StudioChange([RowEdit.clip(theirs.id, theirs)]))
      ..close();
    talk.follow();
    await tester.pump();
    final mine = await tester.runAsync(studio.stopRecording);
    await tester.pump();
    expect(
      studio.voiceOf(_orbit)?.sound,
      mine!.sound,
      reason: "The stage should have the voice that was just recorded",
    );
    expect(
      [
        for (final side in StudioStore.read(
          talk.db,
          (store) => store.conflicts,
        ).single.versions)
          (side! as Map<String, Object?>)["sound"],
      ],
      [(mine.sound as TalkSound).sound.hash, "d" * 64],
      reason: "Both voices should be there to choose",
    );
  });

  testWidgets("a folder that cannot hold recordings is explained", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    File("${talk.folder}/build/studio_takes").createSync(recursive: true);
    expect(
      await studio.startRecording(_orbit),
      isFalse,
      reason: "there is nowhere to record to",
    );
    expect(
      studio.error,
      contains("Make that folder writable"),
      reason: "the presenter should know what to do",
    );
  });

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
        talks: const {"talk": _deck},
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
      contains("hold of intro"),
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

  testWidgets("undo and redo pressed at once are both done", (tester) async {
    final studio = await _open(tester, talk);
    studio.select(const SelectedStage(_orbit));
    await tester.pump();
    final code = studio.selectedStage!.length;

    studio.nudge(1);
    unawaited(studio.undo());
    unawaited(studio.redo());
    await tester.pumpAndSettle();

    expect(
      talk.read().settings.valueOf<Duration>(StudioSetting.hold, _orbit),
      code + 10.ms,
      reason: "the redo should wait for the undo and bring the nudge back",
    );
    expect(studio.canRedo, isFalse, reason: "nothing should be left to redo");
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

  testWidgets("a ruler drag held at the edge scrolls a long talk and stops on "
      "release", (tester) async {
    final studio = await _open(tester, talk);
    studio.setHold(_orbit, 60.seconds);
    await tester.pump();
    final ruler = tester.getRect(find.byKey(const ValueKey("studio_ruler")));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    final gesture = await tester.startGesture(
      ruler.centerLeft + const Offset(120, 0),
    );
    await gesture.moveTo(ruler.centerRight - const Offset(4, 0));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    final reached = studio.range!.end;
    await tester.pump(500.ms);
    await tester.pump(500.ms);
    expect(
      studio.range!.end,
      greaterThan(reached + 2.seconds),
      reason: "holding the pointer at the right edge should keep selecting",
    );
    expect(
      studio.range!.start,
      lessThan(reached),
      reason: "the anchor of the range should stay where the drag began",
    );
    await gesture.up();
    await tester.pump();
    final released = studio.range;
    await tester.pump(1.seconds);
    await tester.pumpAndSettle();
    expect(
      studio.range,
      released,
      reason: "nothing should scroll or select after the release",
    );
    expect(
      tester.binding.hasScheduledFrame,
      isFalse,
      reason: "the edge scroll should leave no ticker running",
    );
  });

  testWidgets("Escape abandons a ruler drag and keeps the old range", (
    tester,
  ) async {
    final studio = await _open(tester, talk);
    studio.setHold(_orbit, 60.seconds);
    await tester.pump();
    studio
      ..selectRange(1.seconds, 2.seconds)
      ..seek(1500.ms, sound: false);
    await tester.pump();
    final ruler = tester.getRect(find.byKey(const ValueKey("studio_ruler")));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    final gesture = await tester.startGesture(
      ruler.centerLeft + const Offset(300, 0),
    );
    await gesture.moveBy(const Offset(120, 0));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(
      studio.range!.start,
      greaterThan(2.seconds),
      reason: "the drag should select a new range before it is abandoned",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(studio.range, (
      start: 1.seconds,
      end: 2.seconds,
    ), reason: "Escape should bring back the range from before the drag");
    expect(
      studio.playhead,
      1500.ms,
      reason: "Escape should bring back the playhead from before the drag",
    );
    await gesture.moveBy(const Offset(60, 0));
    await tester.pump();
    expect(studio.range, (
      start: 1.seconds,
      end: 2.seconds,
    ), reason: "an abandoned drag should select nothing more");
    await gesture.up();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(
      studio.range,
      isNull,
      reason: "after the drag Escape should clear the range as before",
    );
  });

  testWidgets("a clip held at the edge keeps moving along a long talk, and "
      "only inside the tracks", (tester) async {
    final studio = await _open(tester, talk);
    studio.setHold(_orbit, 60.seconds);
    await tester.pump();
    Duration start() =>
        studio.timeline.clips.firstWhere((p) => p.clip.id == "tick").start;
    final before = start();
    final ruler = tester.getRect(find.byKey(const ValueKey("studio_ruler")));
    final from = tester.getCenter(clipBlock("tick"));

    final outside = await tester.startGesture(from);
    await outside.moveTo(Offset(ruler.right - 4, ruler.top - 60));
    await tester.pump();
    final above = start();
    await tester.pump(500.ms);
    await tester.pump(500.ms);
    expect(
      start(),
      above,
      reason: "a pointer that left the timeline upward should not scroll it",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await outside.up();
    await tester.pump();
    expect(start(), before, reason: "Escape should put the clip back");

    final gesture = await tester.startGesture(from);
    await gesture.moveTo(Offset(ruler.right - 4, from.dy));
    await tester.pump();
    final reached = start();
    await tester.pump(500.ms);
    await tester.pump(500.ms);
    expect(
      start(),
      greaterThan(reached + 2.seconds),
      reason: "holding the clip at the right edge should carry it on",
    );
    await gesture.up();
    await tester.pump();
    final dropped = start();
    await tester.pump(1.seconds);
    expect(
      start(),
      dropped,
      reason: "the clip should stay where it was released",
    );
    expect(
      studio.canUndo,
      isTrue,
      reason: "the whole scrolled move should be one undoable edit",
    );
    expect(
      tester.binding.hasScheduledFrame,
      isFalse,
      reason: "the edge scroll should leave no ticker running",
    );
  });

  group("several clips", () {
    StudioRows held() => StudioStore.read(talk.db, (store) => store.rows);

    /// The studio with only sounds at 1.2, 1.7 and 2.4 seconds.
    Future<(StudioController, List<PlacedClip>)> open(
      WidgetTester tester,
    ) async {
      final studio = await _open(tester, talk);
      if (studio.snapping) studio.toggleSnap();
      studio
        ..select(const SelectedClip("tick"))
        ..removePlacement();
      for (final at in [1200, 1700, 2400]) {
        studio.insert(talk.tick, ClipTrack.sound, at.ms);
      }
      studio.select(null);
      await tester.pumpAndSettle();
      return (
        studio,
        [
          for (final p in studio.timeline.clips)
            if (p.clip.track == ClipTrack.sound) p,
        ]..sort((a, b) => a.start.compareTo(b.start)),
      );
    }

    Finder block(PlacedClip placed) =>
        find.byKey(ValueKey("clip:${placed.clip.id}:${placed.key}"));

    List<Duration> starts(StudioController studio, List<PlacedClip> of) => [
      for (final p in of)
        studio.timeline.clips
            .firstWhere((now) => now.clip.id == p.clip.id)
            .start,
    ];

    Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    Future<void> shiftTap(WidgetTester tester, PlacedClip placed) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.tap(block(placed), kind: PointerDeviceKind.mouse);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
    }

    testWidgets("Shift and a click adds a clip and lets go of it", (
      tester,
    ) async {
      final (studio, sounds) = await open(tester);
      await tester.tap(block(sounds[0]), kind: PointerDeviceKind.mouse);
      await shiftTap(tester, sounds[1]);
      await shiftTap(tester, sounds[2]);
      expect(
        studio.placements.map((p) => p.clip.id),
        sounds.map((p) => p.clip.id),
        reason: "every clicked sound is selected",
      );
      expect(find.text("3 sounds"), findsOne, reason: "the panel counts them");

      await shiftTap(tester, sounds[0]);
      await shiftTap(tester, sounds[1]);
      expect(
        studio.selected,
        SelectedClip(sounds[2].clip.id),
        reason: "the one that is left is selected as any other",
      );
    });

    testWidgets("a drag of one moves them all as one edit", (tester) async {
      final (studio, sounds) = await open(tester);
      studio.selectPlacements(sounds.take(2));
      await tester.pumpAndSettle();
      final hand = await tester.startGesture(
        tester.getCenter(block(sounds[1])),
        kind: PointerDeviceKind.mouse,
      );
      await hand.moveBy(const Offset(20, 0));
      await hand.moveBy(const Offset(20, 0));
      await tester.pump();
      await hand.up();
      await tester.pumpAndSettle();
      expect(starts(studio, sounds), [
        1700.ms,
        2200.ms,
        2400.ms,
      ], reason: "40 pixels are half a second, for the selected ones only");
      expect(
        studio.placements,
        hasLength(2),
        reason: "they stay selected after the drag",
      );

      await press(tester, LogicalKeyboardKey.period);
      expect(starts(studio, sounds), [
        1710.ms,
        2210.ms,
        2400.ms,
      ], reason: "period nudges them together");
      await press(tester, LogicalKeyboardKey.keyZ);
      await press(tester, LogicalKeyboardKey.keyZ);
      expect(starts(studio, sounds), [
        1200.ms,
        1700.ms,
        2400.ms,
      ], reason: "one undo takes the whole drag back");
    });

    testWidgets("they keep their distance at the start of the talk", (
      tester,
    ) async {
      final (studio, sounds) = await open(tester);
      studio
        ..previewAll(studio.movedTogether(sounds, -(5.seconds)))
        ..commitPreview();
      await tester.pumpAndSettle();
      expect(starts(studio, sounds), [
        Duration.zero,
        500.ms,
        1200.ms,
      ], reason: "the first one stops them all at zero");
    });

    testWidgets("a clip that follows another of them moves once", (
      tester,
    ) async {
      final (studio, sounds) = await open(tester);
      studio
        ..selectPlacement(sounds[1])
        ..attach(
          studio
              .targets(sounds[1].clip)
              .firstWhere(
                (target) =>
                    target.key == StudioClip.attachedTo(sounds[0].clip.id),
              ),
        );
      await tester.pumpAndSettle();
      studio.selectPlacements([
        for (final p in studio.timeline.clips)
          if (sounds.any((sound) => sound.clip.id == p.clip.id)) p,
      ]);
      expect(studio.placements, hasLength(3), reason: "all three are chosen");
      studio.nudge(10);
      await tester.pumpAndSettle();
      expect(starts(studio, sounds), [
        1300.ms,
        1800.ms,
        2500.ms,
      ], reason: "the follower should not move twice as far");
    });

    testWidgets("Shift and a drag over empty tracks draws a box", (
      tester,
    ) async {
      final (studio, sounds) = await open(tester);
      final first = tester.getRect(block(sounds[0]));
      final second = tester.getRect(block(sounds[1]));
      final from = Offset(first.left - 6, first.top + 6);
      final hand = TestPointer(9, PointerDeviceKind.mouse);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendEventToBinding(hand.down(from));
      await tester.sendEventToBinding(hand.move(from + const Offset(20, 4)));
      await tester.sendEventToBinding(
        hand.move(Offset(second.left + 4, first.top + 20)),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey("studio_box")),
        findsOne,
        reason: "the box shows what it takes",
      );
      await tester.sendEventToBinding(hand.up());
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(studio.placements.map((p) => p.clip.id), [
        sounds[0].clip.id,
        sounds[1].clip.id,
      ], reason: "the box takes the sounds it touches");
      expect(
        find.byKey(const ValueKey("studio_box")),
        findsNothing,
        reason: "the box goes with the drag",
      );
    });

    testWidgets("Control and A takes the sounds of the marked range", (
      tester,
    ) async {
      final (studio, sounds) = await open(tester);
      studio.selectRange(1100.ms, 2.seconds);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(studio.placements.map((p) => p.clip.id), [
        sounds[0].clip.id,
        sounds[1].clip.id,
      ], reason: "only what starts in the range is taken");

      await press(tester, LogicalKeyboardKey.backspace);
      expect(
        held().layer.clips.map((clip) => clip.id),
        allOf(contains(sounds[2].clip.id), hasLength(2)),
        reason: "Backspace removes the two and nothing else",
      );
      await press(tester, LogicalKeyboardKey.keyZ);
      expect(
        held().layer.clips,
        hasLength(4),
        reason: "one undo brings both back",
      );
    });

    testWidgets("one remark leaves a note on each of them", (tester) async {
      final (studio, sounds) = await open(tester);
      Future<void> write(String text) async {
        await press(tester, LogicalKeyboardKey.keyM);
        await tester.enterText(find.byKey(const ValueKey("note_text")), text);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
      }

      studio.selectPlacement(sounds[2]);
      await write("longer");
      studio.selectPlacements(sounds.take(2));
      await write("too harsh");
      expect(
        [for (final note in held().notes) (note.id, note.clip, note.text)],
        [
          ("1", sounds[2].clip.id, "longer"),
          ("2", sounds[0].clip.id, "too harsh"),
          ("3", sounds[1].clip.id, "too harsh"),
        ],
        reason: "each sound has a note of its own with the same words",
      );

      await press(tester, LogicalKeyboardKey.keyM);
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey("note_text")))
            .controller!
            .text,
        "too harsh",
        reason: "the words they share can be written on",
      );
      await press(tester, LogicalKeyboardKey.escape);

      studio.selectPlacements(sounds);
      await write("and softer");
      expect(
        [for (final note in held().notes) note.text],
        [
          "longer\nand softer",
          "too harsh\nand softer",
          "too harsh\nand softer",
        ],
        reason: "words that differ are kept, with the new ones after them",
      );
      await press(tester, LogicalKeyboardKey.keyZ);
      expect(
        [for (final note in held().notes) note.text],
        ["longer", "too harsh", "too harsh"],
        reason: "one undo takes the remark off all of them",
      );
    });

    testWidgets("they are muted together", (tester) async {
      final (studio, sounds) = await open(tester);
      studio.selectPlacements(sounds);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey("clips_mute")));
      await tester.pumpAndSettle();
      expect(
        studio.placements.every((p) => p.clip.muted),
        isTrue,
        reason: "the button mutes every one",
      );
      expect(find.text("Unmute"), findsOne, reason: "and then lets them back");
    });
  });

  group("notes", () {
    Future<void> press(
      WidgetTester tester,
      LogicalKeyboardKey key, {
      bool shift = false,
    }) async {
      if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(key);
      if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      await tester.pump(300.ms);
    }

    Future<void> write(WidgetTester tester, String text) async {
      await press(tester, LogicalKeyboardKey.keyM);
      await tester.enterText(find.byKey(const ValueKey("note_text")), text);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.pump(300.ms);
    }

    StudioRows held() => StudioStore.read(talk.db, (store) => store.rows);

    /// Another process answers the note [id] with the library's whooshes.
    void answer(String id) {
      StudioStore.open(talk.db)
        ..update(
          (held) => held.rows.offering(
            held.rows.note(id)!,
            talk.whooshes,
            library: StudioStore.read(
              talk.libraryFile,
              (store) => store.library,
              schema: StudioSchema.library,
            ),
            audio: (sound) => "${talk.folder}/sounds/${sound.file}",
            reply: "Softer",
          ),
          folder: talk.folder,
        )
        ..close();
      talk.follow();
    }

    for (final (how, end, isKept)
        in <(String, Future<void> Function(WidgetTester), bool)>[
          (
            "Enter",
            (tester) =>
                tester.testTextInput.receiveAction(TextInputAction.done),
            true,
          ),
          (
            "a second Enter",
            (tester) async {
              await tester.testTextInput.receiveAction(TextInputAction.done);
              await tester.testTextInput.receiveAction(TextInputAction.done);
            },
            true,
          ),
          (
            "its button",
            (tester) => tester.tap(find.byKey(const ValueKey("note_save"))),
            true,
          ),
          (
            "a click beside it",
            (tester) => tester.tapAt(const Offset(5, 5)),
            true,
          ),
          (
            "Escape",
            (tester) => tester.sendKeyEvent(LogicalKeyboardKey.escape),
            false,
          ),
          ("Studio that closes", (_) async {}, true),
        ]) {
      for (final wait in [Duration.zero, 40.ms, 300.ms]) {
        testWidgets("a note ended by $how is ${isKept ? "saved once" : "gone"} "
            "when Studio closes ${wait.inMilliseconds} ms later", (
          tester,
        ) async {
          final studio = await _open(tester, talk);
          await press(tester, LogicalKeyboardKey.keyM);
          await tester.enterText(
            find.byKey(const ValueKey("note_text")),
            "a pop when it lands",
          );
          await end(tester);
          await tester.pump();
          await tester.pump(wait);
          expect(await studio.settle(), isTrue, reason: "All of it is known");
          expect(
            find.byType(StudioScreen),
            findsOneWidget,
            reason: "Only the note should go away",
          );
          await studio.close();
          await tester.pumpAndSettle();
          expect(
            [for (final note in held().notes) note.text],
            [if (isKept) "a pop when it lands"],
            reason: "It should end once, as the presenter ended it",
          );
        });
      }
    }

    testWidgets("words that are typed on a note stay with it when another one "
        "is shown", (tester) async {
      final studio = await _open(tester, talk);
      await write(tester, "softer");
      studio.seek(studio.playhead + 2.seconds, sound: false);
      await tester.pumpAndSettle();
      await write(tester, "later");
      studio.goToNote("1");
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey("note_words:1")),
        "much softer",
      );
      await tester.pump();
      studio.goToNote("2");
      await tester.pumpAndSettle();
      expect(
        {for (final note in held().notes) note.id: note.text},
        {"1": "much softer", "2": "later"},
        reason: "Nobody wrote on the second one",
      );
    });

    testWidgets("a note that is written when the studio closes is saved", (
      tester,
    ) async {
      final studio = await _open(tester, talk);
      await press(tester, LogicalKeyboardKey.keyM);
      await tester.enterText(
        find.byKey(const ValueKey("note_text")),
        "a pop when it lands",
      );
      await studio.close();
      await tester.pumpAndSettle();
      expect(
        [for (final note in held().notes) note.text],
        ["a pop when it lands"],
        reason: "Nobody gave it up",
      );
    });

    testWidgets("the words of a note that are changed when the studio closes "
        "are saved", (tester) async {
      final studio = await _open(tester, talk);
      await write(tester, "softer");
      studio.goToNote("1");
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey("note_words:1")),
        "much softer",
      );
      await tester.pump();
      await studio.close();
      await tester.pumpAndSettle();
      expect(
        [for (final note in held().notes) note.text],
        ["much softer"],
        reason: "Nobody gave them up",
      );
    });

    testWidgets("M while playing notes the moment and plays on", (
      tester,
    ) async {
      final studio = await _open(tester, talk);
      studio.seek(300.ms, sound: false);
      await press(tester, LogicalKeyboardKey.space);
      expect(studio.playing, isTrue, reason: "the talk should play");

      await press(tester, LogicalKeyboardKey.keyM);
      final at = studio.playhead;
      expect(studio.playing, isFalse, reason: "the talk waits for the note");
      await tester.enterText(
        find.byKey(const ValueKey("note_text")),
        "a pop when it lands",
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      expect(studio.playing, isTrue, reason: "it plays on once saved");
      await press(tester, LogicalKeyboardKey.space);
      final note = held().notes.single;
      expect(note.text, "a pop when it lands", reason: "the words are kept");
      expect(note.clip, isNull, reason: "nothing was selected");
      expect(
        studio.notes.single.start,
        at.inMilliseconds.ms,
        reason: "the note is where the playhead was",
      );
      expect(
        find.byKey(const ValueKey("note:1")),
        findsOne,
        reason: "the timeline shows the note",
      );
    });

    testWidgets("Escape leaves no note", (tester) async {
      await _open(tester, talk);
      await press(tester, LogicalKeyboardKey.keyM);
      await press(tester, LogicalKeyboardKey.escape);
      expect(
        find.byKey(const ValueKey("note_composer")),
        findsNothing,
        reason: "Escape closes the box",
      );
      expect(held().notes, isEmpty, reason: "nothing should be written");
      expect(
        find.byKey(const ValueKey("track:Notes")),
        findsNothing,
        reason: "without notes there is no row for them",
      );
    });

    testWidgets("M on a selected sound asks to replace it, once", (
      tester,
    ) async {
      final studio = await _open(tester, talk);
      studio.selectPlacement(
        studio.timeline.clips.firstWhere((p) => p.clip.id == "tick"),
      );
      await tester.pump();

      await write(tester, "");
      final empty = held().notes.single;
      expect(empty.clip, "tick", reason: "the note sticks to the sound");
      expect(empty.text, isNull, reason: "no words mean just replace it");

      await write(tester, "too dry");
      expect(
        held().notes.single.text,
        "too dry",
        reason: "a second remark on a sound goes on in its note",
      );

      studio.setClip(studio.selectedClip!.copyWith(offset: 400.ms));
      await tester.pump();
      expect(
        studio.notes.single.start,
        studio.placement!.start,
        reason: "the note moves along with its sound",
      );
    });

    testWidgets("the range counts only while the playhead is in it", (
      tester,
    ) async {
      final studio = await _open(tester, talk);
      studio.selectRange(200.ms, 900.ms);
      await write(tester, "rain here");
      final region = held().notes.single;
      expect(region.length, 700.ms, reason: "the note covers the range");
      expect(studio.notes.single.start, 200.ms, reason: "from its start");

      studio.seek(1200.ms, sound: false);
      await write(tester, "and here");
      final moment = held().notes.last;
      expect(moment.length, isNull, reason: "the playhead left the range");
      expect(
        studio.notes.last.start,
        1200.ms,
        reason: "the note is at the playhead",
      );
      expect(studio.range, (
        start: 200.ms,
        end: 900.ms,
      ), reason: "the range stays marked");
    });

    testWidgets("the last thing pointed at is what the note is about", (
      tester,
    ) async {
      final studio = await _open(tester, talk);
      final tick = studio.timeline.clips.firstWhere(
        (placed) => placed.clip.id == "tick",
      );
      studio
        ..selectRange(Duration.zero, 1.seconds)
        ..selectPlacement(tick);
      expect(
        (studio.noteSpot.sounds.singleOrNull, studio.noteSpot.range),
        (tick, null),
        reason: "a sound chosen outside the range goes before the range",
      );
      studio.turnToRange();
      expect(
        (studio.noteSpot.sounds.singleOrNull, studio.noteSpot.range),
        (null, (start: Duration.zero, end: 1.seconds)),
        reason: "a range marked away from the sound lets go of the sound",
      );
    });

    testWidgets("the box hangs from its spot and keeps words on a click away", (
      tester,
    ) async {
      final studio = await _open(tester, talk);
      studio.seek(1.seconds, sound: false);
      await press(tester, LogicalKeyboardKey.keyM);
      final box = tester.getRect(find.byKey(const ValueKey("note_composer")));
      final ruler = tester.getRect(find.byKey(const ValueKey("studio_ruler")));
      expect(
        box.bottom,
        lessThanOrEqualTo(ruler.top),
        reason: "the tracks stay in sight below it",
      );
      expect(
        box.left,
        lessThan(ruler.left + 80),
        reason: "it is over the moment it is about, a second in",
      );

      await tester.enterText(find.byKey(const ValueKey("note_text")), "a pop");
      await tester.tapAt(const Offset(790, 20));
      await tester.pump();
      await tester.pump(300.ms);
      expect(
        held().notes.single.text,
        "a pop",
        reason: "a click away should not lose what was written",
      );
    });

    void writeElsewhere(RowEdit edit) => StudioStore.open(talk.db)
      ..apply(StudioChange([edit]))
      ..close();

    testWidgets("a note never takes the place of one of another window", (
      tester,
    ) async {
      final studio = await _open(tester, talk);
      final theirs = StudioNote(id: "1", key: "Launch/intro", text: "theirs");
      writeElsewhere(RowEdit(StudioTable.notes, ["1"], theirs.toRow()));

      unawaited(studio.leaveNote(studio.noteSpot, "mine"));
      await tester.pump();

      expect(
        {for (final note in held().notes) note.id: note.text},
        {"1": "theirs", "2": "mine"},
        reason: "both windows left a note",
      );
      expect(
        studio.toast,
        "Note 2 saved",
        reason: "the number said should be the one the note got",
      );
    });

    testWidgets("words for a note keep what another window wrote in it", (
      tester,
    ) async {
      final studio = await _open(tester, talk);
      unawaited(studio.leaveNote(studio.noteSpot, "too loud"));
      await tester.pump();
      final note = studio.notes.single.note;
      writeElsewhere(
        RowEdit.noteChange(note, note.copyWith(text: () => "too long")),
      );

      unawaited(studio.setNoteText(note, "too late"));
      await tester.pump();

      expect(
        held().notes.single.text,
        "too long\ntoo late",
        reason: "neither remark should be lost",
      );

      writeElsewhere(RowEdit(StudioTable.notes, [note.id], null));
      unawaited(studio.setNoteText(note, "still too late"));
      await tester.pump();
      expect(
        [for (final note in held().notes) note.text],
        ["still too late"],
        reason: "words for a note that is gone become a note of their own",
      );
    });

    testWidgets("an edit of a sound someone else removed keeps both", (
      tester,
    ) async {
      final studio = await _open(tester, talk);
      writeElsewhere(RowEdit.clip("tick", null));

      studio
        ..select(const SelectedClip("tick"))
        ..setClip(studio.selectedClip!.copyWith(gain: -6));
      await tester.pump();

      expect(
        studio.layer.clips.singleWhere((clip) => clip.id == "tick").gain,
        -6,
        reason: "The sound should be there as it was made",
      );
      expect(
        (studio.toast, studio.conflicts.single.versions.last),
        ("1 new choice to make", null),
        reason: "Without it should be there to choose",
      );
    });

    testWidgets("the mouse on a note shows all it says", (tester) async {
      final studio = await _open(tester, talk);
      unawaited(
        studio.leaveNote(studio.noteSpot, "first remark\nand a second one"),
      );
      await tester.pump();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(
        tester.getTopLeft(find.byKey(const ValueKey("note:1"))) +
            const Offset(10, 8),
      );
      await tester.pump();
      await tester.pump(400.ms);
      expect(
        find.text("first remark\nand a second one"),
        findsOne,
        reason: "the card holds every line of the note",
      );
    });

    /// Drags with the mouse from [from] by [dx], past every snap.
    Future<void> drag(WidgetTester tester, Offset from, double dx) async {
      final hand = await tester.startGesture(
        from,
        kind: PointerDeviceKind.mouse,
      );
      await hand.moveBy(Offset(dx / 2, 0));
      await hand.moveBy(Offset(dx / 2, 0));
      await tester.pump();
      await hand.up();
      await tester.pump();
      await tester.pump();
    }

    testWidgets("a note drags along the talk and by its edges", (tester) async {
      final studio = await _open(tester, talk);
      if (studio.snapping) studio.toggleSnap();
      studio.selectRange(200.ms, 1200.ms);
      await write(tester, "rain here");
      studio.clearRange();
      final note = find.byKey(const ValueKey("note:1"));

      await drag(tester, tester.getCenter(note), 80);
      expect(
        (studio.notes.single.start, studio.notes.single.end),
        (1200.ms, 2200.ms),
        reason: "80 pixels are a second and it stays as long",
      );
      expect(
        held().notes.single.length,
        1.seconds,
        reason: "the move is kept in the file",
      );

      await drag(
        tester,
        tester.getCenter(
          find.descendant(
            of: note,
            matching: find.byKey(const ValueKey("grip:out_ms")),
          ),
        ),
        40,
      );
      expect(
        (studio.notes.single.start, studio.notes.single.end),
        (1200.ms, 2700.ms),
        reason: "the right edge only changes the end",
      );
      await drag(
        tester,
        tester.getCenter(
          find.descendant(
            of: note,
            matching: find.byKey(const ValueKey("grip:in_ms")),
          ),
        ),
        -40,
      );
      expect(
        (studio.notes.single.start, studio.notes.single.end),
        (700.ms, 2700.ms),
        reason: "the left edge only changes the start",
      );

      await press(tester, LogicalKeyboardKey.period);
      expect(
        studio.notes.single.start,
        710.ms,
        reason: "period nudges a note as it does a clip",
      );
      await press(tester, LogicalKeyboardKey.keyZ);
      await press(tester, LogicalKeyboardKey.keyZ);
      expect(
        studio.notes.single.start,
        1200.ms,
        reason: "undo takes back one drag at a time",
      );
      await press(tester, LogicalKeyboardKey.backspace);
      expect(held().notes, isEmpty, reason: "Backspace removes the note");
    });

    testWidgets("a note on a moment gets a length and loses it again", (
      tester,
    ) async {
      final studio = await _open(tester, talk);
      if (studio.snapping) studio.toggleSnap();
      unawaited(
        studio.leaveNote((at: 300.ms, range: null, sounds: const []), "a pop"),
      );
      await tester.pump();
      final placed = studio.notes.single;
      studio
        ..preview(
          studio.noteSpanEdit(
            placed,
            start: placed.start,
            end: 900.ms,
            least: 50.ms,
          ),
        )
        ..commitPreview();
      await tester.pump();
      expect(held().notes.single.length, 600.ms, reason: "it covers a part");
      studio
        ..preview(
          studio.noteSpanEdit(
            studio.notes.single,
            start: placed.start,
            end: 320.ms,
            least: 50.ms,
          ),
        )
        ..commitPreview();
      await tester.pump();
      expect(
        held().notes.single.length,
        isNull,
        reason: "dragged all but shut it is about one moment again",
      );
    });

    testWidgets("a note leaves its sound only with words to say", (
      tester,
    ) async {
      final studio = await _open(tester, talk);
      studio.selectPlacement(
        studio.timeline.clips.firstWhere((p) => p.clip.id == "tick"),
      );
      await write(tester, "");
      RowEdit moved() => studio.moveNoteEdit(studio.notes.single, 300.ms);
      studio
        ..preview(moved())
        ..commitPreview();
      await tester.pump();
      expect(
        held().notes.single.clip,
        "tick",
        reason: "asking to replace nothing would say nothing",
      );

      unawaited(studio.setNoteText(studio.notes.single.note, "a pop"));
      await tester.pump();
      studio
        ..preview(moved())
        ..commitPreview();
      await tester.pump();
      expect(
        (held().notes.single.clip, studio.notes.single.start),
        (null, 300.ms),
        reason: "with words it can ask for a sound somewhere else",
      );
    });

    testWidgets("every row keeps its name once notes come in", (tester) async {
      await _open(tester, talk);
      await write(tester, "a pop");
      final named = [
        for (final name in ["Notes", "Stages", "Beats", "Voice"])
          tester.getTopLeft(find.text(name).last).dy,
      ];
      expect(
        named,
        [...named]..sort(),
        reason: "the names should be there, in the order of the rows",
      );
    });

    testWidgets("right drag marks a range and right click still opens a menu", (
      tester,
    ) async {
      final studio = await _open(tester, talk);
      final track = tester.getRect(find.byKey(const ValueKey("track:Voice")));
      final from = track.centerLeft + const Offset(16, 0);
      final drag = await tester.startGesture(
        from,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryButton,
      );
      await drag.moveBy(const Offset(20, 0));
      await drag.moveBy(const Offset(60, 0));
      await tester.pump();
      expect(
        studio.shown!.stage.start + studio.shown!.within,
        1200.ms,
        reason: "the slide shows the side that is dragged",
      );
      expect(
        studio.playhead,
        Duration.zero,
        reason: "the playhead stays where it was during the drag",
      );
      await drag.up();
      await tester.pump();
      expect(studio.range, (
        start: 200.ms,
        end: 1200.ms,
      ), reason: "80 pixels a second from 16 to 96 pixels");
      expect(
        (studio.playhead, studio.shown!.within),
        (Duration.zero, Duration.zero),
        reason: "letting go shows the playhead again, where it was",
      );
      expect(
        studio.noteSpot.range,
        studio.range,
        reason: "a note right after the drag is about what was marked",
      );
      studio.seek(1300.ms, sound: false);
      expect(
        studio.noteSpot.range,
        isNull,
        reason: "once the playhead moves elsewhere it is about that moment",
      );

      await tester.tapAt(
        tester.getCenter(find.byKey(const ValueKey("clip:tick:$_drift"))),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryButton,
      );
      await tester.pumpAndSettle();
      expect(
        find.text("Remove clip"),
        findsOne,
        reason: "a right click without a drag is for the menu",
      );
      expect(
        studio.range,
        isNotNull,
        reason: "opening the menu leaves the range",
      );
    });

    testWidgets("an answer is heard, swapped, and kept", (tester) async {
      talk.delete();
      talk = _Talk(library: true);
      tester.view.physicalSize = const Size(1440, 900) * 3;
      addTearDown(tester.view.reset);
      final studio = await _open(tester, talk);
      studio.selectPlacement(
        studio.timeline.clips.firstWhere((p) => p.clip.id == "tick"),
      );
      await write(tester, "softer");
      studio.select(null);

      answer("1");
      await tester.pump();
      expect(
        studio.toast,
        "Note 1 has an answer to check",
        reason: "the presenter should hear of the answer",
      );
      await press(tester, LogicalKeyboardKey.keyM, shift: true);
      expect(
        studio.selected,
        const SelectedNote("1"),
        reason: "Shift M goes to the answer",
      );
      expect(studio.trying, isTrue, reason: "it plays with the slide");
      expect(find.text("Softer"), findsOne, reason: "the reply is shown");
      expect(
        studio.chosenFor(studio.selectedNote!),
        talk.whooshes.first,
        reason: "the best sound is in place already",
      );

      await tester.tap(
        find.byKey(ValueKey("note_choice:${talk.whooshes.last.name}")),
      );
      await tester.pump();
      await tester.pump();
      expect(
        studio.placement ?? studio.selectedNote!.sound!.sound,
        talk.whooshes.last,
        reason: "the runner up takes its place",
      );
      expect(studio.trying, isTrue, reason: "it plays right away");

      await tester.tap(find.byKey(const ValueKey("note_before")));
      await tester.pump();
      await tester.pump();
      expect(
        studio.selectedNote!.sound!.sound.name,
        "tick",
        reason: "the sound from before can be heard again",
      );

      await tester.tap(
        find.byKey(ValueKey("note_choice:${talk.whooshes.first.name}")),
      );
      await tester.pump();
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey("note_keep")));
      await tester.pump();
      expect(held().notes, isEmpty, reason: "a kept answer needs no note");
      expect(
        held().layer.clips.firstWhere((clip) => clip.id == "tick").played,
        talk.whooshes.first,
        reason: "the sound that was chosen stays",
      );

      await press(tester, LogicalKeyboardKey.keyZ);
      await tester.pump();
      expect(held().notes, hasLength(1), reason: "undo brings the note back");
      studio.stopPreview();
      await tester.pump(5.seconds);
    });

    testWidgets("an answer is sent back with what is wrong", (tester) async {
      talk.delete();
      talk = _Talk(library: true);
      tester.view.physicalSize = const Size(1440, 900) * 3;
      addTearDown(tester.view.reset);
      final studio = await _open(tester, talk);
      studio.selectPlacement(
        studio.timeline.clips.firstWhere((p) => p.clip.id == "tick"),
      );
      await write(tester, "softer");
      answer("1");
      await tester.pump();
      studio.goToNote("1");
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey("note_back")));
      await tester.pump(300.ms);
      await tester.enterText(
        find.byKey(const ValueKey("note_text")),
        "still too loud",
      );
      await tester.tap(find.byKey(const ValueKey("note_save")));
      await tester.pump();
      await tester.pump(300.ms);

      final note = held().notes.single;
      expect(note.state, NoteState.open, reason: "it waits for an answer");
      expect(
        note.text,
        "softer\nstill too loud",
        reason: "the new remark comes after the first",
      );
      expect(note.sounds, hasLength(2), reason: "what was offered is known");
      await tester.pump(5.seconds);
    });
  });
}
