import "dart:convert";

import "package:flutter/foundation.dart";
import "package:presentor/src/core/signal.dart";
import "package:presentor/src/platform/settings_folder.dart";
import "package:presentor/src/recovery/recovery_files.dart";
import "package:presentor/src/recovery/saved_signal.dart";
import "package:presentor/src/script/script_event.dart";
import "package:presentor/src/script/script_player.dart";

/// The folder on this computer for what live talks save, or null where
/// nothing is kept: on the web and under `flutter test`.
String? get userRecoveryFolder => switch (userSettingsFolder) {
  null => null,
  final folder => "$folder/recovery",
};

/// Why values were not restored or saved.
class RecoveryProblem {
  /// Creates a problem with [file].
  const RecoveryProblem(
    this.message, {
    required this.file,
    required this.isHolding,
    this.cause,
  });

  /// What is wrong, for the presenter.
  final String message;

  /// The file it is about, which is left as it was found.
  final String file;

  /// Whether nothing is saved until [ScriptRecovery.startFresh], because
  /// saving would replace something this talk did not write or cannot read.
  /// Otherwise the next change tries again.
  final bool isHolding;

  /// What was thrown, if anything.
  final Object? cause;

  @override
  String toString() => "$message ($file)${cause == null ? "" : ": $cause"}";
}

/// Keeps chosen signals of a [ScriptPlayer] in a file, so a talk that starts
/// again goes on with them.
///
/// Only a decision (`act`) that is made for the first time and writes one of
/// the signals saves them, all together as they are at that moment. Seeking,
/// repeating the record and bindings never do. A value set outside the
/// scripts is saved along with the next such decision.
///
/// It saves values, not what was playing: nothing starts again on its own.
class ScriptRecovery {
  /// Gives [saved] the values that [deck] had when it last ran, and saves
  /// them from now on, until [dispose].
  ///
  /// Do this before [player] plays anything, so that seeking to the start
  /// comes back to the restored values. No script event is told. Either every
  /// saved value fits and is restored, or none is and [problem] says why.
  ///
  /// The [deck] is a name that no other talk uses and that stays the same.
  /// The [folder] is usually [userRecoveryFolder]; null, for a rehearsal or a
  /// preview, reads and saves nothing.
  ScriptRecovery.restore(
    this.player, {
    required this.deck,
    required Iterable<SavedSignal<Object?>> saved,
    required String? folder,
  }) : saved = List.unmodifiable(saved),
       file = folder == null ? null : "$folder/${_fileName(deck)}.json" {
    _check();
    _restore();
    _stopListening = player.listen(_onEvent);
  }

  static const _format = 1;

  /// The player whose decisions are saved.
  final ScriptPlayer player;

  /// The name of the talk the values belong to.
  final String deck;

  /// What is saved.
  final List<SavedSignal<Object?>> saved;

  /// Where it is saved, or null for nowhere.
  final String? file;

  late final Set<Signal> _signals = {for (final entry in saved) entry.signal};
  late final void Function() _stopListening;
  final _problem = ValueNotifier<RecoveryProblem?>(null);

  /// Saved values this version of the talk has no signal for.
  var _unclaimed = <String, Object?>{};

  /// What the file holds as far as this recovery knows.
  String? _known;
  bool _isDisposed = false;

  /// The signals that are saved, such as for the `keep` of
  /// [ScriptParking.resume].
  Set<Signal> get signals => Set.unmodifiable(_signals);

  /// What keeps values from being restored or saved now, or null.
  ValueListenable<RecoveryProblem?> get problem => _problem;

  /// Leaves behind what could not be restored: renames the file so it is
  /// kept, and saves the present values in its place.
  ///
  /// Returns the new name of the old file, or null when none was moved. Does
  /// nothing unless the [problem] is holding.
  String? startFresh() {
    if (_isDisposed) throw StateError("This recovery is disposed");
    final file = this.file;
    if (file == null || !_isHolding) return null;
    final String? kept;
    try {
      kept = setAsideSaved(file);
    } on Exception catch (error) {
      _tell("The old values cannot be set aside", error, isHolding: true);
      return null;
    }
    _known = null;
    _unclaimed = {};
    _problem.value = null;
    _save(file);
    return kept;
  }

