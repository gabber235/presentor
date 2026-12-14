import "dart:async";
import "dart:io";
import "dart:isolate";

import "package:flutter/foundation.dart";
import "package:flutter/scheduler.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_studio/presentor_studio.dart";

/// Follows and writes the studio file of each talk in [files], by talk id,
/// with one owner per file: one [StudioStore] that reads what other
/// processes write, such as `presentor studio set` or a git checkout, and
/// writes what the studio edits, in one order.
///
/// Each talk's [FollowedStudio.live] is the layer its file holds (its
/// settings and clips, so a changed gain of a clip arrives as well as a
/// changed hold), changed within a frame of another process writing or
/// replacing the file. Its [FollowedStudio.writer] opens a writer for a
/// studio session: its edits go to the same store, and what they did comes
/// back in the order of everything that happened to the file
/// ([StudioFile.events]), so the studio never takes its own edit for
/// another process's change, and no version of the file is needed.
///
/// The stores live in one background isolate, so a read or a write that
/// waits for another writer's lock never stalls a frame; with [background]
/// false they live on this isolate instead, for tests, which also [look]
/// by hand. Until a file's first read arrives, a talk shows its value in
/// [start], such as the layer its build carries. A talk without a file
/// plays its code, and picks the file up once it appears; the first edit
/// of a session makes it, or brings an older one up to date. A file the
/// store cannot read, such as one of a newer schema, is told once in the
/// log with its fix, and opened again only once it changes.
Map<String, FollowedStudio> followStudios(
  Map<String, String> files, {
  Map<String, StudioLayer> start = const {},
}) => StudioFiles(files, start: start).followed;

/// The owner of the studio files of the talks the launcher shows, as
/// [followStudios] describes it.
class StudioFiles {
  /// Follows [files], by talk id, each showing its layer in [start] until
  /// its file is read, looking every [every]; in a background isolate
  /// unless [background] is false, and then only when told to ([look])
  /// with no [every].
  StudioFiles(
    Map<String, String> files, {
    Map<String, StudioLayer> start = const {},
    bool background = true,
    Duration? every = const Duration(milliseconds: 16),
  }) : _files = files,
       _live = {
         for (final id in files.keys)
           id: ValueNotifier(start[id] ?? StudioLayer.none),
       } {
    if (files.isEmpty) return;
    if (!background) {
      final owner = _Owner(
        files,
        (message) => scheduleMicrotask(() => _receive(message)),
      );
      _owner = owner;
      _post = (message) => scheduleMicrotask(() => owner.handle(message));
      if (every != null) _timer = Timer.periodic(every, (_) => owner.look());
      owner.look();
      return;
    }
    final port = ReceivePort()..listen(_receive);
    _port = port;
    unawaited(
      Isolate.spawn(_run, (
        port.sendPort,
        files,
        every ?? 16.ms,
      )).then((isolate) => _isolate = isolate),
    );
  }

  final Map<String, String> _files;
  final Map<String, ValueNotifier<StudioLayer>> _live;
  final _writers = <int, _Writer>{};
  final _waiting = <Object>[];
  void Function(Object message)? _post;
  _Owner? _owner;
  ReceivePort? _port;
  Isolate? _isolate;
  Timer? _timer;
  int _made = 0;

  /// Every talk's file, followed.
  Map<String, FollowedStudio> get followed => {
    for (final MapEntry(key: id, value: live) in _live.entries)
      id: FollowedStudio(live, writer: () => _open(id)),
  };

  /// How many writers of the files are open, for tests.
  @visibleForTesting
  int get writers => _writers.length;

  /// Looks at every file now, as the owner does every frame: for tests of
  /// files followed on this isolate.
  @visibleForTesting
  void look() => _owner?.look();

  /// Stops following and writing every file, and closes their stores.
  void dispose() {
    _timer?.cancel();
    _owner?.close();
    _port?.close();
    _isolate?.kill();
    for (final writer in [..._writers.values]) {
      unawaited(writer.close());
    }
  }

  StudioFile _open(String id) {
    final number = _made++;
    return _writers[number] = _Writer(
      File(_files[id]!).parent.path,
      send: (change, folder) => _send(("apply", id, number, change, folder)),
      closed: () => _writers.remove(number),
      talk: id,
      number: number,
    );
  }

  void _send(Object message) {
    final post = _post;
    if (post == null) {
      _waiting.add(message);
      return;
    }
    post(message);
  }

