import "dart:async";

import "package:collection/collection.dart";
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

/// A value as a control or a handle in Studio changes it: what it is now,
/// what the code says, and where a change goes.
///
/// [change] shows at once on the slide, again and again while something is
/// dragged or typed, and [done] keeps the last of it as one step to undo.
/// [set] does both, for a change made in one go. Every piece Studio's own
/// controls are made of takes an edit, such as [KnobSlider], [KnobEntry] and
/// [KnobGrip], and does this by itself. A change of a control that goes away
/// before it is done is kept as it was last shown.
///
/// A change is made from the value there was when it began: at the first
/// [change], or before that where a control says it is taken hold of
/// ([start]). What someone else saves meanwhile stays, to choose beside it.
///
/// A [StudioPanel] gets the edit of all its knobs together
/// ([KnobEdit<KnobValues>]); [EditKnobs.of] gives the edit of one of them,
/// and [part] that of a part of any value.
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
    VoidCallback? onStart,
    String? Function()? problem,
    this.kind,
    this.back = "Reset to talk default",
    String? spoken,
  }) : _value = value,
       _original = original,
       _onStart = onStart,
       _onChange = onChange,
       _onDone = onDone,
       _onCancel = onCancel,
       _problem = problem,
       spoken = spoken ?? label;

  /// What the value is called.
  final String label;

  /// What a screen reader calls it: [label], after what it is a part of.
  final String spoken;

  /// What the value is, which gives [KnobControl] its ready control, or null
  /// for a value of several knobs or of no kind.
  final KnobKind<T>? kind;

  /// What [reset] does, in words.
  final String back;

  final T Function() _value;
  final T Function() _original;
  final VoidCallback? _onStart;
  final ValueChanged<T> _onChange;
  final VoidCallback _onDone;
  final VoidCallback _onCancel;
  final String? Function()? _problem;

  /// The value now, also in the middle of a change.
  T get value => _value();

  /// The value the code gives.
  T get original => _original();

  /// Whether the value is another than the code gives.
  bool get isChanged => !const DeepCollectionEquality().equals(
    kind?.save(value) ?? value,
    kind?.save(original) ?? original,
  );

  /// Why a value that is saved is not used, or null.
  String? get problem => _problem?.call();

  /// Begins a change from the value of now, before there is another one to
  /// show, such as when a handle is taken. It ends with [done] or [cancel].
  void start() => _onStart?.call();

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
  /// With a [kind] it can go in a [KnobControl] as it is.
  KnobEdit<P> part<P extends Object>(
    P Function(T value) read,
    T Function(T value, P part) write, {
    String? label,
    KnobKind<P>? kind,
  }) => KnobEdit(
    label: label ?? this.label,
    spoken: label == null || label == this.label ? spoken : "$spoken, $label",
    kind: kind,
    back: back,
    value: () => read(value),
    original: () => read(original),
    onStart: start,
    onChange: (part) => change(write(value, part)),
    onDone: done,
    onCancel: cancel,
  );
}

/// Ends the change a control has going on when the control itself goes away,
/// such as with the slide it is of: nobody is left to do so.
mixin HoldsEdit<W extends StatefulWidget> on State<W> {
  /// What the control changes.
  KnobEdit<Object> get edit;

  /// Whether what is shown is worth keeping.
  bool get keeps => true;

  /// Whether a change goes on.
  bool get holds => _holds;
  bool _holds = false;

  /// Says that a change begins, from the value of now.
  void hold() {
    if (_holds) return;
    _holds = true;
    edit.start();
  }

  /// Says that the change was ended already.
  void dropHold() => _holds = false;

  /// Ends the change, if one goes on.
  void letGo() {
    if (!_holds) return;
    _holds = false;
    keeps ? edit.done() : edit.cancel();
  }

  @override
  void dispose() {
    if (_holds) scheduleMicrotask(keeps ? edit.done : edit.cancel);
    super.dispose();
  }
}
