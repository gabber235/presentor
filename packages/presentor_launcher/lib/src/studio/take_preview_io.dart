import "dart:async";
import "dart:io";

import "package:flutter/widgets.dart";
import "package:path/path.dart" as p;
import "package:presentor_launcher/src/studio/studio_export_io.dart";
import "package:presentor_launcher/src/studio/studio_export_types.dart";
import "package:presentor_launcher/src/studio/take_preview.dart";
import "package:presentor_launcher/src/studio/take_store.dart";

/// What draws [stored] of the talk [talkId] with its archived code, or null
/// where that cannot run.
TakePreviewRenderer? takePreviewRendererOf(
  TakeStore store,
  StoredTake stored, {
  required String? talkId,
  required String? workspacePath,
}) {
  final folder = takeExportFolder(store, stored.take.id);
  final runner = createStudioExportRunner();
  if (folder == null ||
      stored.sourceRoot == null ||
      talkId == null ||
      workspacePath == null ||
      !runner.supported) {
    return null;
  }
  return ArchivedTakeRenderer(
    runner: runner,
    take: folder,
    talkId: talkId,
    workspacePath: workspacePath,
  );
}

var _sessions = 0;

/// Draws a take by filming it with `presentor deck film --take`, which runs
/// the archived code, and keeps the frames as pictures beside the take: in
/// `preview/`, private like the take, and gone once it closes.
class ArchivedTakeRenderer implements TakePreviewRenderer {
  /// Draws the take in the folder [take] with [runner].
  ArchivedTakeRenderer({
    required this.runner,
    required this.take,
    required this.talkId,
    required this.workspacePath,
  }) : _folder = Directory(
         p.join(
           take,
           "preview",
           "$pid-${DateTime.now().microsecondsSinceEpoch}-${_sessions++}",
         ),
       ) {
    _removeLeftovers();
  }

  /// Runs the film command.
  final StudioExportRunner runner;

  /// The folder of the take.
  final String take;

  /// The talk's package.
  final String talkId;

  /// The talks folder whose command line runs.
  final String workspacePath;

  final Directory _folder;
  var _draws = 0;

  /// How old the pictures of a Studio that never closed get.
  static const leftoverAge = Duration(days: 1);

  void _removeLeftovers() {
    final all = _folder.parent;
    if (!all.existsSync()) return;
    final before = DateTime.now().subtract(leftoverAge);
    try {
      for (final old in all.listSync(followLinks: false)) {
        if (old.statSync().modified.isBefore(before)) unawaited(_remove(old));
      }
    } on FileSystemException catch (error) {
      debugPrint("Studio could not read ${all.path}: ${error.message}");
    }
  }

  @override
  TakePreviewJob draw(TakePreviewRequest request) {
    final folder = Directory(p.join(_folder.path, "${_draws++}"));
    try {
      folder.createSync(recursive: true);
    } on FileSystemException catch (error) {
      throw TakePreviewException(
        "The pictures cannot be kept: ${error.message}",
      );
    }
    return _ArchivedJob(
      request,
      folder,
      runner.start(
        StudioExportRequest(
          talkId: talkId,
          workspacePath: workspacePath,
          outputPath: p.join(folder.path, "film.mkv"),
          fps: TakePreview.fps,
          theme: request.brightness == Brightness.dark
              ? StudioExportTheme.dark
              : StudioExportTheme.light,
          audioLanes: const {},
          range: (start: request.start, end: request.end),
          take: (folder: take, revision: request.revision),
          frames: folder.path,
        ),
      ),
    );
  }

  @override
  Future<void> discard(List<ImageProvider> pictures) async {
    final folders = {
      for (final picture in pictures)
        if (picture is FileImage) picture.file.parent.path,
    };
    for (final folder in folders) {
      await _remove(Directory(folder));
    }
  }

  @override
  Future<void> close() async {
    await _remove(_folder);
    try {
      if (_folder.parent.existsSync()) await _folder.parent.delete();
    } on FileSystemException {
      return;
    }
  }
}

Future<void> _remove(FileSystemEntity entity) async {
  try {
    if (entity.existsSync()) await entity.delete(recursive: true);
  } on FileSystemException {
    debugPrint("Studio could not remove ${entity.path}");
  }
}

class _ArchivedJob implements TakePreviewJob {
  _ArchivedJob(this._request, this._folder, this._job) {
    _pictures.future.ignore();
    _job.events.listen(_onEvent, onDone: () => _fail("Nothing was drawn"));
  }

  final TakePreviewRequest _request;
  final Directory _folder;
  final StudioExportJob _job;
  final _progress = StreamController<String>.broadcast();
  final _pictures = Completer<List<ImageProvider>>();

  @override
  Stream<String> get progress => _progress.stream;

  @override
  Future<List<ImageProvider>> get pictures => _pictures.future;

  void _onEvent(StudioExportEvent event) {
    if (_pictures.isCompleted) return;
    switch (event) {
      case final StudioExportProgress progress:
        _progress.add(takePreviewStatus(progress));
      case StudioExportFailed(:final message):
        _fail(message);
      case StudioExportCancelled():
        _fail("Stopped");
      case StudioExportSucceeded(:final outputPath):
        _finish(outputPath);
    }
  }

  void _finish(String film) {
    try {
      File(film).deleteSync();
      final files = [
        for (var number = 1; number <= _request.count; number++)
          File(p.join(_folder.path, "f${"$number".padLeft(5, "0")}.jpg")),
      ];
      final found = files.where((file) => file.existsSync()).length;
      if (found != files.length) {
        return _fail("The film gave $found of ${files.length} pictures");
      }
      _pictures.complete([for (final file in files) FileImage(file)]);
      unawaited(_progress.close());
    } on FileSystemException catch (error) {
      _fail("The pictures cannot be read: ${error.message}");
    }
  }

  void _fail(String message) {
    if (_pictures.isCompleted) return;
    _pictures.completeError(TakePreviewException(message));
    unawaited(_progress.close());
    unawaited(_removed);
  }

  @override
  Future<void> cancel() async {
    await _job.cancel();
    _fail("Stopped");
    if (!await _isDrawn()) await _removed;
  }

  late final Future<void> _removed = _remove(_folder);

  Future<bool> _isDrawn() =>
      _pictures.future.then((_) => true, onError: (Object _) => false);
}
