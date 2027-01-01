import "package:presentor/takes.dart";
import "package:presentor_launcher/src/studio/take_store.dart";

/// The edits of one open take on their way to its [TakeStore], saved one
/// version after the other.
///
/// It belongs to that take alone, so what it still has to save never lands on
/// a take opened after it. A version that could not be saved stays here, with
/// the [problem], until it is saved or discarded.
class TakeEditQueue {
  /// Saves changes of [opened], the version [store] holds now. [onChanged]
  /// hears that the state changed and [onConflict] that someone else saved
  /// another version since, which it shows in place of this one.
  TakeEditQueue(
    this.store,
    TakeBranch opened, {
    required this.onChanged,
    required this.onConflict,
  }) : _branch = opened,
       _saved = opened;

  /// Where the edits are kept.
  final TakeStore store;

  /// Hears that something was saved or was not.
  final void Function() onChanged;

  /// Deals with the version of someone else.
  final Future<void> Function() onConflict;

  TakeBranch _branch;
  TakeBranch _saved;
  Future<void>? _saving;
  String? _problem;

  /// The version with every change.
  TakeBranch get branch => _branch;

  /// The last version that is on disk.
  TakeBranch get saved => _saved;

  /// Whether every change is on disk.
  bool get isSaved => identical(_branch, _saved);

  /// Why the changes are not on disk, or null while nothing went wrong.
  String? get problem => _problem;

  /// Has [next] take the place of [branch] and saves it.
  void change(TakeBranch next) {
    _branch = next;
    save();
  }

  /// Goes back to the version on disk.
  void discard() {
    _branch = _saved;
    _problem = null;
  }

  /// Saves what is not saved yet, once more after a [problem].
  Future<void> save() {
    if (_saving case final saving?) return saving;
    if (isSaved) return Future.value();
    _problem = null;
    return _saving = _save();
  }

  /// Waits until nothing is being written.
  Future<void> get idle => _saving ?? Future.value();

  Future<void> _save() async {
    try {
      while (!isSaved) {
        final sent = _branch;
        await store.saveEdits(sent, over: _saved.revision);
        _saved = sent;
      }
    } on TakeEditConflict {
      await _yield();
    } on Exception catch (error) {
      _problem = "$error";
    } finally {
      _saving = null;
    }
    onChanged();
  }

  Future<void> _yield() async {
    try {
      await onConflict();
    } on Exception catch (error) {
      _problem = "$error";
    }
  }
}
