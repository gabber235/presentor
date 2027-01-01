import "dart:async";
import "dart:io";
import "dart:isolate";

import "package:flutter/foundation.dart";
import "package:path/path.dart" as p;
import "package:presentor/presentor.dart";
import "package:presentor/takes.dart";
import "package:presentor_launcher/src/studio/performances_key.dart";
import "package:presentor_launcher/src/studio/take_store.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/host.dart";

/// The takes of the talk [talkId] of the talks folder at [workspacePath], in
/// the user's data folder on this computer, or null where there is none.
TakeStore? takeStoreOf({
  required String? workspacePath,
  required String? talkId,
  AudioFolders? audioFolders,
}) {
  final data = userDataFolder;
  if (data == null || workspacePath == null || talkId == null) return null;
  final key = PerformancesKey(workspacePath);
  final folder = Directory(p.join(data, "takes", key.value));
  if (folder.existsSync()) key.keep();
  return FileTakeStore(
    p.join(folder.path, Uri.encodeComponent(talkId)),
    sources: audioFolders,
    workspacePath: workspacePath,
    key: key,
  );
}

/// Keeps takes in [folder], each in a folder named after its id: the
/// recording in `take.jsonl`, which only grows, and the edits in
/// `edits.json`. Whoever writes there holds its `take.lock` ([WriterLock]):
/// a recorder from its first record to its last, and others for as long as
/// they write. The code, assets and sounds that takes play are kept once for
/// all of them ([SharedFiles]).
class FileTakeStore implements TakeStore {
  /// Keeps takes in [folder], made once the first is recorded.
  FileTakeStore(this.folder, {this.sources, this.workspacePath, this.key});

  /// Where the takes are.
  final String folder;

  /// The original sources used when pinning a newly recorded sound.
  final AudioFolders? sources;

  /// The workspace whose local definitions and assets a take retains.
  final String? workspacePath;

  /// The name the talks folder finds its takes by, written into it once the
  /// first take is recorded.
  final PerformancesKey? key;

  SharedFiles get _shared => SharedFiles(p.join(folder, ".files"));

  static const _log = "take.jsonl";
  static const _edits = "edits.json";
  static const _lock = "take.lock";

  String _pathOf(String id, [String? file]) {
    if (!TakeManifest.isId(id)) {
      throw TakeStoreException('"$id" is not the id of a performance');
    }
    return p.join(folder, id, file);
  }

  @override
  Future<List<TakeEntry>> list() async {
    final directory = Directory(folder);
    if (!directory.existsSync()) return const [];
    final entries = <TakeEntry>[];
    await for (final child in directory.list(followLinks: false)) {
      final id = p.basename(child.path);
      if (child is! Directory || !TakeManifest.isId(id)) continue;
      final file = File(p.join(child.path, _log));
      if (!file.existsSync()) continue;
      entries.add(await _entryOf(id, file));
    }
    final undated = DateTime.fromMillisecondsSinceEpoch(0);
    return entries
      ..sort((a, b) => (b.started ?? undated).compareTo(a.started ?? undated));
  }

  Future<TakeEntry> _entryOf(String id, File file) async {
    final TakeReading reading;
    try {
      reading = readTakeLog(await file.readAsBytes());
    } on FileSystemException {
      return TakeEntry(id: id, isWhole: false);
    }
    final bytes = await _sizeOf(file.parent);
    final take = reading.take;
    final isRecording = !(take?.isClosed ?? false) && isWriting(id);
    if (take == null) {
      return TakeEntry(
        id: id,
        bytes: bytes,
        isWhole: false,
        isRecording: isRecording,
      );
    }
    return TakeEntry(
      id: id,
      bytes: bytes,
      started: take.manifest.started,
      length: take.length,
      visits: take.visits.length,
      isWhole:
          take.isClosed && !reading.problems.any((problem) => problem.isDamage),
      isRecording: isRecording,
    );
  }

  @override
  bool isWriting(String id) {
    try {
      final lock = WriterLock.tryTake(_pathOf(id, _lock));
      lock?.release();
      return lock == null;
    } on FileSystemException {
      return false;
    }
  }

