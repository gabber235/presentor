import "dart:async";
import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor/presentor.dart";
import "package:presentor/takes.dart";
import "package:presentor_launcher/src/studio/take_store.dart";

/// The takes of the talk [talkId] of the talks folder at [workspacePath], in
/// the user's settings folder on this computer, or null where there is none.
TakeStore? takeStoreOf({
  required String? workspacePath,
  required String? talkId,
}) {
  final settings = userSettingsFolder;
  if (settings == null || workspacePath == null || talkId == null) return null;
  final workspace = p.canonicalize(workspacePath);
  return FileTakeStore(
    p.join(
      settings,
      "takes",
      "${Uri.encodeComponent(p.basename(workspace))}-${_fingerprint(workspace)}",
      Uri.encodeComponent(talkId),
    ),
  );
}

/// A short name for [text] that stays the same, to tell folders with equal
/// names apart.
String _fingerprint(String text) {
  var hash = 0x811c9dc5;
  for (final byte in utf8.encode(text)) {
    hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16).padLeft(8, "0");
}

/// Keeps takes in [folder], each in a folder named after its id: the
/// recording in `take.jsonl`, which only grows, and the edits in
/// `edits.json`.
class FileTakeStore implements TakeStore {
  /// Keeps takes in [folder], made once the first is recorded.
  FileTakeStore(this.folder);

  /// Where the takes are.
  final String folder;

  static const _log = "take.jsonl";
  static const _edits = "edits.json";

  String _pathOf(String id, [String? file]) {
    if (!TakeManifest.isId(id)) {
      throw TakeStoreException('"$id" is not the id of a take');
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

  static Future<TakeEntry> _entryOf(String id, File file) async {
    final TakeReading reading;
    try {
      reading = readTakeLog(await file.readAsString());
    } on FileSystemException {
      return TakeEntry(id: id, isWhole: false);
    }
    final take = reading.take;
    if (take == null) return TakeEntry(id: id, isWhole: false);
    return TakeEntry(
      id: id,
      started: take.manifest.started,
      length: take.length,
      visits: take.visits.length,
      isWhole:
          take.isClosed && !reading.problems.any((problem) => problem.isDamage),
    );
  }

  @override
  TakeSink begin(TakeManifest manifest) =>
      _FileSink(File(_pathOf(manifest.id, _log)), manifest);

  @override
  Future<StoredTake> open(String id) async {
    final String text;
    try {
      text = await File(_pathOf(id, _log)).readAsString();
    } on FileSystemException catch (error) {
      throw TakeStoreException("The take cannot be opened: ${error.message}");
    }
    final (:take, :problems) = readTakeLog(text);
    if (take == null) throw TakeStoreException(problems.join("\n"));
    if (take.id != id) {
      throw TakeStoreException("The folder $id holds the take ${take.id}");
    }
    try {
      return StoredTake(
        take: take,
        branch: await _branchOf(take) ?? TakeBranch.of(take),
        problems: problems,
      );
    } on FormatException catch (error) {
      return StoredTake(
        take: take,
        branch: TakeBranch.of(take),
        problems: [
          ...problems,
          TakeProblem("The edits cannot be read: ${error.message}"),
        ],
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
    final folder = Directory(_pathOf(branch.take));
    if (!folder.existsSync()) {
      throw const TakeStoreException("The take is not there any more");
    }
    final file = File(p.join(folder.path, _edits));
    final guard = await File(
      p.join(folder.path, "edits.lock"),
    ).open(mode: FileMode.append);
    try {
      await guard.lock(FileLock.blockingExclusive);
      final kept = _revisionIn(file);
      if (kept == null) {
        file.copySync(_freeName("${file.path}.unread"));
      } else if (kept != over) {
        throw TakeEditConflict(kept);
      }
      final next = File("${file.path}.new");
      await next.writeAsString(branch.encode(), flush: true);
      await next.rename(file.path);
    } on FileSystemException catch (error) {
      throw TakeStoreException("The edits were not saved: ${error.message}");
    } finally {
      await guard.close();
    }
  }

  /// The revision of the edits in [file], 0 without any, or null when they
  /// cannot be read.
  static int? _revisionIn(File file) {
    if (!file.existsSync()) return 0;
    try {
      final json = jsonDecode(file.readAsStringSync());
      return json is Map && json["revision"] is int
          ? json["revision"] as int
          : null;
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
    final path = _pathOf(id);
    try {
      await Directory(path).delete(recursive: true);
    } on FileSystemException catch (error) {
      throw TakeStoreException("The take was not removed: ${error.message}");
    }
  }
}

/// Writes one take, a batch about every second.
class _FileSink implements TakeSink {
  _FileSink(this._file, TakeManifest manifest) {
    _writing = _write(() async {
      if (_file.existsSync()) {
        throw const TakeStoreException("There is a take with this id already");
      }
      await _file.parent.create(recursive: true);
      await _file.writeAsString(encodeTakeHeader(manifest), flush: true);
    });
  }

  final File _file;
  final _waiting = <TakeRecord>[];
  late Future<void> _writing;
  Timer? _timer;
  Object? _failure;

  Future<void> _write(Future<void> Function() write) async {
    if (_failure != null) return;
    try {
      await write();
    } on Exception catch (error) {
      _failure = error;
    }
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
    _writing = _writing.then(
      (_) => _write(
        () => _file.writeAsString(batch, mode: FileMode.append, flush: true),
      ),
    );
  }

  @override
  Future<void> close() async {
    _flush();
    await _writing;
    if (_failure case final failure?) {
      throw TakeStoreException("The take was not saved whole: $failure");
    }
  }
}
