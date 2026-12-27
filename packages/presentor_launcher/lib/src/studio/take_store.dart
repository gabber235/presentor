import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";
import "package:presentor/takes.dart";

/// A take in a [TakeStore], as a list shows it.
@immutable
class TakeEntry {
  /// Lists the take [id].
  const TakeEntry({
    required this.id,
    this.started,
    this.length,
    this.visits = 0,
    this.bytes = 0,
    this.isWhole = true,
    this.isRecording = false,
  });

  /// The id of the take.
  final String id;

  /// When the performance began, or null when the take cannot be read.
  final DateTime? started;

  /// How long the performance lasted, or null when the take cannot be read.
  final Duration? length;

  /// How many visits it has.
  final int visits;

  /// How large it is with the code, assets and sounds it plays, which takes
  /// share where they are the same.
  final int bytes;

  /// Whether it was recorded to its end and reads back undamaged.
  final bool isWhole;

  /// Whether it is being recorded right now, here or in another Studio.
  final bool isRecording;
}

/// A take read from a [TakeStore] with the edits made to it.
@immutable
class StoredTake {
  /// The [take] with the edits of [branch].
  const StoredTake({
    required this.take,
    required this.branch,
    this.problems = const [],
    this.audioFolders,
    this.sourceRoot,
    this.currentDefinition = true,
  });

  /// The recording, which never changes.
  final PerformanceTake take;

  /// The edits made to it.
  final TakeBranch branch;

  /// What was wrong with its files.
  final List<TakeProblem> problems;

  /// Sources pinned beside the take, independent of the current library.
  final AudioFolders? audioFolders;

  /// The verified code and assets of the original performance.
  final String? sourceRoot;

  /// Whether this executable's workspace matches the archived definition.
  final bool currentDefinition;

  /// Whether part of the performance is lost or unsure.
  bool get isDamaged => problems.any((problem) => problem.isDamage);
}

/// A take could not be kept, read or changed, for a reason to show.
class TakeStoreException implements Exception {
  /// Fails for the reason [message].
  const TakeStoreException(this.message);

  /// Why.
  final String message;

  @override
  String toString() => message;
}

/// The edits of a take were saved by someone else since they were read.
class TakeEditConflict extends TakeStoreException {
  /// The edits now have [revision].
  const TakeEditConflict(this.revision)
    : super("The edits were changed somewhere else since they were opened");

  /// The revision that is kept now.
  final int revision;
}

/// Where the takes of one talk are kept: outside the talks folder, since a
/// performance holds what people said and did. Nothing is there until the
/// presenter records a take.
///
/// It holds nothing open but the takes being recorded, so it outlives the
/// studio session that gave it.
abstract interface class TakeStore {
  /// The takes, newest first.
  Future<List<TakeEntry>> list();

  /// Whether a writer still holds the lock on this recording.
  bool isWriting(String id);

  /// Begins to keep the take of [manifest]. What is recorded is written in
  /// short batches, each whole or not there, so a crash costs about the last
  /// second. The sink's `close` throws a [TakeStoreException] when something
  /// could not be written.
  TakeSink begin(TakeManifest manifest);

  /// Reads the take [id] and its edits.
  ///
  /// Throws a [TakeStoreException] when the recording cannot be read or goes
  /// on still. Edits
  /// that cannot be read are a problem of the take, and are kept beside it
  /// once new ones are saved.
  Future<StoredTake> open(String id);

  /// Saves [branch] over the edits with the revision [over].
  ///
  /// Throws a [TakeEditConflict] when those are not the ones kept now, or
  /// [branch] is no later version of them, and a [TakeStoreException] when
  /// they are not on disk for another reason.
  Future<void> saveEdits(TakeBranch branch, {required int over});

  /// Removes the take [id] and its edits for good.
  ///
  /// Throws a [TakeStoreException] when it is still there, such as while it
  /// is being recorded.
  Future<void> delete(String id);
}