  /// The lock of the take [id], after waiting for whoever writes it for a
  /// moment, such as the edits of another Studio.
  Future<WriterLock> _lockOf(String id) async {
    final waited = Stopwatch()..start();
    while (true) {
      if (WriterLock.tryTake(_pathOf(id, _lock)) case final lock?) return lock;
      if (waited.elapsed > 2.seconds) {
        throw const TakeStoreException(
          "The performance is still being recorded in another window",
        );
      }
      await Future<void>.delayed(20.ms);
    }
  }

  static Future<int> _sizeOf(Directory take) async {
    var bytes = 0;
    await for (final entity in take.list(recursive: true, followLinks: false)) {
      if (entity is Directory) continue;
      final stat = await FileStat.stat(entity.path);
      if (stat.type == FileSystemEntityType.file) bytes += stat.size;
    }
    return bytes;
  }

  @override
  TakeSink begin(TakeManifest manifest) {
    key?.keep();
    return _FileSink(
      File(_pathOf(manifest.id, _log)),
      manifest,
      sources,
      workspacePath,
      _shared,
    );
  }

  @override
  Future<StoredTake> open(String id) async {
    final List<int> bytes;
    try {
      bytes = await File(_pathOf(id, _log)).readAsBytes();
    } on FileSystemException catch (error) {
      throw TakeStoreException(
        "The performance cannot be opened: ${error.message}",
      );
    }
    final (:take, :problems) = readTakeLog(bytes);
    if (take == null) throw TakeStoreException(problems.join("\n"));
    if (take.id != id) {
      throw TakeStoreException(
        "The folder $id holds the performance ${take.id}",
      );
    }
    if (!take.isClosed && isWriting(id)) {
      final lock = await _lockOf(id);
      lock.release();
      return open(id);
    }
    final pinned = Directory(_pathOf(id, "media")).existsSync()
        ? AudioFolders(
            talk: _pathOf(id, "media/talk"),
            library: _pathOf(id, "media/library"),
          )
        : null;
    final mediaProblems = <TakeProblem>[];
    String? sourceRoot;
    var sourceUsable = true;
    if (take.manifest.initial["sourceSnapshot"] == 1) {
      sourceRoot = _pathOf(id, "source");
      try {
        final snapshot = sourceRoot;
        await Isolate.run(() => verifyTakeSources(snapshot));
      } on Exception catch (error) {
        sourceUsable = false;
        mediaProblems.add(
          TakeProblem("The recorded code or assets cannot be used: $error"),
        );
      }
    }
    final checkedSources = <String>{};
    for (final event in take.records.whereType<TakeOutcome>()) {
      if (event.operation != "audio.start@1") continue;
      try {
        final clip = TakeAudio.decode(event.result).placed;
        final path = pinned?.sourceOf(clip);
        if (path != null && !checkedSources.add(path)) continue;
        if (path == null ||
            !File(path).existsSync() ||
            File(path).sha256Hex != clip.sound.hash) {
          mediaProblems.add(
            TakeProblem(
              "The pinned recording ${clip.sound.name} is missing or changed",
            ),
          );
        }
      } on Exception catch (error) {
        mediaProblems.add(
          TakeProblem("The recorded audio is incompatible: $error"),
        );
      }
    }
    final original = workspacePath;
    final snapshot = sourceRoot;
    final matches =
        snapshot == null ||
        sourceUsable &&
            original != null &&
            await Isolate.run(() => takeSourcesMatch(snapshot, original));
    try {
      return StoredTake(
        take: take,
        branch: await _branchOf(take) ?? TakeBranch.of(take),
        problems: [...problems, ...mediaProblems],
        audioFolders: pinned,
        sourceRoot: sourceRoot,
        currentDefinition: matches,
      );
    } on FormatException catch (error) {
      return StoredTake(
        take: take,
        branch: TakeBranch.of(take),
        problems: [
          ...problems,
          ...mediaProblems,
          TakeProblem("The edits cannot be read: ${error.message}"),
        ],
        audioFolders: pinned,
        sourceRoot: sourceRoot,
        currentDefinition: matches,
      );
    }
  }

