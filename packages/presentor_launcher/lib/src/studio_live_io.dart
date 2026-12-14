import "dart:async";
import "dart:isolate";

import "package:flutter/foundation.dart";
import "package:flutter/scheduler.dart";
import "package:presentor/presentor.dart";
import "package:presentor_studio/presentor_studio.dart";

/// Follows the studio file of each talk in [files], by talk id, and gives
/// the studio layer of each as it is now (its settings and clips, so a
/// changed gain of a clip arrives as well as a changed hold), with the
/// version of the file it was read at ([StudioSnapshot]), changed within a
/// frame of another process writing or replacing the file, such as
/// `presentor studio set` or a git checkout. The version tells a late read
/// of an older write from a newer one, so the studio never takes the echo
/// of its own edit for another process's change.
///
/// One background isolate follows every file with its store
/// ([StudioStore.changes]), so a read that waits for a writer's lock never
/// stalls a frame. Until a file's first read arrives, a talk shows its
/// value in [start], such as the layer its build carries. A talk without
/// a file plays its code, and picks the file up once it appears. A file the
/// store cannot read, such as one of a newer schema, is told once in the
/// log with its fix, and opened again only once it changes.
Map<String, ValueListenable<StudioSnapshot>> followStudios(
  Map<String, String> files, {
  Map<String, StudioLayer> start = const {},
}) {
  if (files.isEmpty) return const {};
  final notifiers = {
    for (final id in files.keys)
      id: ValueNotifier(StudioSnapshot(start[id] ?? StudioLayer.none)),
  };
  final port = ReceivePort()
    ..listen((message) {
      switch (message) {
        case (final String id, final StudioSnapshot snapshot):
          _apply(id, notifiers[id]!, snapshot);
        case (final String id, final String error):
          debugPrint("studio: $id: $error");
      }
    });
  unawaited(Isolate.spawn(_follow, (port.sendPort, files)));
  return notifiers;
}

void _apply(
  String id,
  ValueNotifier<StudioSnapshot> notifier,
  StudioSnapshot value,
) {
  if (notifier.value == value) return;
  final arrived = DateTime.now();
  final watch = Stopwatch()..start();
  notifier.value = value;
  if (!kDebugMode) return;
  SchedulerBinding.instance.addPostFrameCallback((_) {
    debugPrint(
      "studio: $id changed at ${arrived.toIso8601String()}; the frame that "
      "plays it ended ${watch.elapsedMicroseconds / 1000} ms later",
    );
  });
}

/// The isolate: opens each file without making it, sends its layer,
/// then forwards what its store's [StudioStore.changes] gives.
void _follow((SendPort, Map<String, String>) job) {
  final (out, files) = job;
  for (final MapEntry(key: id, value: path) in files.entries) {
    final store = StudioStore.open(path);
    if (store.error == null) out.send((id, store.snapshot));
    store.changes().listen(
      (snapshot) => out.send((id, snapshot)),
      onError: (Object error) => out.send((
        id,
        error is StudioFileException ? error.message : "$error",
      )),
    );
  }
}
