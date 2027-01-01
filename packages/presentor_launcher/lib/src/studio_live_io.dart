import "dart:async";
import "dart:io";
import "dart:isolate";

import "package:flutter/foundation.dart";
import "package:flutter/scheduler.dart";
import "package:path/path.dart" as p;
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio/studio_session_io.dart";
import "package:presentor_studio/presentor_studio.dart";

/// Follows and writes the studio file of each talk in [files], by talk id,
/// with one owner per file: one [StudioStore] that reads what other
/// processes write, such as `presentor studio set` or a git checkout, and
/// writes what the studio edits, in one order.
///
/// Each talk's [TalkStudio.live] is the layer its file holds (its
/// settings and clips, so a changed gain of a clip arrives as well as a
/// changed hold), changed within a frame of another process writing or
/// replacing the file. Its [TalkStudio.openSession] opens a studio session
/// ([studioSessionOf]) whose file writes to the same store, and what its
/// edits did comes back in the order of everything that happened to the
/// file ([StudioFile.events]), so the studio never takes its own edit for
/// another process's change, and no version of the file is needed.
///
/// The stores live in one background isolate, so a read or a write that waits
/// for another writer's lock, or a long take being measured, never stalls a
/// frame; with [background] false they live on this isolate instead, for tests,
/// which also [look] by hand. Until a file's first read arrives, a talk shows
/// its value in [start], such as the layer its build carries, and a studio
/// opened then shows it too and plays its edits on the rows of it
/// ([StudioRows.of]), so the first read is no change unless the file holds
/// another layer. A talk without a file plays its code, and picks the file up
/// once it appears; the first edit of a session makes it, or brings an older
/// one up to date. A file the store cannot read, such as one of a newer schema,
/// is told once in the log with its fix, and opened again only once it changes.
/// The folder's sound library in [library], when given, is followed the same
/// way, for the studio's picks.
Map<String, TalkStudio> followStudios(
  Map<String, String> files, {
  Map<String, StudioLayer> start = const {},
  String? library,
}) => StudioFiles(files, start: start, library: library).followed;

/// The owner of the studio files of the talks the launcher shows, as
/// [followStudios] describes it.
class StudioFiles {
  /// Follows [files], by talk id, each showing its layer in [start], and
  /// writing onto the rows of it ([StudioRows.of]), until its file is read,
  /// and the folder's sound [library] file when given, looking every
  /// [every]; in a background isolate unless [background] is false, and
  /// then only when told to ([look]) with no [every]. What cannot be sent to
  /// another isolate is refused all the same.
  StudioFiles(
    Map<String, String> files, {
    Map<String, StudioLayer> start = const {},
    String? library,
    bool background = true,
    Duration? every = const Duration(milliseconds: 16),
  }) : _files = files,
       _libraryFolder = library == null ? null : File(library).parent.path,
       _rows = {
         for (final id in files.keys)
           id: StudioRows.of(start[id] ?? StudioLayer.none),
       } {
    _live = {
      for (final MapEntry(key: id, value: rows) in _rows.entries)
        id: ValueNotifier(rows.layer),
    };
    if (files.isEmpty) return;
    if (!background) {
      final owner = _Owner(
        files,
        (message) => scheduleMicrotask(() => _receive(message)),
        library: library,
      );
      _owner = owner;
      _post = (message) {
        final trial = RawReceivePort();
        try {
          trial.sendPort.send(message);
        } finally {
          trial.close();
        }
        scheduleMicrotask(() => owner.handle(message));
      };
      if (every != null) _timer = Timer.periodic(every, (_) => owner.look());
      owner.look();
      return;
    }
    final port = ReceivePort()..listen(_receive);
    _port = port;
    unawaited(
      Isolate.spawn(
        _run,
        (port.sendPort, files, library, every ?? 16.ms),
        onError: port.sendPort,
        onExit: port.sendPort,
      ).then((isolate) {
        if (_disposed) return isolate.kill();
        _isolate = isolate;
      }, onError: (Object error) => _stopped("$error")),
    );
  }