  void _receive(Object? message) {
    switch (message) {
      case final SendPort port:
        _post = port.send;
        _waiting
          ..forEach(port.send)
          ..clear();
      case ("read", final String id, final StudioLayer layer):
        _show(id, layer);
        for (final writer in _writersOf(id)) {
          writer.tell(StudioFileRead(layer));
        }
      case ("wrote", final String id, final int by, final AppliedChange done):
        _show(id, done.layer);
        for (final writer in _writersOf(id)) {
          writer.tell(
            writer.number == by
                ? StudioFileWrote(done)
                : StudioFileRead(done.layer),
          );
        }
      case ("failed", final String _, final int by, final String reason):
        _writers[by]?.tell(StudioFileFailed(reason));
      case ("error", final String id, final String error):
        debugPrint("studio: $id: $error");
    }
  }

  Iterable<_Writer> _writersOf(String id) =>
      [..._writers.values].where((writer) => writer.talk == id);

  void _show(String id, StudioLayer layer) {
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
void _run((SendPort, Map<String, String>, Duration) job) {
  final (out, files, every) = job;
  final port = ReceivePort();
  out.send(port.sendPort);
  final owner = _Owner(files, out.send);
  port.listen((message) => owner.handle(message!));
  owner.look();
  Timer.periodic(every, (_) => owner.look());
}

/// The one store of each talk's file, which reads it and writes it.
class _Owner {
  _Owner(Map<String, String> files, this.send)
    : _paths = files,
      _stores = {
        for (final MapEntry(key: id, value: path) in files.entries)
          id: StudioStore.open(path),
      } {
    for (final MapEntry(key: id, value: store) in _stores.entries) {
      if (store.error case final error?) send(("error", id, error.message));
    }
  }

  final Map<String, String> _paths;
  final Map<String, StudioStore> _stores;
  final _made = <String>{};
  final _sent = <String, StudioLayer>{};
  final void Function(Object message) send;

  /// Reads every file that changed since the last look, and sends each
  /// layer that changed.
  void look() {
    for (final MapEntry(key: id, value: store) in _stores.entries) {
      try {
        store.refresh();
      } on StudioFileException catch (error) {
        send(("error", id, error.message));
      } on Object catch (error) {
        send(("error", id, "$error"));
      }
      if (store.error != null) continue;
      final layer = store.layer;
      if (_sent[id] == layer) continue;
      _sent[id] = layer;
      send(("read", id, layer));
    }
  }

  /// Writes a change sent to it, and sends back what it did, or why not.
  void handle(Object message) {
    if (message case (
      "apply",
      final String id,
      final int by,
      final StudioChange change,
      final String folder,
    )) {
      try {
        final applied = _writable(id).apply(change, folder: folder);
        _sent[id] = applied.layer;
        send(("wrote", id, by, applied));
      } on StudioFileException catch (error) {
        send(("failed", id, by, error.message));
      } on Object catch (error) {
        send(("failed", id, by, "$error"));
      }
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
  }
}

/// A writer of one talk's file for one studio session: its edits go to
/// the talk's owner, and what happened to the file comes back on
/// [events].
class _Writer implements StudioFile {
  _Writer(
    this.folder, {
    required this.talk,
    required this.number,
    required void Function(StudioChange change, String folder) send,
    required void Function() closed,
  }) : _sendChange = send,
       _closed = closed;

  @override
  final String folder;

  /// The talk's id.
  final String talk;

  final void Function(StudioChange change, String folder) _sendChange;
  final void Function() _closed;
  final _events = StreamController<StudioFileEvent>.broadcast(sync: true);

  /// The number of the writer among those the owner opened.
  final int number;

  @override
  Stream<StudioFileEvent> get events => _events.stream;

  /// Tells the session [event].
  void tell(StudioFileEvent event) {
    if (_events.isClosed) return;
    _events.add(event);
  }

  @override
  void apply(StudioChange change) => _sendChange(change, folder);

  String get _takes => "$folder/build/studio_takes";

  @override
  void discardTake(String path) {
    final file = File(path);
    if (!file.path.startsWith(_takes) || !file.existsSync()) return;
    file.deleteSync();
  }

  @override
  StudioSound measure(String path, {required String name}) =>
      File(path).measuredWav(name: name);

  @override
  String takePath() {
    Directory(_takes).createSync(recursive: true);
    return "$_takes/take_${DateTime.now().millisecondsSinceEpoch}.wav";
  }

  @override
  Future<void> close() async {
    _closed();
    unawaited(_events.close());
  }
}
