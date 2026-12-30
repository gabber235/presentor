import "package:path/path.dart" as p;
import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/deck/deck_report.dart";
import "package:presentor_cli/src/deck/deck_run.dart";
import "package:presentor_cli/src/deck_request.dart";
import "package:presentor_cli/src/studio/studio_change.dart";
import "package:presentor_cli/src/studio/studio_conflicts.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/studio/studio_keys.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";

/// Runs `deck timeline` with the arguments after its name for a talk, with
/// its studio settings, and returns its report.
typedef StudioTimelineRun = Future<DeckReport> Function(List<String> arguments);

/// Runs `presentor deck timeline` with [arguments], headless.
Future<DeckReport> deckTimeline(List<String> arguments) {
  final DeckRequest request;
  try {
    request = DeckRequest.parse(["timeline", ...arguments]);
  } on FormatException catch (error) {
    throw CommandException.usage(error.message);
  }
  return deckRun(request);
}

/// The talks folder the studio commands work in: its talks, its sound
/// library and what a play of a talk reaches.
class StudioFolder {
  /// The studio data of the talks of [folder], played by [timeline].
  const StudioFolder(this.folder, this.timeline);

  /// The talks folder.
  final TalksFolder folder;

  /// Plays a talk without a window.
  final StudioTimelineRun timeline;

  /// The talk with the id [id].
  Talk talk(String id) => folder.known(id);

  /// The folder's sound library, or an empty one where it has none.
  SoundLibrary get library => StudioStore.exists(folder.libraryFile)
      ? folder.readLibrary((store) => store.library)
      : SoundLibrary.none;

  /// The keys a play of the talk [id] reaches.
  Future<StudioKeys> keys(String id) async =>
      StudioKeys.fromTimeline((await timeline([id])).json);

  /// The conflicts a merge left in the studio file of [talk], each with the
  /// commands that resolve it.
  List<PrintedConflict> conflicts(Talk talk) {
    final rows = talk.readStudio((store) => store.rows);
    if (rows.conflicts.isEmpty) return const [];
    final hasTheirs = gitHasTheirs(
      p.dirname(talk.studioFile),
      p.basename(talk.studioFile),
    );
    return [
      for (final conflict in rows.conflicts)
        (
          conflict,
          conflict.commandsIn(
            talk.id,
            p.relative(talk.studioFile),
            rows: rows,
            library: library,
            hasTheirs: hasTheirs,
          ),
        ),
    ];
  }

  /// The studio file of [talk] opened to write, brought up to date first.
  StudioStore writable(Talk talk) => StudioStore.create(talk.studioFile);

  /// Writes the change [change] works out of what the studio file of
  /// [talk] holds, in the same write transaction ([StudioStore.update]),
  /// with the audio it copies into [folder], and says what it wrote
  /// ([writeStudioChange]). So a clip the studio or another command
  /// changed just before is changed from there, never written over. A
  /// change that cannot be worked out, such as a clip that is not there,
  /// throws its [FormatException].
  void update(
    Talk talk,
    StudioChange Function(StudioHeld held) change, {
    required Iterable<String> Function(AppliedChange applied) said,
    String? folder,
  }) {
    final store = writable(talk);
    try {
      writeStudioChange(store, change, said: said, folder: folder);
    } finally {
      store.close();
    }
  }
}