  final Map<String, String> _files;
  final String? _libraryFolder;
  final _library = ValueNotifier(SoundLibrary.none);
  final Map<String, StudioRows> _rows;
  late final Map<String, ValueNotifier<StudioLayer>> _live;
  final _writers = <int, _Writer>{};
  final _waiting = <_ToOwner>[];
  final _broken = <String, StudioFileBroken>{};
  String? _failure;
  String? _gone;
  void Function(_ToOwner message)? _post;
  _Owner? _owner;
  ReceivePort? _port;
  Isolate? _isolate;
  Timer? _timer;
  bool _disposed = false;
  int _made = 0;

  /// Every talk's file, followed, with the studio session that writes it
  /// where the launcher may write ([studioSessionOf]).
  Map<String, TalkStudio> get followed => {
    for (final MapEntry(key: id, value: live) in _live.entries)
      id: TalkStudio(
        live,
        library: _library,
        openSound: liveSoundOf(_foldersOf(id)),
        openSession: studioSessionOf(
          () => writerOf(id),
          talkId: id,
          workspacePath: _libraryFolder == null
              ? null
              : Directory(_libraryFolder).parent.path,
        ),
      ),
  };

  /// Opens a writer of the file of [id] for one studio session.
  StudioFile writerOf(String id) {
    final number = _made++;
    final folder = _folderOf(id);
    return _writers[number] = _Writer(
      folder,
      folders: _foldersOf(id),
      library: () => _library.value,
      talk: id,
      number: number,
      send: _send,
      rows: () => _rows[id]!,
      broken: () => _broken[id],
      closed: () => _writers.remove(number),
    )..keep();
  }

  AudioFolders _foldersOf(String id) {
    final folder = _folderOf(id);
    return AudioFolders(talk: folder, library: _libraryFolder ?? folder);
  }

  String _folderOf(String id) => File(_files[id]!).parent.path;

  /// How many writers of the files are open, for tests.
  @visibleForTesting
  int get writers => _writers.length;

  /// Looks at every file now, as the owner does every frame: for tests of
  /// files followed on this isolate.
  @visibleForTesting
  void look() => _owner?.look();

  /// Ends the owner of the files as a crash of its isolate would.
  @visibleForTesting
  void kill() => _isolate?.kill();

  /// Stops following and writing every file, and closes their stores.
  void dispose() {
    _disposed = true;
    _stopped("the app is closing");
    _timer?.cancel();
    _owner?.close();
    _port?.close();
    _isolate?.kill();
    for (final writer in [..._writers.values]) {
      unawaited(writer.close());
    }
  }

  void _send(_ToOwner message) {
    if (_gone case final gone?) {
      scheduleMicrotask(() => _writers[message.by]?.ownerStopped(gone));
      return;
    }
    final post = _post;
    if (post == null) {
      _waiting.add(message);
      return;
    }
    try {
      post(message);
    } on Object catch (error) {
      debugPrint("studio: cannot send to the owner of the files: $error");
      post(_Unsent(message.by, message.failed(_unsendable)));
    }
  }

  static const _unsendable =
      "Studio cannot save this change, because the talk put something in it "
      "that does not fit in a file. Change something else, or fix the setting "
      "in the code.";

  /// The owner is gone, for [reason], so nothing it was asked for comes back
  /// and nothing sent to it after is done.
  void _stopped(String reason) {
    if (_gone != null) return;
    final gone = _gone =
        "Studio stopped saving ($reason). Nothing you change from now on is "
        "kept; close Presentor and open it again.";
    _waiting.clear();
    for (final writer in [..._writers.values]) {
      writer.ownerStopped(gone);
    }
  }

