import "dart:convert";
import "dart:io";
import "dart:math";

import "package:crypto/crypto.dart";
import "package:flutter/foundation.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/presentor_launcher.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_screen.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio/studio_session_io.dart";
import "package:presentor_launcher/src/studio/studio_session_none.dart" as none;
import "package:presentor_studio/presentor_studio.dart";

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

/// Audio that plays nothing and remembers what it was asked to play.
class _Audio implements StudioAudio {
  final played = <List<ClipPlay>>[];
  int stops = 0;

  @override
  Future<void> play(List<ClipPlay> plays) async => played.add(plays);

  @override
  Future<void> stop() async => stops++;

  @override
  Future<List<double>?> peaks(StudioSound sound, int count) async =>
      List.filled(count, 0.5);

  @override
  Future<void> dispose() async {}
}

/// A recorder that writes a short tone as its take when stopped.
class _Recorder implements StudioRecorder {
  String? recording;

  @override
  Future<bool> start(String path) async {
    recording = path;
    return true;
  }

  @override
  Future<String?> stop() async {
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
  Future<void> dispose() async {}
}

/// A sound named [name] that lasts [length], with a made up hash.
StudioSound _sound(String name, Duration length) => StudioSound(
  hash: sha256.convert(utf8.encode(name)).toString(),
  name: name,
  format: "wav",
  length: length,
);

/// A talk folder with a studio file holding a voice on the intro and a
/// tick on the drift, followed by hand: [follow] reads the file again, as
/// the launcher's follower does after another process wrote it.
class _Talk {
  _Talk() : folder = Directory.systemTemp.createTempSync("studio_ui").path {
    StudioStore.create(db)
      ..putClips(
        [
          StudioClip(track: ClipTrack.voice, key: "Launch/intro", sound: voice),
          StudioClip(
            id: "tick",
            track: ClipTrack.sound,
            key: _drift,
            sound: tick,
            offset: 100.ms,
          ),
        ],
        sounds: [voice, tick],
      )
      ..close();
    follow();
  }

  final String folder;
  final voice = _sound("voice", 1500.ms);
  final tick = _sound("tick", 200.ms);
  final layer = ValueNotifier(StudioLayer.none);
  final audio = _Audio();
  late final recorder = _Recorder();

  String get db => "$folder/studio.db";

  late final session = StudioSession(
    layer: layer,
    file: StoreStudioFile(folder),
    audio: audio,
    recorder: recorder,
  );

  /// What `presentor studio show` reads of the file now.
  StudioLayer read() => StudioStore.read(db, (store) => store.layer);

  void follow() => layer.value = read();

  void delete() => Directory(folder).deleteSync(recursive: true);
}

Future<StudioController> _open(WidgetTester tester, _Talk talk) async {
  await tester.pumpWidget(
    LauncherApp(
      talks: const [_deck],
      startWith: _deck,
      themeMemory: ThemeModeMemory.none,
      studios: {_deck: talk.session},
      studio: {_deck: talk.layer},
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

void main() {
  late _Talk talk;

  setUp(() => talk = _Talk());
  tearDown(() => talk.delete());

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
      const LauncherApp(
        talks: [_deck],
        startWith: _deck,
        themeMemory: ThemeModeMemory.none,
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
      none.openStudioSession(talk.folder, talk.layer),
      isNull,
      reason: "the web never opens a session that writes",
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final phone = openStudioSession(talk.folder, talk.layer);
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
          ..addCueListener(
            (key, kind, at) => cues.add((key: key, kind: kind, at: at)),
          );
    await tester.pump();
    final frame = Duration(microseconds: 1000000 ~/ 60);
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
    await tester.drag(
      find.byKey(const ValueKey("inspector_gain")),
      const Offset(-60, 0),
    );
    await tester.pump();

    final voice = talk.read().clips.firstWhere(
      (clip) => clip.track == ClipTrack.voice,
    );
    expect(voice.cutIn, 200.ms, reason: "the cut in should be written");
    expect(voice.cutOut, 1200.ms, reason: "the cut out should be written");
    expect(voice.gain, lessThan(0), reason: "the gain slider should lower it");
    expect(
      (studio.timeline.stageOf(0, 0)!.length - 1000.ms).abs(),
      lessThan(17.ms),
      reason: "the cut voice holds its stage for what it plays, to a frame",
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
      ..write({StudioSetting.hold.on("Launch/orbit"): 4.seconds})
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
    final file = File("${talk.folder}/${voice.single.sound.file}");
    expect(
      file.existsSync(),
      isTrue,
      reason: "the take is copied into the talk's audio folder",
    );
    expect(
      voice.single.sound.hash,
      file.sha256Hex,
      reason: "the take's sound is named by its content",
    );
    expect(
      voice.single.sound.length,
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

  testWidgets("the studio chrome uses the launcher look", (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _open(tester, talk);

    final background = tester.widget<ColoredBox>(
      find.byKey(const ValueKey("studio")),
    );
    expect(
      background.color,
      ChromeColors.navy,
      reason: "the studio sits on the chrome's navy",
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
}
