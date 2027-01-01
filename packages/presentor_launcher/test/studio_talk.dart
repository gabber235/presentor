import "dart:async";
import "dart:io";
import "dart:math";

import "package:flutter/foundation.dart";
import "package:flutter/gestures.dart" show PointerScrollEvent;
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/presentor_launcher.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_screen.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio_live_io.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_studio/testing.dart";

import "studio_fakes.dart";

final launchHeight = Signal.constant(0.0, debugLabel: "height");

class LaunchSlide extends Slide {
  const LaunchSlide();

  @override
  String get id => "Launch";

  @override
  Widget build(BuildContext context) => const Center(child: Text("launch"));

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("intro", (ref) sync* {
      yield ref.beat("rise", 1.seconds, (time) => launchHeight(1.0, time));
    });
    yield ref.stage("orbit", (ref) sync* {
      yield ref.beat("drift", 500.ms, (time) => launchHeight(2.0, time));
    });
  }
}

const orbitStage = "Launch/orbit";
const driftBeat = "$orbitStage/drift";

const launchDeck = Deck(
  title: "Launch",
  slides: [LaunchSlide()],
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
          yield ref.beat(
            "part$part",
            2.minutes,
            (time) => launchHeight(1, time),
          );
        }
      });
    }
  }
}

const longDeck = Deck(
  title: "Long",
  slides: [_LongSlide()],
  designSize: Size(320, 180),
);

/// A recorder that writes a short tone as its take when stopped, after a
/// pause as the system's recorder takes, and lets go of its take when it is
/// disposed. A start waits for [starting] when it is set, and fails with
/// [failure] when that is set.
class ToneRecorder implements StudioRecorder {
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

/// A talk folder with a studio file holding a voice on the intro and a
/// tick on the drift, owned as the launcher owns it ([StudioFiles]) on
/// this isolate and followed by hand: [follow] reads the file again, as
/// the owner does every frame after another process wrote it.
class ScreenTalk {
  ScreenTalk({bool library = false})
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
              key: driftBeat,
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
  final voice = madeUpSound("voice", 1500.ms);
  final tick = madeUpSound("tick", 200.ms);
  final audio = RecordingStudioAudio();
  late final recorder = ToneRecorder();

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
      file: held = HeldStudioFile(writer),
      audio: audio,
      recorder: recorder,
    );
  }

  /// The file of the last session, whose results can be held back.
  HeldStudioFile? held;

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

/// How the tests open and use Studio.
extension StudioTester on WidgetTester {
  /// Opens the Studio of [talk], as S does over [deck].
  Future<StudioController> openStudio(
    ScreenTalk talk, {
    Deck deck = launchDeck,
  }) async {
    await pumpWidget(
      TalkApp(
        deck: deck,
        themeMemory: ThemeModeMemory.none,
        studio: TalkStudio(talk.layer, openSession: talk.session),
      ),
    );
    await pump();
    await sendKeyEvent(LogicalKeyboardKey.keyS);
    await pump();
    final screen = widget<StudioScreen>(find.byType(StudioScreen));
    return screen.controller;
  }

  /// Scrolls the wheel by [delta] over the timeline's voice track, or at [at].
  Future<void> wheel(Offset delta, {Offset? at}) async {
    await sendEventToBinding(
      PointerScrollEvent(
        position: at ?? getCenter(find.byKey(const ValueKey("track:Voice"))),
        scrollDelta: delta,
      ),
    );
    await pump();
  }
}

/// The talk's own sound a clip plays.
extension PlayedSound on StudioClip {
  StudioSound get played => switch (sound) {
    TalkSound(:final sound) => sound,
    final other => throw StateError("$id plays no sound of the talk: $other"),
  };
}

/// The box to type in of the field called [label].
Finder typedIn(String label) => find.descendant(
  of: find.byWidgetPredicate(
    (widget) => widget is KnobEntry<String> && widget.edit.label == label,
    description: "the field $label",
  ),
  matching: find.byType(TextField),
);

/// The block of the clip [id] on the timeline.
Finder clipBlock(String id) => find.byWidgetPredicate(
  (w) =>
      w.key is ValueKey<String> &&
      (w.key! as ValueKey<String>).value.startsWith("clip:$id:"),
);