  void _receive(Object? message) {
    switch (message) {
      case null:
        _stopped(_failure ?? "its background process ended");
      case [final String error, _]:
        _failure = error;
        debugPrint("studio: the owner of the files failed: $error");
      case final SendPort port:
        _post = port.send;
        final waiting = [..._waiting];
        _waiting.clear();
        waiting.forEach(_send);
      case _Happened(:final id, by: null, event: final StudioFileRead read):
        _show(id, read.rows);
        for (final writer in _writersOf(id)) {
          writer.tell(read);
        }
      case _Happened(:final id, :final by?, event: final StudioFileWrote wrote):
        _show(id, wrote.applied.rows);
        for (final writer in _writersOf(id)) {
          writer.tell(
            writer.number == by ? wrote : StudioFileRead(wrote.applied.rows),
          );
        }
      case _Happened(:final by?, :final event):
        _writers[by]?.tell(event);
      case _LibraryRead(:final library):
        _library.value = library;
        for (final writer in [..._writers.values]) {
          writer.tell(StudioFileRead(_rows[writer.talk]!));
        }
      case _Broken(:final id, :final error, :final lost):
        debugPrint("studio: $id: $error");
        if (lost == null) return;
        _broken[id] = lost;
        for (final writer in _writersOf(id)) {
          writer.tell(lost);
        }
      case _Kept(:final by, :final asked):
        _writers[by]?.kept(asked);
      case _Repaired(:final id, :final by, :final asked, :final failure):
        if (failure == null) _broken.remove(id);
        _writers[by]?.repaired(asked, failure);
      case _Measured(:final by, :final asked, :final sound):
        _writers[by]?.measured(asked, sound);
      case _MeasureFailed(
        :final by,
        :final asked,
        :final reason,
        :final format,
      ):
        _writers[by]?.measureFailed(asked, reason, format: format);
      case _Shared(:final by, :final asked, :final failure):
        _writers[by]?.shared(asked, failure);
    }
  }

  Iterable<_Writer> _writersOf(String id) =>
      [..._writers.values].where((writer) => writer.talk == id);

  void _show(String id, StudioRows rows) {
    _rows[id] = rows;
    _broken.remove(id);
    final layer = rows.layer;
    final notifier = _live[id]!;
    if (notifier.value == layer) return;
    final arrived = DateTime.now();
    final watch = Stopwatch()..start();
    notifier.value = layer;
    if (!kDebugMode) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      debugPrint(
        "studio: $id changed at ${arrived.toIso8601String()}; the frame that "
        "plays it ended ${watch.elapsedMicroseconds / 1000} ms later",
      );
    });
  }
}

/// The background isolate: sends its port, then runs the owner of every
/// file, looking at them every frame and taking the edits sent to it.
void _run((SendPort, Map<String, String>, String?, Duration) job) {
  final (out, files, library, every) = job;
  final port = ReceivePort();
  out.send(port.sendPort);
  final owner = _Owner(files, out.send, library: library);
  port.listen((message) => owner.handle(message! as _ToOwner));
  owner.look();
  Timer.periodic(every, (_) => owner.look());
}

/// The one store of each talk's file, which reads it and writes it, and
/// the store of the folder's sound library, which it writes only to add a
/// sound the presenter chose to share.
class _Owner {
  _Owner(Map<String, String> files, this.send, {String? library})
    : _paths = files,
      _stores = {
        for (final MapEntry(key: id, value: path) in files.entries)
          id: StudioStore.open(path),
      },
      _libraryPath = library,
      _library = library == null
          ? null
          : StudioStore.open(library, schema: StudioSchema.library) {
    for (final MapEntry(key: id, value: store) in _stores.entries) {
      if (store.error case final error?) send(_Broken.of(id, error));
    }
    if (_library?.error case final error?) {
      send(_Broken(SoundLibrary.file, error.message));
    }
  }

  final String? _libraryPath;
  StudioStore? _library;
  bool _libraryMade = false;
  SoundLibrary _sentLibrary = SoundLibrary.none;

  final Map<String, String> _paths;
  final Map<String, StudioStore> _stores;
  final _made = <String>{};
  final _sent = <String, StudioRows>{};
  final void Function(_FromOwner message) send;

