import "dart:async";
import "dart:io";

import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";

/// Writes the change [change] works out of what [store] holds
/// ([StudioStore.update]), with the audio it copies into [folder], and says
/// what it wrote, the lines [said] gives of what it did, and which conflicts
/// it settled ([SaySettled]): a command names what it writes, so it settles
/// the conflicts on it.
///
/// Throws the [FormatException] of a change that cannot be worked out, and
/// writes nothing. An edit the file skips, such as a patch of a clip another
/// process removed, is named on stderr after what was written, with
/// exit 1.
void writeStudioChange(
  StudioStore store,
  StudioChange Function(StudioHeld held) change, {
  required Iterable<String> Function(AppliedChange applied) said,
  String? folder,
}) {
  final applied = store.update(
    (held) => change(held).settlingIn(held.rows),
    folder: folder,
  );
  said(applied).forEach(stdout.writeln);
  applied.saySettled();
  final skipped = applied.skipped.edits;
  if (skipped.isEmpty) return;
  stderr.writeln(
    "Skipped ${[for (final edit in skipped) "the ${edit.table.name} row ${edit.key.join(" ")}"].join(", ")}. "
    "The file changed before this edit could be saved.",
  );
  throw const CommandException.reported(1);
}

/// Runs [change], a command that writes studio data. One it refuses with a
/// [FormatException] says why, writes nothing and exits with 64.
Future<void> refusing(FutureOr<void> Function() change) async {
  try {
    await change();
  } on FormatException catch (error) {
    stderr.writeln("${error.message}\nNothing was written.");
    throw const CommandException.reported(64);
  }
}

/// Saying which conflicts of a git merge a change settled, so no version is
/// lost without a word.
extension SaySettled on AppliedChange {
  /// Says every conflict it settled, with the versions there were.
  void saySettled() {
    for (final conflict in settled) {
      stdout
        ..writeln("Saved the choice for ${conflict.label}.")
        ..writeln("  ours   ${conflict.show(conflict.ours)}")
        ..writeln("  theirs ${conflict.show(conflict.theirs)}");
      for (final side in conflict.more) {
        stdout.writeln("  other  ${conflict.show(side)}");
      }
    }
  }
}

/// What a change wrote of the clips.
extension WroteClip on AppliedChange {
  /// Whether the change wrote the clip of [id], rather than skip it.
  bool wroteClip(String id) =>
      !skipped.edits.any((edit) => edit.writes(StudioTable.clips, [id]));
}