  Future<TakeBranch?> _branchOf(PerformanceTake take) async {
    final file = File(_pathOf(take.id, _edits));
    if (!file.existsSync()) return null;
    return TakeBranch.decode(await file.readAsString(), take);
  }

  @override
  Future<void> saveEdits(TakeBranch branch, {required int over}) async {
    final id = branch.take;
    const gone = TakeStoreException("The performance is not there any more");
    if (!Directory(_pathOf(id)).existsSync()) throw gone;
    WriterLock? lock;
    try {
      lock = await _lockOf(id);
      if (!File(_pathOf(id, _log)).existsSync()) throw gone;
      final file = File(_pathOf(id, _edits));
      final kept = _keptOf(branch, file);
      if (kept == null) {
        file.copySync(_freeName("${file.path}.unread"));
      } else if (kept != over || branch.revision <= kept) {
        throw TakeEditConflict(kept);
      }
      file.replaceWithString(branch.encode());
    } on FileSystemException catch (error) {
      throw TakeStoreException("The edits were not saved: ${error.message}");
    } finally {
      lock?.release();
    }
  }

  /// The revision of the edits in [file] beside [branch], 0 without any, or
  /// null for a file that [open] cannot read either.
  static int? _keptOf(TakeBranch branch, File file) {
    if (!file.existsSync()) return 0;
    try {
      return branch.decodeSibling(file.readAsStringSync()).revision;
    } on FormatException {
      return null;
    }
  }

  static String _freeName(String path) {
    var free = path;
    for (var number = 2; File(free).existsSync(); number++) {
      free = "$path$number";
    }
    return free;
  }

  @override
  Future<void> delete(String id) async {
    final folder = Directory(_pathOf(id));
    try {
      final lock = await _lockOf(id);
      try {
        for (final entity in folder.listSync(followLinks: false)) {
          if (p.basename(entity.path) == _lock) continue;
          entity.deleteSync(recursive: true);
        }
      } finally {
        lock.release();
      }
      await folder.delete(recursive: true);
    } on FileSystemException catch (error) {
      throw TakeStoreException(
        "The performance was not removed: ${error.message}",
      );
    }
    await _tidy();
  }

  /// Removes what no take uses any more. What stays behind now goes with the
  /// next take that is removed.
  Future<void> _tidy() async {
    final (shared, users) = (_shared, folder);
    try {
      await Isolate.run(() => shared.sweep(users));
    } on FileSystemException catch (error) {
      debugPrint("studio: files of removed performances stay: $error");
    }
  }
}

/// Work on its way to disk, one after the other. What fails stays, with why,
/// until it is done after all.
class _SaveQueue {
  /// Does the work in order when [inOrder], so nothing is done after what
  /// failed; else the rest is done without it.
  _SaveQueue({required this.inOrder});

  final bool inOrder;
  final _waiting = <Future<void> Function()>[];
  Future<void>? _running;

  /// Why the work that is left could not be done, or null.
  Exception? failure;

  void add(Future<void> Function() save) {
    _waiting.add(save);
    unawaited(run());
  }

  /// Does what is left, also what failed before.
  Future<void> run() {
    if (_waiting.isEmpty) return Future.value();
    return _running ??= _run();
  }

  Future<void> _run() async {
    failure = null;
    for (var at = 0; at < _waiting.length;) {
      try {
        await _waiting[at]();
        _waiting.removeAt(at);
      } on Exception catch (error) {
        failure ??= error;
        if (inOrder) break;
        at++;
      }
    }
    _running = null;
  }
}

/// Writes one take, a batch about every second.
class _FileSink implements TakeMediaSink {
  _FileSink(
    this._file,
    TakeManifest manifest,
    this.sources,
    String? workspace,
    this._shared,
  ) : _header = encodeTakeHeader(
        workspace == null
            ? manifest
            : TakeManifest.fromJson({
                ...manifest.toJson(),
                "initial": {...manifest.initial, "sourceSnapshot": 1},
              }),
      ) {
    _log.add(_begin);
    if (workspace == null) return;
    _archive.add(() async {
      await _begin();
      await _snapshot(
        workspace,
        p.join(_file.parent.path, "source"),
        manifest.talk,
        _shared,
      );
    });
  }