  /// Reads every file that changed since the last look, and sends the rows
  /// of each that changed.
  void look() {
    for (final MapEntry(key: id, value: store) in _stores.entries) {
      try {
        store.refresh();
      } on StudioFileException catch (error) {
        _report(id, error);
      } on Object catch (error) {
        send(_Broken(id, "$error"));
      }
      if (store.error != null) continue;
      final rows = store.rows;
      if (rows.conflicts.isNotEmpty) _keepAudio(id, rows);
      if (identical(_sent[id], rows) || _sent[id] == rows) continue;
      _sent[id] = rows;
      send(_Happened(id, StudioFileRead(rows)));
    }
    _lookAtLibrary();
  }

  /// Brings back from git the audio of every version in [rows], those of the
  /// file of [id], that is still open to choose. A merge takes away what one
  /// branch removed, also where the other branch still plays it.
  void _keepAudio(String id, StudioRows rows) {
    if (_heard[id] case (
      rows: final heard,
      :final since,
    ) when identical(heard, rows) && since.elapsed < 1.seconds) {
      return;
    }
    _heard[id] = (rows: rows, since: Stopwatch()..start());
    final folder = p.dirname(_paths[id]!);
    for (final hash in {for (final one in rows.conflicts) ...one.sounds}) {
      final file = rows.sounds[hash]?.file;
      if (file == null || File(p.join(folder, file)).existsSync()) continue;
      final tries = _tries[(id, file)] = (_tries[(id, file)] ?? 0) + 1;
      if (tries <= _mostTries) Directory(folder).bringBack(file);
    }
  }

  /// The rows whose audio was looked for last, by talk, and since when.
  final _heard = <String, ({StudioRows rows, Stopwatch since})>{};
  final _tries = <(String, String), int>{};

  /// How often a file is asked of git, which is busy while a merge runs.
  static const _mostTries = 5;

  void _lookAtLibrary() {
    final store = _library;
    if (store == null) return;
    try {
      store.refresh();
    } on StudioFileException catch (error) {
      send(_Broken(SoundLibrary.file, error.message));
    } on Object catch (error) {
      send(_Broken(SoundLibrary.file, "$error"));
    }
    if (store.error != null) return;
    final library = store.library;
    if (library == _sentLibrary) return;
    _sentLibrary = library;
    send(_LibraryRead(library));
  }

  /// Writes a change sent to it, or measures a take, and sends back what
  /// it did, or why not.
  void handle(_ToOwner message) {
    switch (message) {
      case _Apply(:final id, :final by, :final change, :final folder):
        send(_Happened(id, _apply(id, change, folder), by: by));
      case _Measure(:final by, :final asked, :final path, :final name):
        send(_measure(by, asked, path, name));
      case _Share(:final by, :final asked, :final change):
        send(_Shared(by, asked, failure: _share(change)));
      case _Keep(:final id, :final by, :final asked):
        _keep(id);
        send(_Kept(by, asked));
      case _Repair(:final id, :final by, :final asked):
        send(_Repaired(id, by, asked, failure: _repair(id)));
        look();
      case _Unsent(:final answer):
        send(answer);
    }
  }

  /// Keeps a copy of the file of [id], unless it does not read now.
  void _keep(String id) {
    if (_stores[id]!.error != null) return;
    try {
      StudioBackup(_paths[id]!).keep();
    } on Object catch (error) {
      send(_Broken(id, "cannot keep a copy: $error"));
    }
  }

  /// Puts the copy of the file of [id] in its place; returns why when it
  /// could not.
  String? _repair(String id) {
    final path = _paths[id]!;
    _stores[id]!.close();
    _made.remove(id);
    _sent.remove(id);
    try {
      StudioBackup(path).restore();
      return null;
    } on Object catch (error) {
      return "$error";
    } finally {
      _stores[id] = StudioStore.open(path);
    }
  }

  /// Tells that the file of [id] does not read, and what it holds once it
  /// reads again, also when that is what it held before.
  void _report(String id, StudioFileException error) {
    _sent.remove(id);
    send(_Broken.of(id, error));
  }

