import "dart:io";
import "dart:math";

import "package:flutter/foundation.dart";
import "package:flutter/widgets.dart";
import "package:flutter_test/flutter_test.dart";
import "package:path/path.dart" as p;
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/recording_output.dart";
import "package:presentor_launcher/src/standalone/bundled_studios.dart";
import "package:presentor_launcher/src/studio/live_sound_player.dart";
import "package:presentor_launcher/standalone.dart";
import "package:presentor_studio/presentor_studio.dart";

final _height = Signal.constant(0.0, debugLabel: "height");

class _Talk extends Slide {
  const _Talk();

  @override
  String get id => "Talk";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("one", (ref) sync* {
      yield ref.beat(
        "move",
        400.ms,
        (time) => _height(1, time),
        sounds: const [SoundKind("whoosh")],
      );
    });
  }
}

class _Chime extends _Talk {
  const _Chime();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("first", (ref) sync* {
      yield cue(const SoundTrack("first"));
    });
    yield ref.stage("second", (ref) sync* {
      yield [
        wait(120.ms),
        cue(const SoundTrack("second", pitchSpread: 24)),
      ].sequence();
    });
  }
}

class _Cheer extends _Talk {
  const _Cheer();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("quiet", (ref) sync* {});
    yield ref.stage("won", (ref) sync* {
      yield cue(const SoundTrack("cheer", pitchSpread: 30));
    });
  }
}

class _Fire extends Slide {
  const _Fire();

  @override
  String get id => "Fire";

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("burn", (ref) sync* {
      yield SoundLane.ambience.set(SoundBed.loop(const SoundTrack("fire")));
      yield wait(200.ms);
      yield SoundLane.ambience.set(null);
    });
  }
}

const _deck = Deck(title: "Talk", slides: [_Talk()]);
const _fire = Deck(title: "Fire", slides: [_Fire()]);

class _Voice extends _Talk {
  const _Voice();

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("speak", (ref) sync* {
      ref.set(
        SoundLane.voice,
        SoundBed.once(const SoundTrack("voice"), secret: true),
      );
      yield wait(200.ms);
      ref.set(SoundLane.voice, null);
    });
  }
}

/// The bytes of a mono WAV of a tone of [hertz], half a second long.
Uint8List _tone(int hertz) {
  const rate = 8000;
  const frames = rate ~/ 2;
  final bytes = ByteData(44 + frames * 2);
  void tag(int at, String text) {
    for (final (index, unit) in text.codeUnits.indexed) {
      bytes.setUint8(at + index, unit);
    }
  }

  tag(0, "RIFF");
  bytes.setUint32(4, 36 + frames * 2, Endian.little);
  tag(8, "WAVEfmt ");
  bytes
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, 1, Endian.little)
    ..setUint32(24, rate, Endian.little)
    ..setUint32(28, rate * 2, Endian.little)
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little);
  tag(36, "data");
  bytes.setUint32(40, frames * 2, Endian.little);
  for (var frame = 0; frame < frames; frame++) {
    final sample = sin(2 * pi * hertz * frame / rate) * 12000;
    bytes.setInt16(44 + frame * 2, sample.round(), Endian.little);
  }
  return bytes.buffer.asUint8List();
}

class _Folder {
  _Folder() : root = Directory.systemTemp.createTempSync("standalone_sound") {
    addTearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });
    Directory(talk).createSync();
    Directory(library).createSync();
  }

  final Directory root;

  String get talk => p.join(root.path, "talk");
  String get library => p.join(root.path, "sounds");
  String get out => p.join(root.path, "out");

  /// Puts a tone called [name] in [folder], as the studio stores it.
  StudioSound sound(String name, int hertz, {required String folder}) {
    final file = File(p.join(folder, "$name.wav"))
      ..writeAsBytesSync(_tone(hertz));
    final sound = file.measuredWav(name: name);
    final kept = File(p.join(folder, sound.file))
      ..parent.createSync(recursive: true);
    file.renameSync(kept.path);
    return sound;
  }

  /// Puts a tone called [name] in the talk's folder in [format], which ffmpeg
  /// writes.
  StudioSound encoded(String name, int hertz, {required String format}) {
    final wav = File(p.join(talk, "$name.wav"))..writeAsBytesSync(_tone(hertz));
    final file = File(p.join(talk, "$name.$format"));
    final made = Process.runSync("ffmpeg", [
      ...["-nostdin", "-loglevel", "error", "-i", wav.path, file.path],
    ]);
    expect(
      made.exitCode,
      0,
      reason: "ffmpeg should make a $format file: ${made.stderr}",
    );
    wav.deleteSync();
    final sound = file.measured(name: name);
    final kept = File(p.join(talk, sound.file))
      ..parent.createSync(recursive: true);
    file.renameSync(kept.path);
    return sound;
  }

  void place(Iterable<StudioClip> clips) =>
      StudioStore.create(p.join(talk, StudioStore.file))
        ..apply(
          StudioChange([for (final clip in clips) RowEdit.clip(clip.id, clip)]),
        )
        ..close();

  void stock(SoundLibrary sounds) =>
      StudioStore.create(
          p.join(library, SoundLibrary.file),
          schema: StudioSchema.library,
        )
        ..apply(sounds.writing)
        ..close();

  GatheredSound gather(
    Deck deck, {
    List<String> named = const [],
    bool forBrowsers = false,
  }) => gatherSound(
    {"talk": deck},
    folders: {"talk": talk},
    library: library,
    out: out,
    named: {"talk": named},
    forBrowsers: forBrowsers,
  );
}

