import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/studio/studio_folder.dart";
import "package:presentor_cli/src/studio/studio_notes.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";

/// The commands of the notes a presenter leaves on a talk.
extension StudioNoteCommands on StudioFolder {
  StudioNote _note(StudioHeld held, String note) =>
      held.rows.note(note) ??
      (throw FormatException(
        "The talk has no note $note; its notes are "
        "${held.rows.notes.isEmpty ? "none" : held.rows.notes.map((note) => note.id).join(", ")}",
      ));

  /// Lists what the presenter asks for on the timeline.
  Future<void> notes(List<String> arguments) async {
    final id = arguments.first;
    final talk = this.talk(id);
    final rows = talk.readStudio((store) => store.rows);
    final library = this.library;
    final out = await timeline([id]);
    final notes = StudioNotes(id, rows, out.json, library);
    if (arguments.contains("--json")) {
      stdout.writeln(const JsonEncoder.withIndent("  ").convert(notes));
      return;
    }
    stdout.write(notes);
  }

  /// Answers the note [note] with the sounds [words] name.
  Future<void> noteOffer(String id, String note, List<String> words) async {
    final talk = this.talk(id);
    final library = this.library;
    final offer = parseNoteOffer(words);
    final sounds = [for (final word in offer.sounds) library.named(word)];
    talk.upgradeStudio();
    update(
      talk,
      folder: talk.package.path,
      (held) => held.rows.offering(
        _note(held, note),
        sounds,
        library: library,
        audio: (sound) => p.join(folder.libraryFolder, sound.file),
        reply: offer.reply,
      ),
      said: (_) => [
        "Note $note plays ${sounds.first.name} now, for the presenter to "
            "check"
            "${sounds.length == 1 ? "" : "; ${sounds.skip(1).map((sound) => sound.name).join(" and ")} can be tried too"}.",
      ],
    );
  }

  /// Writes the fields [words] name of the note [note], or with [whole] the
  /// note in place of the one there.
  void noteWrite(
    String id,
    String note,
    List<String> words, {
    required bool whole,
  }) {
    final talk = this.talk(id)..upgradeStudio();
    update(talk, (held) {
      final fields = parseNoteFields(words);
      final row = StudioNote.ofRow({
        if (!whole) ..._note(held, note).toRow(),
        ...fields,
        NoteField.id.columnName: note,
      }).toRow();
      return StudioChange([
        if (whole)
          RowEdit(StudioTable.notes, [note], row)
        else
          RowEdit.patch(
            StudioTable.notes,
            [note],
            {for (final column in fields.keys) column: row[column]},
          ),
      ]);
    }, said: (_) => ["Wrote the note $note."]);
  }

  /// Removes the notes [notes], which are done.
  void noteDone(String id, List<String> notes) {
    final talk = this.talk(id)..upgradeStudio();
    update(
      talk,
      (held) {
        for (final note in notes) {
          final isOpen = held.rows.conflicts.any(
            (conflict) =>
                conflict.table == StudioTable.notes.name &&
                conflict.key.first == note,
          );
          if (!isOpen && !held.rows.holds(StudioTable.notes, [note])) {
            _note(held, note);
          }
        }
        return StudioChange([
          for (final note in notes) RowEdit(StudioTable.notes, [note], null),
        ]);
      },
      said: (applied) => [
        "Done: ${notes.map((note) => "note $note").join(", ")}. "
            "${applied.rows.notes.length} left.",
      ],
    );
  }
}