  StudioFileEvent _apply(String id, StudioChange change, String folder) {
    try {
      final applied = _writable(id).apply(change, folder: folder);
      _sent[id] = applied.rows;
      return StudioFileWrote(applied);
    } on StudioFileException catch (error) {
      _report(id, error);
      return StudioFileFailed(error.message);
    } on Object catch (error) {
      return StudioFileFailed("$error");
    }
  }

  /// Writes [change] to the folder's sound library and tells every studio
  /// what it then holds; returns why when it could not.
  String? _share(StudioChange change) {
    final path = _libraryPath;
    if (path == null) return "This talk has no sound library";
    try {
      _writableLibrary(path).applyToLibrary(change);
      _lookAtLibrary();
      return null;
    } on StudioFileException catch (error) {
      return error.message;
    } on Object catch (error) {
      return "$error";
    }
  }

  StudioStore _writableLibrary(String path) {
    if (_libraryMade) return _library!;
    File(path).parent.createSync(recursive: true);
    final made = StudioStore.create(path, schema: StudioSchema.library);
    _library?.close();
    _libraryMade = true;
    return _library = made;
  }

  _FromOwner _measure(int by, int asked, String path, String name) {
    try {
      return _Measured(by, asked, File(path).measuredWav(name: name));
    } on FormatException catch (error) {
      return _MeasureFailed(by, asked, error.message, format: true);
    } on Object catch (error) {
      return _MeasureFailed(by, asked, "$error", format: false);
    }
  }

  /// The store of [id], made into one that writes on the first edit:
  /// it makes the file when there is none, and brings an older one up to
  /// date ([StudioStore.create]).
  StudioStore _writable(String id) {
    if (_made.contains(id)) return _stores[id]!;
    final made = StudioStore.create(_paths[id]!);
    _stores[id]!.close();
    _stores[id] = made;
    _made.add(id);
    return made;
  }

  void close() {
    for (final store in _stores.values) {
      store.close();
    }
    _library?.close();
  }
}

/// A writer of one talk's file for one studio session: its edits go to
/// the talk's owner, and what happened to the file comes back on
/// [events]; a take is measured by the owner too, away from the UI thread.
class _Writer implements StudioFile {
  _Writer(
    this.folder, {
    required this.folders,
    required SoundLibrary Function() library,
    required this.talk,
    required this.number,
    required void Function(_ToOwner message) send,
    required StudioRows Function() rows,
    required StudioFileBroken? Function() broken,
    required void Function() closed,
  }) : _send = send,
       _library = library,
       _rows = rows,
       _broken = broken,
       _closed = closed;

  @override
  final String folder;

  @override
  final AudioFolders folders;

  final SoundLibrary Function() _library;

  @override
  SoundLibrary get library => _library();

  /// The talk's id.
  final String talk;

  /// The number of the writer among those the owner opened.
  final int number;

  final void Function(_ToOwner message) _send;
  final StudioRows Function() _rows;
  final StudioFileBroken? Function() _broken;
  final void Function() _closed;
  final _events = StreamController<StudioFileEvent>.broadcast(sync: true);
  final _measuring = <int, Completer<StudioSound>>{};
  final _sharing = <int, Completer<void>>{};
  final _repairing = <int, Completer<void>>{};
  final _keeping = <int, Completer<void>>{};
  int _asked = 0;
  int _applying = 0;

  @override
  Stream<StudioFileEvent> get events => _events.stream;

  @override
  StudioRows get rows => _rows();

  @override
  StudioFileBroken? get broken => _broken();

  /// Tells the session [event].
  void tell(StudioFileEvent event) {
    if (event is StudioFileWrote || event is StudioFileFailed) _applying--;
    if (_events.isClosed) return;
    _events.add(event);
  }

  /// The owner of the files is gone and does nothing it was asked for any
  /// more, for [reason].
  void ownerStopped(String reason) {
    while (_applying > 0) {
      tell(StudioFileFailed(reason));
    }
    _letGo(reason);
  }