  final String _header;
  final _log = _SaveQueue(inOrder: true);
  final _archive = _SaveQueue(inOrder: true);
  final _sounds = _SaveQueue(inOrder: false);
  Future<void>? _beginning;
  bool _isMade = false;
  WriterLock? _lock;

  /// How much of the file holds whole batches.
  int _whole = 0;

  /// Makes the take, which must not be there yet.
  Future<void> _begin() => _beginning ??= _make();

  Future<void> _make() async {
    try {
      if (!_isMade) await _create();
      _isMade = true;
      await _append(_header);
    } on Object {
      _beginning = null;
      rethrow;
    }
  }

  Future<void> _create() async {
    const taken = TakeStoreException(
      "There is a performance with this id already",
    );
    await _file.parent.create(recursive: true);
    final lock = _lock ??= WriterLock.tryTake(
      p.join(_file.parent.path, FileTakeStore._lock),
    );
    if (lock == null) throw taken;
    try {
      await _file.create(exclusive: true);
    } on PathExistsException {
      abandon();
      throw taken;
    }
  }

  /// Writes [text] after what is whole, in place of what an earlier try left
  /// there.
  Future<void> _append(String text) async {
    final file = await _file.open(mode: FileMode.append);
    try {
      await file.truncate(_whole);
      await file.setPosition(_whole);
      await file.writeString(text);
      await file.flush();
      _whole = await file.position();
    } finally {
      await file.close();
    }
  }

  static Future<void> _snapshot(
    String workspace,
    String destination,
    String talk,
    SharedFiles shared,
  ) => Isolate.run(
    () =>
        snapshotTakeSources(workspace, destination, talk: talk, shared: shared),
  );

  static Future<void> _copySound(
    AudioFolders from,
    AudioFolders destination,
    PlacedClip clip,
    SharedFiles shared, {
    required bool original,
    required bool rendered,
  }) => Isolate.run(() {
    if (original) {
      final hash = shared.place(
        File(from.sourceOf(clip)).readAsBytesSync(),
        destination.sourceOf(clip),
      );
      if (hash != clip.sound.hash) {
        throw TakeStoreException(
          "The recorded sound ${clip.sound.name} is missing or changed",
        );
      }
    }
    if (!rendered) return;
    shared.place(
      File(from.readyPathOf(clip)).readAsBytesSync(),
      destination.pathOf(clip),
    );
  });

  final File _file;
  final AudioFolders? sources;
  final SharedFiles _shared;
  final _pinned = <String>{};
  final _waiting = <TakeRecord>[];
  Timer? _timer;

  @override
  void pinSound(PlacedClip clip) {
    final from = sources;
    if (from == null) return;
    final original = _pinned.add(from.sourceOf(clip));
    final rendered = clip.rendered && _pinned.add(from.pathOf(clip));
    if (!original && !rendered) return;
    final destination = AudioFolders(
      talk: p.join(_file.parent.path, "media", "talk"),
      library: p.join(_file.parent.path, "media", "library"),
    );
    _sounds.add(() async {
      await _begin();
      await _copySound(
        from,
        destination,
        clip,
        _shared,
        original: original,
        rendered: rendered,
      );
    });
  }

  @override
  void add(TakeRecord record) {
    _waiting.add(record);
    _timer ??= Timer(1.seconds, _flush);
  }

  void _flush() {
    _timer?.cancel();
    _timer = null;
    if (_waiting.isEmpty) return;
    final batch = encodeTakeBatch([..._waiting]);
    _waiting.clear();
    _log.add(() => _append(batch));
  }

  @override
  Future<void> close() async {
    _flush();
    await Future.wait([_log.run(), _archive.run(), _sounds.run()]);
    if (_log.failure ?? _archive.failure ?? _sounds.failure
        case final failure?) {
      throw TakeStoreException("The performance was not saved whole: $failure");
    }
    abandon();
  }

  @override
  void abandon() {
    _lock?.release();
    _lock = null;
  }
}