void main() {
  testWidgets("a built app plays its sound without the talks folder", (
    tester,
  ) async {
    final folder = _Folder();
    final music = folder.sound("music", 220, folder: folder.talk);
    final cue = folder.sound("cue", 330, folder: folder.talk);
    folder
      ..place([
        StudioClip(
          id: "music",
          key: "Talk/one",
          track: ClipTrack.music,
          sound: TalkSound(music),
        ),
        StudioClip(
          id: "cue",
          key: "Talk/one/move",
          track: ClipTrack.sound,
          sound: TalkSound(cue),
          fit: ClipFit.stretch,
        ),
      ])
      ..stock(
        SoundLibrary({
          for (final hertz in [440, 550])
            if (folder.sound("w$hertz", hertz, folder: folder.library)
                case final sound)
              sound.hash: sound,
        }, const {}),
      );
    final sounds = StudioStore.read(
      p.join(folder.library, SoundLibrary.file),
      (store) => store.rows.sounds,
      schema: StudioSchema.library,
    );
    StudioStore.create(
        p.join(folder.library, SoundLibrary.file),
        schema: StudioSchema.library,
      )
      ..apply(
        StudioChange([
          for (final hash in sounds.keys) RowEdit.group("whoosh", hash),
        ]),
      )
      ..close();
    final layer = StudioStore.read(
      p.join(folder.talk, StudioStore.file),
      (store) => store.layer,
    );

    expect(
      folder.gather(_deck).problems,
      isEmpty,
      reason: "every sound is there",
    );
    Directory(folder.talk).deleteSync(recursive: true);
    Directory(folder.library).deleteSync(recursive: true);

    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    final studios = await bundledStudios({
      "talk": StudioLayer.fromJson(layer.toJson()),
    }, folder: folder.out);
    final studio = studios["talk"]!;
    debugDefaultTargetPlatformOverride = null;
    expect(
      studio.openSound,
      isNotNull,
      reason: "a desktop app should play its sound",
    );
    expect(
      studio.openSession,
      isNull,
      reason: "a built app should have no studio that writes",
    );

    final output = RecordingOutput(tester.binding.clock.now);
    final setting = LiveSoundSetting()
      ..value = const LiveSoundChoice(
        on: true,
        parts: {LiveSoundPart.effects, LiveSoundPart.music},
      );
    final player = LiveSoundPlayer(
      layer: studio.live,
      library: studio.library,
      open: () => output,
      setting: setting,
    );
    final presentor = Presentor(signals: Signals(), slides: _deck.slides);
    presentor.playthrough.playAhead(() => true);
    final unfollow = player.follow(presentor);
    presentor
      ..nextStage()
      ..tick(16.ms)
      ..tick(32.ms);
    await tester.pump(200.ms);

    expect(
      {
        for (final clip in output.voices.map((voice) => voice.clip))
          clip.kind?.name ?? clip.clip.id,
      },
      {"music", "cue", "whoosh"},
      reason: "music, a placed cue and a library pick should all play",
    );
    final audio = SoundBundle.foldersOf(folder.out, "talk");
    for (final clip in output.voices.map((voice) => voice.clip)) {
      expect(
        File(audio.pathOf(clip)).existsSync(),
        isTrue,
        reason: "the app should carry what ${clip.sound.name} plays",
      );
    }
    expect(
      output.voices.map((voice) => voice.clip).any((clip) => clip.rendered),
      isTrue,
      reason: "the stretched cue should be rendered ahead",
    );
    unfollow();
    await player.dispose();
    presentor.dispose();
    setting.dispose();
  });

  test("what the player cannot read is decoded ahead", () {
    final folder = _Folder();
    final read = folder.encoded("read", 220, format: "flac");
    final decoded = [
      for (final (index, format) in ["m4a", "aiff"].indexed)
        folder.encoded(format, 330 + index * 110, format: format),
    ];
    folder.place([
      for (final sound in [read, ...decoded])
        StudioClip(
          id: sound.name,
          key: "Talk/one",
          track: ClipTrack.sound,
          sound: TalkSound(sound),
        ),
    ]);

    expect(
      folder.gather(_deck).problems,
      isEmpty,
      reason: "ffmpeg should read every one of them",
    );
    expect(
      Directory(folder.out).readSoundBundle()!.files,
      unorderedEquals([
        for (final sound in [read, ...decoded]) "talks/talk/${sound.file}",
        for (final sound in decoded)
          "talks/talk/build/studio_preview/${sound.hash}.wav",
      ]),
      reason: "a built app finds the copies where the player looks for them",
    );
    for (final sound in decoded) {
      expect(
        File(
          p.join(
            folder.out,
            "talks/talk/build/studio_preview/${sound.hash}.wav",
          ),
        ).measuredWav(name: sound.name).length,
        greaterThan(400.ms),
        reason: "the copy of ${sound.name} should hold its half second of tone",
      );
    }
  });

  testWidgets("only what plays live is taken", (tester) async {
    final folder = _Folder();
    StudioClip clip(String id, String key, int hertz, {bool muted = false}) =>
        StudioClip(
          id: id,
          key: key,
          track: ClipTrack.sound,
          sound: TalkSound(folder.sound(id, hertz, folder: folder.talk)),
          muted: muted,
        );
    final heard = clip("heard", "Talk/one", 220);
    folder.place([
      heard,
      clip("muted", "Talk/one", 330, muted: true),
      clip("film", StudioClip.fixed, 440),
      clip("lost", "Gone/stage", 550),
    ]);
    final unused = folder.sound("unused", 660, folder: folder.library);
    folder
      ..stock(
        SoundLibrary(
          {unused.hash: unused},
          {
            "never": [unused.hash],
          },
        ),
      )
      ..gather(_deck);

    expect(Directory(folder.out).readSoundBundle()!.files, [
      "talks/talk/${(heard.sound as TalkSound).sound.file}",
    ], reason: "muted, film only, unreached and unused audio should stay out");
    expect(
      File(p.join(folder.out, SoundBundle.manifest)).readAsStringSync(),
      allOf(isNot(contains(folder.root.path)), isNot(contains("unused"))),
      reason: "the bundle should tell nothing of the folder it came from",
    );
  });

  testWidgets("a missing file and a pointer in its place are problems", (
    tester,
  ) async {
    final folder = _Folder();
    final gone = folder.sound("gone", 220, folder: folder.talk);
    final pointer = folder.sound("pointer", 330, folder: folder.talk);
    folder.place([
      for (final sound in [gone, pointer])
        StudioClip(
          id: sound.name,
          key: "Talk/one",
          track: ClipTrack.sound,
          sound: TalkSound(sound),
        ),
    ]);
    File(p.join(folder.talk, gone.file)).deleteSync();
    File(
      p.join(folder.talk, pointer.file),
    ).writeAsStringSync("version https://git-lfs.github.com/spec/v1\n");

    final problems = folder.gather(_deck).problems;

    expect(
      problems,
      unorderedEquals([
        contains("is missing"),
        contains("does not hold its sound"),
      ]),
      reason: "both should be told before the app is built",
    );
    expect(
      Directory(folder.out).readSoundBundle(),
      isNull,
      reason: "a bundle with problems should not look whole",
    );
  });

  testWidgets("a bed that is gone before its stage ends is taken", (
    tester,
  ) async {
    final folder = _Folder();
    final fire = folder.sound("fire", 220, folder: folder.library);
    final cheer = folder.sound("cheer", 330, folder: folder.library);
    folder.stock(SoundLibrary({fire.hash: fire, cheer.hash: cheer}, const {}));

    expect(
      folder.gather(_fire, named: ["cheer"]).problems,
      isEmpty,
      reason: "both sounds are in the library",
    );
    expect(
      Directory(folder.out).readSoundBundle()!.files,
      unorderedEquals(["library/${fire.file}", "library/${cheer.file}"]),
      reason: "the bed and the sound the talk names should be carried",
    );
    expect(
      Directory(folder.out).readSoundBundle()!.library.sounds.keys,
      unorderedEquals([fire.hash, cheer.hash]),
      reason: "the player finds a bed by name in the library",
    );
    expect(
      folder.gather(_deck, named: ["nobody"]).problems.single,
      contains("nobody"),
      reason: "a name without a sound should stop the build",
    );
  });

  test(
    "private speech is bundled as audio even when it finishes within a stage",
    () {
      final folder = _Folder();
      final voice = folder.sound("voice", 220, folder: folder.library);
      folder.stock(SoundLibrary({voice.hash: voice}, const {}));
      final result = folder.gather(
        const Deck(title: "Voice", slides: [_Voice()]),
      );
      expect(
        result.problems,
        isEmpty,
        reason: "The private recording should be ready offline",
      );
      expect(Directory(folder.out).readSoundBundle()!.files, [
        "library/${voice.file}",
      ], reason: "Speech needs its audio file and no hidden video container");
    },
  );

  test("the build includes what the scripts cue", () {
    final folder = _Folder();
    final first = folder.sound("first", 330, folder: folder.library);
    final second = folder.sound("second", 440, folder: folder.library);
    folder.stock(
      SoundLibrary({first.hash: first, second.hash: second}, const {}),
    );
    final result = folder.gather(const Deck(title: "Talk", slides: [_Chime()]));
    expect(
      Directory(
        folder.out,
      ).readSoundBundle()!.files.where((file) => file.contains("/pitched/")),
      hasLength(4),
      reason:
          "an effect needs each pitch even when only heard once in the traversal",
    );
    expect(result.problems, isEmpty, reason: "Both recordings exist");
    expect(
      result.warnings,
      isEmpty,
      reason: "A cue needs no list beside the script it is in",
    );
    expect(
      Directory(folder.out).readSoundBundle()!.files,
      containsAll(["library/${first.file}", "library/${second.file}"]),
      reason: "Both cues should sound in the show",
    );
  });

  testWidgets("a script effect is available before its first cue", (
    tester,
  ) async {
    final folder = _Folder();
    final cheer = folder.sound("cheer", 330, folder: folder.library);
    folder.stock(SoundLibrary({cheer.hash: cheer}, const {}));
    const deck = Deck(title: "Talk", slides: [_Cheer()]);
    expect(
      folder.gather(deck).problems,
      isEmpty,
      reason: "a named script effect should bundle",
    );
    final bundle = Directory(folder.out).readSoundBundle()!;
    expect(
      bundle.files,
      contains("library/${cheer.file}"),
      reason: "the standalone app needs the effect file",
    );
    expect(
      bundle.files.where((file) => file.contains("/pitched/")).map(p.basename),
      unorderedEquals([
        for (final cents in [-30, -15, 15, 30]) "${cheer.hash}_$cents.wav",
      ]),
      reason: "a cue should have every pitch ready offline",
    );
    final setting = LiveSoundSetting()..value = const LiveSoundChoice(on: true);
    final layer = ValueNotifier(
      StudioLayer(Overrides.none, const []).withLibrary(bundle.library),
    );
    final player = LiveSoundPlayer(
      layer: layer,
      setting: setting,
      open: () => RecordingOutput(tester.binding.clock.now),
    );
    final show = Presentor(signals: Signals(), slides: deck.slides);
    show.playthrough.playAhead(() => true);
    final unfollow = player.follow(show);
    expect(player.offers.value, {
      LiveSoundPart.effects,
    }, reason: "the mixer should allow adjustment before a cue");
    unfollow();
    await player.dispose();
    show.dispose();
    setting.dispose();
    layer.dispose();
  });

  test("a web page carries small files a browser plays", () {
    final folder = _Folder();
    final music = folder.sound("music", 220, folder: folder.talk);
    folder.place([
      StudioClip(
        id: "music",
        key: "Talk/one",
        track: ClipTrack.music,
        sound: TalkSound(music),
      ),
      StudioClip(
        id: "stretched",
        key: "Talk/one/move",
        track: ClipTrack.sound,
        sound: TalkSound(music),
        fit: ClipFit.stretch,
      ),
    ]);
    expect(
      folder.gather(_deck, forBrowsers: true).problems,
      isEmpty,
      reason: "every sound is there",
    );
    final files = Directory(folder.out).readSoundBundle()!.files;
    expect(files, hasLength(2), reason: "one as it is and one stretched");
    for (final file in files) {
      expect(
        File(p.join(folder.out, file)).readAsBytesSync().take(3),
        "ID3".codeUnits,
        reason: "$file is an MP3",
      );
    }
    expect(
      files,
      contains(
        SoundBundle.forBrowsers(p.posix.join("talks", "talk", music.file)),
      ),
      reason: "the page finds it by the path a desktop app plays",
    );
  });

  test("an app without sound has no studio", () async {
    final folder = _Folder();
    expect(
      await bundledStudios(const {}, folder: folder.out),
      isEmpty,
      reason: "a run from the talks folder carries no bundle",
    );
  });
}