  void _letGo(String reason) {
    final failed = [
      ..._measuring.values,
      ..._sharing.values,
      ..._repairing.values,
    ];
    final kept = [..._keeping.values];
    _measuring.clear();
    _sharing.clear();
    _repairing.clear();
    _keeping.clear();
    for (final asked in failed) {
      asked.completeError(StateError(reason));
    }
    for (final asked in kept) {
      asked.complete();
    }
  }

  /// Has the owner keep a copy of the file as it now is; completes once it
  /// did or could not.
  Future<void> keep() {
    final asked = _asked++;
    final keeping = _keeping[asked] = Completer<void>();
    _send(_Keep(talk, number, asked));
    return keeping.future;
  }

  /// The owner did what it was [asked] to keep.
  void kept(int asked) => _keeping.remove(asked)?.complete();

  @override
  Future<void> repair() {
    final asked = _asked++;
    final repairing = _repairing[asked] = Completer<void>();
    _send(_Repair(talk, number, asked));
    return repairing.future;
  }

  /// The owner did the repair it was [asked] for, or could not, for
  /// [failure].
  void repaired(int asked, String? failure) =>
      _repairing.remove(asked).settle(failure);

  /// The owner measured the take it was [asked] for as [sound].
  void measured(int asked, StudioSound sound) =>
      _measuring.remove(asked)?.complete(sound);

  /// The owner could not measure the take it was [asked] for, for
  /// [reason]: a [FormatException] for a file that is no WAV ([format]),
  /// and a [StateError] otherwise.
  void measureFailed(int asked, String reason, {required bool format}) =>
      _measuring
          .remove(asked)
          ?.completeError(
            format ? FormatException(reason) : StateError(reason),
          );

  @override
  void apply(StudioChange change) {
    _applying++;
    _send(_Apply(talk, number, change, folder));
  }

  /// The owner wrote the library change it was [asked] for, or could not,
  /// for [failure].
  void shared(int asked, String? failure) =>
      _sharing.remove(asked).settle(failure);

  @override
  Future<void> addToLibrary(StudioSound sound, String path, {String? group}) {
    final asked = _asked++;
    final sharing = _sharing[asked] = Completer<void>();
    _send(
      _Share(
        number,
        asked,
        StudioChange(
          [
            RowEdit.sound(sound.hash, sound),
            if (group != null) RowEdit.group(group, sound.hash),
          ],
          audio: {sound.hash: path},
        ),
      ),
    );
    return sharing.future;
  }

  String get _takes => p.join(folder, "build", "studio_takes");

  @override
  void discardTake(String path) {
    final file = File(path);
    if (!p.isWithin(_takes, path) || !file.existsSync()) return;
    file.deleteSync();
  }

  @override
  Future<StudioSound> measure(String path, {required String name}) {
    final asked = _asked++;
    final measuring = _measuring[asked] = Completer<StudioSound>();
    _send(_Measure(number, asked, path, name));
    return measuring.future;
  }

  @override
  String takePath() {
    try {
      Directory(_takes).createSync(recursive: true);
    } on FileSystemException catch (error) {
      throw StateError(
        "Recordings cannot be saved in $_takes "
        "(${error.osError?.message ?? error.message}). Make that folder "
        "writable and record again.",
      );
    }
    return p.join(_takes, "take_${DateTime.now().millisecondsSinceEpoch}.wav");
  }

  @override
  Future<void> close() async {
    await keep();
    _closed();
    unawaited(_events.close());
    _letGo("the studio file was closed");
  }
}

extension on Completer<void>? {
  /// Completes it, with a [StateError] when there is a [failure].
  void settle(String? failure) {
    if (failure == null) return this?.complete();
    this?.completeError(StateError(failure));
  }
}

/// What a studio sends to the owner of the files.
@immutable
sealed class _ToOwner {
  const _ToOwner(this.by);

  /// The number of the writer that sent it.
  final int by;

  /// What comes back when it is not done, for [reason].
  _FromOwner failed(String reason) => switch (this) {
    _Apply(:final id) => _Happened(id, StudioFileFailed(reason), by: by),
    _Measure(:final asked) => _MeasureFailed(by, asked, reason, format: false),
    _Share(:final asked) => _Shared(by, asked, failure: reason),
    _Keep(:final asked) => _Kept(by, asked),
    _Repair(:final id, :final asked) => _Repaired(
      id,
      by,
      asked,
      failure: reason,
    ),
    _Unsent(:final answer) => answer,
  };
}

