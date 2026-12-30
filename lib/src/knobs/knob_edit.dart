import "package:collection/collection.dart";
import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";

/// A value as a control or a handle in Studio changes it: what it is now,
/// what the code says, and where a change goes.
///
/// [change] shows at once on the slide, again and again while something is
/// dragged or typed, and [done] keeps the last of it as one step to undo.
/// [set] does both, for a change made in one go. Every piece Studio's own
/// controls are made of takes an edit, such as [KnobSlider], [KnobEntry] and
/// [KnobGrip], and does this by itself.
///
/// A [StudioPanel] gets the edit of all its knobs together
/// ([KnobEdit<KnobValues>]); [EditKnobs.of] gives the edit of one of them.
class KnobEdit<T extends Object> {
  /// Creates the edit of the value that [value] gives, which is [original]
  /// in the code.
  const KnobEdit({
    required this.label,
    required T Function() value,
    required T Function() original,
    required ValueChanged<T> onChange,
    required VoidCallback onDone,
    required VoidCallback onCancel,
    String? Function()? problem,
    this.back = "Back to what the code says",
  }) : _value = value,
       _original = original,
       _onChange = onChange,
       _onDone = onDone,
       _onCancel = onCancel,
       _problem = problem;

  /// What the value is called.
  final String label;

  /// What [reset] does, in words.
  final String back;

  final T Function() _value;
  final T Function() _original;
  final ValueChanged<T> _onChange;
  final VoidCallback _onDone;
  final VoidCallback _onCancel;
  final String? Function()? _problem;

  /// The value now, also in the middle of a change.
  T get value => _value();

  /// The value the code gives.
  T get original => _original();

  /// Whether the value is another than the code gives.
  bool get isChanged => !const DeepCollectionEquality().equals(value, original);

  /// Why the value that is saved is not taken, so that of the code shows, or
  /// null.
  String? get problem => _problem?.call();

  /// Shows [value] without keeping it yet.
  void change(T value) => _onChange(value);

  /// Keeps what was last shown.
  void done() => _onDone();

  /// Puts back what there was before the change.
  void cancel() => _onCancel();

  /// Shows and keeps [value].
  void set(T value) {
    change(value);
    done();
  }

  /// Goes back to what the code gives.
  void reset() => set(original);

  /// The edit of a part of the value, such as the height of a sun, called
  /// [label]: [read] takes it out of the value and [write] puts it back in.
  KnobEdit<P> part<P extends Object>(
    P Function(T value) read,
    T Function(T value, P part) write, {
    String? label,
    String? Function(T value)? problem,
  }) => KnobEdit(
    label: label ?? this.label,
    back: back,
    value: () => read(value),
    original: () => read(original),
    problem: problem == null ? null : () => problem(value),
    onChange: (part) => change(write(value, part)),
    onDone: done,
    onCancel: cancel,
  );
}

/// The edits of the knobs in an edit of several.
extension EditKnobs on KnobEdit<KnobValues> {
  /// The edit of [knob] alone.
  KnobEdit<T> of<T extends Object>(Knob<T> knob) => knob.within(this);
}
