import "dart:async";
import "dart:isolate";

import "package:flutter/foundation.dart";
import "package:flutter/scheduler.dart";
import "package:presentor/presentor.dart";
import "package:presentor_studio/presentor_studio.dart";

/// Follows the studio file of each talk in [files], by talk id, and gives
/// the overrides of each as it is now, changed within a frame of another
/// process writing or replacing the file, such as `presentor studio set`
/// or a git checkout.
///
/// One background isolate opens and polls every file ([StudioStore]), so a
/// read that waits for a writer's lock never stalls a frame. Until a file's
/// first read arrives, a talk shows its value in [start], such as the
/// settings its build carries. A talk without a file plays its code, and
/// picks the file up once it appears. A file the store cannot read, such as
/// one of a newer schema, is reported once in the log and tried again when
/// it changes.
Map<String, ValueListenable<Overrides>> followStudios(
  Map<String, String> files, {
  Map<String, Overrides> start = const {},
}) {
  if (files.isEmpty) return const {};
  final notifiers = {
    for (final id in files.keys) id: ValueNotifier(start[id] ?? Overrides.none),
  };
  final port = ReceivePort()
    ..listen((message) {
      switch (message) {
        case (final String id, final Overrides overrides):
          _apply(id, notifiers[id]!, overrides);
        case (final String id, final String error):
          debugPrint("studio: $id: $error");
      }
    });
  unawaited(Isolate.spawn(_follow, (port.sendPort, files)));
  return notifiers;
}

void _apply(String id, ValueNotifier<Overrides> notifier, Overrides value) {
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

/// How often the isolate looks at each file: about once a frame.
const _every = Duration(milliseconds: 16);

/// The isolate: opens each file without making it, sends its overrides,
/// then sends them again each time they change.
void _follow((SendPort, Map<String, String>) job) {
  final (out, files) = job;
  final stores = <String, StudioStore>{};
  final failed = <String, String>{};
  void look(String id) {
    try {
      final store = stores[id];
      if (store == null) {
        final opened = StudioStore.open(files[id]!);
        stores[id] = opened;
        failed.remove(id);
        out.send((id, opened.overrides));
        return;
      }
      if (store.refresh()) out.send((id, store.overrides));
    } on Object catch (error) {
      final text = "$error";
      if (failed[id] == text) return;
      failed[id] = text;
      out.send((id, text));
    }
  }

  Timer.periodic(_every, (_) => files.keys.forEach(look));
  files.keys.forEach(look);
}