  /// Stops saving. What was saved stays, for the next time.
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _stopListening();
    _problem.dispose();
  }

  bool get _isHolding => _problem.value?.isHolding ?? false;

  static String _fileName(String deck) =>
      Uri.encodeComponent(deck).replaceAll("*", "%2A");

  void _check() {
    if (deck.isEmpty) throw ArgumentError.value(deck, "deck", "Is empty");
    if (player.now != Duration.zero || player.runs.isNotEmpty) {
      throw StateError("Restore before the player plays anything");
    }
    final keys = <String>{};
    final seen = <Signal>{};
    for (final SavedSignal(:key, :signal) in saved) {
      if (!keys.add(key)) throw ArgumentError.value(key, "saved", "Used twice");
      if (!seen.add(signal)) {
        throw ArgumentError.value(key, "saved", "Its signal has two keys");
      }
      if (player.signals.signalData(signal) is! ReactiveSignalData) continue;
      throw ArgumentError.value(
        key,
        "saved",
        "Follows from other signals; save those instead",
      );
    }
  }

  void _restore() {
    final file = this.file;
    if (file == null) return;
    try {
      final text = readSaved(file);
      if (text == null) return;
      final fields = _fieldsOf(jsonDecode(text));
      player.signals.publish({
        for (final entry in saved)
          if (fields.containsKey(entry.key))
            entry.signal: _load(entry, fields[entry.key]),
      });
      _known = text;
      _unclaimed = {...fields}
        ..removeWhere((key, _) => saved.any((entry) => entry.key == key));
    } on Object catch (error) {
      _tell("The saved values cannot be restored", error, isHolding: true);
    }
  }

  Map<String, Object?> _fieldsOf(Object? json) {
    if (json case {
      "format": final int format,
      "deck": final String owner,
      "fields": final Map<String, Object?> fields,
    }) {
      if (format != _format) {
        throw FormatException("Saved in format $format instead of $_format");
      }
      if (owner == deck) return fields;
      throw FormatException('Saved by another talk, "$owner"');
    }
    throw const FormatException("Not a file with saved values");
  }

  static SignalData _load(SavedSignal<Object?> entry, Object? json) {
    try {
      return entry.load(json);
    } on Object catch (error) {
      throw FormatException('"${entry.key}" cannot be read: $error');
    }
  }

  void _onEvent(ScriptEvent event) {
    if (event.isReplay) return;
    if (event is ScriptMotionStarted &&
        _signals.contains(event.script.signal)) {
      throw StateError(
        "${event.id} moves a saved signal, which would save a value halfway. "
        "Write it in an act, and move another signal for the picture",
      );
    }
    if (event is! ScriptDecided) return;
    if (!event.writes.keys.any(_signals.contains)) return;
    if (file case final file? when !_isHolding) _save(file);
  }

  void _save(String file) {
    try {
      final text = const JsonEncoder.withIndent("  ").convert({
        "format": _format,
        "deck": deck,
        "fields": {
          ..._unclaimed,
          for (final entry in saved) entry.key: entry.save(player.signals),
        },
      });
      if (text != _known) {
        if (!_isOurs(file)) return;
        replaceSaved(file, text);
        _known = text;
      }
      _problem.value = null;
    } on Object catch (error) {
      _tell("The values cannot be saved", error, isHolding: false);
    }
  }

  /// Whether the file at [file] is gone or still as this recovery left it.
  bool _isOurs(String file) {
    Object? cause;
    try {
      final present = readSaved(file);
      if (present == null || present == _known) return true;
    } on Exception catch (error) {
      cause = error;
    }
    _tell("Something else changed the saved values", cause, isHolding: true);
    return false;
  }

  void _tell(String message, Object? cause, {required bool isHolding}) {
    final problem = RecoveryProblem(
      message,
      file: file!,
      isHolding: isHolding,
      cause: cause,
    );
    debugPrint("Presentor: $problem");
    _problem.value = problem;
  }
}