/// Stands in for a message that could not be sent, so that its [answer] comes
/// back in its turn, after what was sent before it.
final class _Unsent extends _ToOwner {
  const _Unsent(super.by, this.answer);

  final _FromOwner answer;
}

/// Writes [change] to the file of [id], for writer [by], with the audio
/// it adds from [folder].
final class _Apply extends _ToOwner {
  const _Apply(this.id, super.by, this.change, this.folder);

  final String id;
  final StudioChange change;
  final String folder;
}

/// Measures the take at [path] as a sound called [name], for the measure
/// [asked] of writer [by].
final class _Measure extends _ToOwner {
  const _Measure(super.by, this.asked, this.path, this.name);

  final int asked;
  final String path;
  final String name;
}

/// Writes [change] to the folder's sound library, for the share [asked] of
/// writer [by].
final class _Share extends _ToOwner {
  const _Share(super.by, this.asked, this.change);

  final int asked;
  final StudioChange change;
}

/// Keeps a copy of the file of [id], as [asked] by writer [by].
final class _Keep extends _ToOwner {
  const _Keep(this.id, super.by, this.asked);

  final String id;
  final int asked;
}

/// Puts the copy of the file of [id] in its place, as [asked] by writer
/// [by].
final class _Repair extends _ToOwner {
  const _Repair(this.id, super.by, this.asked);

  final String id;
  final int asked;
}

/// What the owner of the files sends back.
@immutable
sealed class _FromOwner {
  const _FromOwner();
}

/// [event] happened to the file of [id]: read from another process, or,
/// for the change writer [by] sent, written or failed.
final class _Happened extends _FromOwner {
  const _Happened(this.id, this.event, {this.by});

  final String id;
  final StudioFileEvent event;
  final int? by;
}

/// The folder's sound library now reads as [library].
final class _LibraryRead extends _FromOwner {
  const _LibraryRead(this.library);

  final SoundLibrary library;
}

/// Something is wrong with the file of [id], [error], which left nothing of
/// it to read when it is [lost].
final class _Broken extends _FromOwner {
  const _Broken(this.id, this.error) : lost = null;

  _Broken.of(this.id, StudioFileException problem)
    : error = problem.message,
      lost = problem.problem.isLost && StudioStore.exists(problem.path)
          ? StudioFileBroken(
              problem.summary,
              backup: StudioBackup(problem.path).made,
            )
          : null;

  final String id;
  final String error;
  final StudioFileBroken? lost;
}

/// The copy writer [by] [asked] for was kept, or could not be.
final class _Kept extends _FromOwner {
  const _Kept(this.by, this.asked);

  final int by;
  final int asked;
}

/// The repair of the file of [id] writer [by] [asked] for was done, or was
/// not, for [failure].
final class _Repaired extends _FromOwner {
  const _Repaired(this.id, this.by, this.asked, {this.failure});

  final String id;
  final int by;
  final int asked;
  final String? failure;
}

/// The library change writer [by] [asked] for was written, or was not, for
/// [failure].
final class _Shared extends _FromOwner {
  const _Shared(this.by, this.asked, {this.failure});

  final int by;
  final int asked;
  final String? failure;
}

/// The take writer [by] [asked] to measure is [sound].
final class _Measured extends _FromOwner {
  const _Measured(this.by, this.asked, this.sound);

  final int by;
  final int asked;
  final StudioSound sound;
}

/// The take writer [by] [asked] to measure could not be measured, for
/// [reason]: a file that is no WAV ([format]), or another failure.
final class _MeasureFailed extends _FromOwner {
  const _MeasureFailed(
    this.by,
    this.asked,
    this.reason, {
    required this.format,
  });

  final int by;
  final int asked;
  final String reason;
  final bool format;
}
