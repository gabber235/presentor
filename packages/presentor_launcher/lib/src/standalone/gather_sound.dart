import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/standalone/sound_bundle.dart";
import "package:presentor_studio/presentor_studio.dart";

/// What came of [gatherSound]: the [problems] a build must not ship with,
/// and the [warnings] it may.
typedef GatheredSound = ({List<String> problems, List<String> warnings});

/// Runs [gatherSound] as `presentor build` asks in the JSON file at
/// [request]: `folders`, each talk's folder by id; `library`, the folder of
/// the sound library; `named`, by talk id, the sounds it asks for by name;
/// and `out`, the folder of the bundle. Writes the problems and warnings to the file `report` names.
void gatherSoundFor(Map<String, Deck> talks, String request) {
  final asked =
      jsonDecode(File(request).readAsStringSync()) as Map<String, Object?>;
  final (:problems, :warnings) = gatherSound(
    talks,
    folders: (asked["folders"]! as Map).cast<String, String>(),
    library: asked["library"]! as String,
    named: {
      for (final MapEntry(key: id, value: names)
          in (asked["named"] as Map? ?? const {}).entries)
        "$id": (names as List).cast<String>(),
    },
    out: asked["out"]! as String,
  );
  File(
    asked["report"]! as String,
  ).writeAsStringSync(jsonEncode({"problems": problems, "warnings": warnings}));
}

/// Gathers into [out] the [SoundBundle] of the talks in [folders], by id,
/// with the decks of [talks] and the sound library in the folder [library].
///
/// Each deck is played through as the launcher presents it, and only the
/// audio placed on what it reaches, or that a [SoundLane] holds on the way, is
/// taken, with the sounds [named] for a talk by name or hash, such as one only
/// a live input starts: no muted clip, no clip at a
/// fixed time of the film, which never plays live, no unused take and no
/// library sound nothing picks. Pitch shifts, stretches and formats the
/// player does not read are made ready here, as the studio makes them.
///
/// A file that is missing, or whose bytes are not the sound's, such as a Git
/// LFS pointer that was never pulled, is a problem. Nothing is written when
/// no talk has sound.
GatheredSound gatherSound(
  Map<String, Deck> talks, {
  required Map<String, String> folders,
  required String library,
  required String out,
  Map<String, List<String>> named = const {},
}) {
  final gathering = _Gathering(
    library: library,
    out: out,
    sounds: SoundLibrary.of(
      StudioStore.read(
        p.join(library, SoundLibrary.file),
        (store) => store.rows,
        schema: StudioSchema.library,
      ),
    ),
  );
  for (final MapEntry(key: id, value: folder) in folders.entries) {
    gathering.add(id, talks[id]!, folder, named[id] ?? const []);
  }
  gathering.finish();
  return (
    problems: gathering.problems.toList(),
    warnings: gathering.warnings.toList(),
  );
}

class _Gathering {
  _Gathering({required this.library, required this.out, required this.sounds});

  final String library;
  final String out;
  final SoundLibrary sounds;

  final problems = <String>{};
  final warnings = <String>{};
  final _talks = <String>{};
  final _files = <String>{};
  final _kinds = <String>{};

  /// The library sounds that play by themselves, apart from their group.
  final _single = <String>{};

  /// Whether the audio at each path is the sound it is named as.
  final _sound = <String, bool>{};

  void add(String id, Deck deck, String folder, List<String> named) {
    final (layer, conflicts) = StudioStore.read(
      p.join(folder, StudioStore.file),
      (store) => (store.layer, store.conflicts.length),
    );
    if (conflicts > 0) {
      warnings.add(
        "$id: $conflicts merge conflicts in its studio file; "
        "see presentor studio check $id",
      );
    }
    final played = deck.withStudio(layer.withLibrary(sounds));
    final play = Playthrough(
      played.slides,
      overrides: played.presentedOverrides,
      pacing: played.autoplay?.pacing ?? const StagePacing.afterRest(),
    );
    final timeline = StudioTimeline.of(play, studio: played.studio!);
    for (final clip in timeline.unknownPins) {
      warnings.add(
        "$id: ${clip.key} plays a sound the library does not hold, "
        "so it stays silent",
      );
    }
    final placed = [
      for (final clip in timeline.clips)
        if (clip.key != StudioClip.fixed) clip,
      ..._named(id, played, play, named),
    ];
    if (placed.isEmpty) return;
    _talks.add(id);
    _kinds.addAll(timeline.kinds.values.map((kind) => kind.name));
    final from = AudioFolders(talk: folder, library: library);
    final to = SoundBundle.foldersOf(out, id);
    for (final clip in placed) {
      if (clip.clip.sound is! TalkSound) _single.add(clip.sound.hash);
      _take(id, clip, from, to);
    }
  }

