part of "studio_controller.dart";

/// The talk as the presenter had it before them at one moment, for an edit
/// that takes them a while: a drag, a text they type, a menu that is open.
///
/// What is changed in [edit] is made from that. Where someone else changed the
/// same thing meanwhile, both stay and the presenter chooses, instead of
/// losing what they never saw. What this studio itself writes in the meantime
/// they did see, so it counts as before them too.
class SeenTalk {
  SeenTalk._(this._studio, this._rows);

  final StudioController _studio;
  StudioRows _rows;

  /// Makes the edits of [make] from the talk as it was.
  T edit<T>(T Function() make) {
    final outer = _studio._madeFrom;
    _studio._madeFrom = this;
    try {
      return make();
    } finally {
      _studio._madeFrom = outer;
    }
  }

  void _took(StudioChange change) =>
      _rows = StudioController._apply(_rows, change);
}

/// What the presenter has before them.
extension StudioSeen on StudioController {
  /// The talk as it is before the presenter now, to hold on to where an edit
  /// begins and use where it ends. An edit made at once needs none.
  SeenTalk get seen {
    final now = SeenTalk._(this, _before);
    _seen.add(WeakReference(now));
    return now;
  }

  /// What an edit made now is made from. A sound that is still being written
  /// with its audio counts, though nothing shows it yet.
  StudioRows get _before => switch (_madeFrom) {
    final seen? => seen._rows,
    null when _pending.every((sent) => sent.change.audio.isEmpty) => _kept,
    null => _pending.fold(
      _file,
      (rows, sent) => StudioController._apply(rows, sent.change),
    ),
  };
}
