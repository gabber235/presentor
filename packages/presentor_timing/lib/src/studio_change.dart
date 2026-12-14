import "package:meta/meta.dart";
import "package:presentor_timing/src/studio_clip.dart";
import "package:presentor_timing/src/studio_setting.dart";

/// One edit of a talk's studio file, written in one transaction: [cells]
/// to their value, or back to the code where the value is null, and
/// [clips] by id to the clip, or removed where it is null. [audio] gives,
/// by sound hash, the audio file a new sound of a clip is copied from.
///
/// A change can hold only where the file still holds what it expects:
/// [cellsWere] and [clipsWere] name, for some of its cells and clips, the
/// value the file must hold for that one to be written. The undo of a
/// change expects what the change wrote, so an undo never writes over what
/// another process changed since.
@immutable
class StudioChange {
  /// Creates a change of [cells], [clips] and the [audio] they need, each
  /// cell in [cellsWere] and clip in [clipsWere] written only where the
  /// file holds the value given there.
  const StudioChange({
    this.cells = const {},
    this.clips = const {},
    this.audio = const {},
    this.cellsWere = const {},
    this.clipsWere = const {},
  });

  /// The settings to write, by cell; a null value unsets the cell.
  final Map<StudioCell, Object?> cells;

  /// The clips to write, by id; a null clip removes it.
  final Map<String, StudioClip?> clips;

  /// The audio file of each new sound, by its hash.
  final Map<String, String> audio;

  /// What the file must hold for a cell of [cells] to be written, for the
  /// cells named; null is a cell the file does not set.
  final Map<StudioCell, Object?> cellsWere;

  /// What the file must hold for a clip of [clips] to be written, for the
  /// ids named; null is an id the file has no clip of.
  final Map<String, StudioClip?> clipsWere;

  /// Whether the change changes nothing.
  bool get isEmpty => cells.isEmpty && clips.isEmpty;
}

/// What writing a [StudioChange] did: the [layer] the file holds after it,
/// the change that [undo]es what it wrote, and what it [skipped] since the
/// file no longer held what the change expected there.
@immutable
class AppliedChange {
  /// What a change did.
  const AppliedChange({
    required this.layer,
    required this.undo,
    this.skipped = const StudioChange(),
  });

  /// The layer the file holds after the change.
  final StudioLayer layer;

  /// Writes back what the change replaced, where the file still holds what
  /// the change wrote.
  final StudioChange undo;

  /// The cells and clips of the change it did not write.
  final StudioChange skipped;
}