  /// What the lanes of [deck] hold while it is presented, and the sounds it
  /// has [names] for.
  Iterable<PlacedClip> _named(
    String id,
    Deck deck,
    Playthrough play,
    List<String> names,
  ) sync* {
    final book = SoundBook(deck.studio!);
    final tracks = {
      for (final bed in _bedsOf(deck, play)) ...bed.tracks,
      for (final name in names) SoundTrack(name),
    };
    for (final track in tracks) {
      final source = book.sourceOf(track);
      if (source == null) {
        problems.add(
          "$id: no one sound of the talk or the library is called "
          "${track.name}",
        );
        continue;
      }
      yield source.placedAt(Duration.zero);
    }
  }

  /// Every bed a lane holds on any frame of [deck], also one that is gone
  /// again before its stage ends.
  static Set<SoundBed> _bedsOf(Deck deck, Playthrough play) {
    final signals = Signals(overrides: deck.presentedOverrides);
    final presentor = Presentor(
      signals: signals,
      slides: deck.slides,
      playthrough: play,
    );
    final beds = <SoundBed>{};
    void look() {
      for (final lane in SoundLane.all) {
        if (signals.read(lane) case final bed?) beds.add(bed);
      }
    }

    look();
    var frame = 0;
    for (final (chapter, _) in deck.slides.indexed) {
      for (final (stage, step) in play.expectedSteps(chapter).indexed) {
        presentor
          ..jumpTo(PresentationPosition(chapter, stage), time: Duration.zero)
          ..tick(Animator.timeOf(frame++));
        look();
        for (var left = step.endFrame - step.startFrame; left > 0; left--) {
          presentor.tick(Animator.timeOf(frame++));
          look();
        }
      }
    }
    presentor.dispose();
    return beds;
  }

  void _take(String id, PlacedClip clip, AudioFolders from, AudioFolders to) {
    final source = from.sourceOf(clip);
    if (!_isSound(id, clip, source)) return;
    _copy(source, to.sourceOf(clip));
    try {
      if (clip.rendered) {
        _copy(from.readyPathOf(clip), to.pathOf(clip));
      } else if (!_played.contains(clip.sound.format)) {
        _decode(source, _decodedIn(to, clip.sound));
      }
    } on Exception catch (error) {
      problems.add("$id: cannot make ${clip.sound.name} ready: $error");
    }
  }

  bool _isSound(String id, PlacedClip clip, String source) {
    final known = _sound[source];
    if (known != null) return known;
    final file = File(source);
    final sound = clip.sound;
    final wrong = !file.existsSync()
        ? "is missing"
        : file.sha256Hex != sound.hash
        ? "does not hold its sound; git lfs pull may bring it"
        : null;
    if (wrong != null) {
      problems.add("$id: ${sound.name} on ${clip.key}: $source $wrong");
    }
    return _sound[source] = wrong == null;
  }

  void _copy(String source, String target) {
    if (!_files.add(p.relative(target, from: out))) return;
    Directory(p.dirname(target)).createSync(recursive: true);
    File(source).copySync(target);
  }

  void _decode(String source, String target) {
    if (!_files.add(p.relative(target, from: out))) return;
    Directory(p.dirname(target)).createSync(recursive: true);
    final result = Process.runSync("ffmpeg", [
      ...["-nostdin", "-loglevel", "error", "-y"],
      ...["-protocol_whitelist", "file,pipe", "-i", source],
      ...["-map", "0:a:0", "-ar", "48000", "-c:a", "pcm_s16le", target],
    ]);
    if (result.exitCode != 0) {
      throw FormatException("ffmpeg cannot decode $source: ${result.stderr}");
    }
  }

  /// The formats the player reads as they are.
  static const _played = {"wav", "mp3", "flac", "ogg"};

  /// Where the player looks for the decoded copy of any other format.
  static String _decodedIn(AudioFolders folders, StudioSound sound) =>
      p.join(folders.talk, "build", "studio_preview", "${sound.hash}.wav");

  void finish() {
    if (_talks.isEmpty || problems.isNotEmpty) return;
    final groups = {
      for (final kind in _kinds)
        if (sounds.groupOf(kind) case final group when group.isNotEmpty)
          kind: [for (final sound in group) sound.hash],
    };
    SoundBundle(
      talks: _talks,
      library: SoundLibrary({
        for (final hash in {..._single, ...groups.values.expand((all) => all)})
          hash: ?sounds.sounds[hash],
      }, groups),
      files: [for (final file in _files) p.posix.joinAll(p.split(file))],
    ).write(out);
  }
}
