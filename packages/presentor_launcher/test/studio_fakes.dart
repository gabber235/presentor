import "dart:async";
import "dart:convert";

import "package:crypto/crypto.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";

/// Audio that sounds nothing and keeps what it was asked to play.
class RecordingStudioAudio extends SilentStudioAudio {
  /// Every mix it was asked to play, in order.
  final played = <List<ClipMix>>[];

  /// The hashes of sounds it cannot load.
  final missing = <String>{};

  /// How often the peaks of a sound were read, by its hash.
  final peaksAsked = <String, int>{};

  /// How often it was told to stop.
  int stops = 0;

  /// What holds up the start of a mix, when set.
  Completer<void>? loading;

  @override
  Future<List<StudioSound>> play(List<ClipMix> plays) async {
    played.add(plays);
    if (loading case final gate?) await gate.future;
    return [
      for (final play in plays)
        if (missing.contains(play.placed.sound.hash)) play.placed.sound,
    ];
  }

  @override
  Future<void> stop() async => stops++;

  @override
  Future<List<double>?> peaks(PlacedClip placed, int count) async {
    final hash = placed.sound.hash;
    peaksAsked.update(hash, (asked) => asked + 1, ifAbsent: () => 1);
    return missing.contains(hash) ? null : List.filled(count, 0.5);
  }
}

/// A microphone that hears nothing.
class SilentRecorder implements StudioRecorder {
  /// Creates a microphone that hears nothing.
  const SilentRecorder();

  @override
  Future<bool> start(String path) async => true;

  @override
  Future<String?> stop() async => null;

  @override
  Stream<double> get level => const Stream.empty();

  @override
  Future<void> dispose() async {}
}

/// A studio file that writes through [_file] and, while [holding], holds
/// back what happened to the file until it is let go ([release]), as a
/// write that waits for another writer's lock does.
class HeldStudioFile implements StudioFile {
  HeldStudioFile(this._file) {
    _file.events.listen((event) {
      if (holding) {
        heldBack.add(event);
      } else {
        _events.add(event);
      }
    }, onDone: _events.close);
  }

  final StudioFile _file;
  final _events = StreamController<StudioFileEvent>.broadcast(sync: true);

  /// What happened to the file and is held back, in order.
  final heldBack = <StudioFileEvent>[];
  bool holding = false;

  /// Lets go of what was held back, in order, and holds no more.
  void release() {
    holding = false;
    for (final event in [...heldBack]) {
      _events.add(event);
    }
    heldBack.clear();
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
StudioSound madeUpSound(String name, Duration length) => StudioSound(
  hash: sha256.convert(utf8.encode(name)).toString(),
  name: name,
  format: "wav",
  length: length,
);
