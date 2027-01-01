import "dart:async";

import "package:collection/collection.dart";
import "package:flutter/foundation.dart" show internal;
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";

/// What someone typed in the field of a value and that does not read.
@immutable
class UnreadText {
  /// Creates [text], which does not read for [reason].
  const UnreadText(this.text, this.reason);

  /// What was typed.
  final String text;

  /// Why it is not taken, and what would be.
  final String reason;
}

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
    this.unread,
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

  /// The texts that were typed for this value and its parts and do not read,
  /// each by what a screen reader calls it ([spoken]). Whoever gives the edit
  /// owns them, so they stay when a field goes away, until they are corrected
  /// or dropped. Without it a field keeps its own text for as long as it is
  /// there and its value stays the same.
  final Map<String, UnreadText>? unread;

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

  /// Shows [value] without keeping it yet. What was typed for it and does not
  /// read gives way to it.
  void change(T value) {
    unread?.removeWhere(
      (field, _) => field == spoken || field.startsWith("$spoken, "),
    );
    _onChange(value);
  }

  /// Shows [value], in which only a part is another than it was, so what is
  /// typed for the other parts stays.
  @internal
  void changePart(T value) => _onChange(value);

  /// Keeps what was last shown.
  void done() => _onDone();

  /// [done], where there is no field left to show why it is refused.
  void _doneUnseen() {
    try {
      done();
    } on FormatException {
      return;
    }
  }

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
    unread: unread,
    back: back,
    value: () => read(value),
    original: () => read(original),
    onStart: start,
    onChange: (part) => changePart(write(value, part)),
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
    if (_holds) scheduleMicrotask(keeps ? edit._doneUnseen : edit.cancel);
    super.dispose();
  }
}
