import "package:flutter/gestures.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/knobs/knob_edit.dart";

/// A field whose text is a value. The slide follows while it is typed;
/// Enter and leaving the field keep it, Escape puts back what there was. A
/// text [read] does not take, or [KnobEdit.done] refuses with a
/// [FormatException], shows why and is not kept. It stays to be corrected,
/// also when the field goes away meanwhile ([KnobEdit.unread]).
///
/// What is typed belongs to the value the field had when it was begun. When the
/// field is given the edit of another one, by what it is called
/// ([KnobEdit.spoken]), it is kept or put back first, as on leaving it.
class KnobEntry<T extends Object> extends StatelessWidget {
  /// Creates the field of [edit].
  const KnobEntry(
    this.edit, {
    required this.show,
    required this.read,
    this.lead,
    this.hint,
    this.lines = 1,
    this.onStep,
    this.align = TextAlign.start,
    this.focusNode,
    super.key,
  });

  /// The value to change.
  final KnobEdit<T> edit;

  /// The value as text.
  final String Function(T value) show;

  /// The value of a text; throws a [FormatException] saying what is wrong
  /// when there is none.
  final T Function(String text) read;

  /// A letter or two at the start of the field, such as X. With [onStep] it
  /// can be dragged sideways to change the value.
  final String? lead;

  /// What stands in the field while it is empty, or null.
  final String? hint;

  /// How many lines there is room for.
  final int lines;

  /// Gives [value] changed by a number of steps, which the arrow keys and
  /// [lead] do.
  final T Function(T value, int steps)? onStep;

  /// How the text stands in the field.
  final TextAlign align;

  /// The focus of the field, for whoever gives it or follows it, or null.
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) =>
      _EntryField(this, key: ValueKey(edit.spoken));
}

class _EntryField<T extends Object> extends StatefulWidget {
  const _EntryField(this.entry, {super.key});

  final KnobEntry<T> entry;

  @override
  State<_EntryField<T>> createState() => _EntryFieldState();
}

class _EntryFieldState<T extends Object> extends State<_EntryField<T>>
    with HoldsEdit {
  late final _text = TextEditingController(text: _unread?.text ?? _shown);
  late final _ownFocus = FocusNode();
  late final FocusNode _focus;

  /// What does not read, where nobody around the field keeps it.
  final _own = <String, UnreadText>{};

  /// What did not read when the field last looked.
  UnreadText? _known;

  /// How the text reads since it is typed, and how a step goes since the
  /// field was taken: neither may change with the value on the way.
  T Function(String text)? _read;
  T Function(T value, int steps)? _onStep;

  /// The value a text that does not read was left at: the text stays with
  /// its reason until there is another one.
  String? _left;

  /// The value the lead was taken at and how far it was dragged since.
  (T, double)? _dragged;

  KnobEntry<T> get _entry => widget.entry;

  String get _shown => _entry.show(edit.value);

  @override
  KnobEdit<T> get edit => _entry.edit;

  @override
  bool get keeps => _unread == null;

  Map<String, UnreadText> get _texts => edit.unread ?? _own;

  UnreadText? get _unread => _texts[edit.spoken];

  void _refuse(FormatException error) =>
      _known = _texts[edit.spoken] = UnreadText(_text.text, error.message);

  bool get _typing => _read != null;

  @override
  void initState() {
    super.initState();
    _focus = (_entry.focusNode ?? _ownFocus)..addListener(_changedFocus);
    _known = _unread;
    if (_known == null) return;
    _read = _entry.read;
    _left = _shown;
  }

  @override
  void didUpdateWidget(_EntryField<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_left != null && _left != _shown) _own.clear();
    if (_known != null && _unread == null) {
      dropHold();
      _read = _left = null;
    }
    _known = _unread;
    if (!_typing) _showValue();
  }

  @override
  void dispose() {
    _focus.removeListener(_changedFocus);
    _ownFocus.dispose();
    _text.dispose();
    super.dispose();
  }

  void _showValue() {
    final shown = _shown;
    if (_text.text != shown) _text.text = shown;
  }

  void _changedFocus() {
    if (!_focus.hasFocus) {
      _settle(leaving: true);
      _onStep = null;
      return;
    }
    if (_entry.lines > 1) return;
    _text.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _text.text.length,
    );
  }

  void _typed(String text) {
    hold();
    _left = _known = null;
    _own.clear();
    final read = _read ??= _entry.read;
    try {
      edit.change(read(text));
    } on FormatException catch (error) {
      _refuse(error);
    }
    setState(() {});
  }

  /// Keeps what was typed. One that does not read stays in the field with
  /// the reason, and when the field is left the value is what it was.
  /// Gives whether the field is free again.
  bool _settle({bool leaving = false}) {
    if (!_typing) return true;
    if (_unread == null) {
      try {
        letGo();
      } on FormatException catch (error) {
        _refuse(error);
      }
    }
    if (_unread == null) {
      _free();
      return true;
    }
    if (leaving) {
      if (holds) edit.cancel();
      dropHold();
      _left = _shown;
    }
    if (mounted) setState(() {});
    return false;
  }

  void _free() {
    _read = _left = _known = null;
    _texts.remove(edit.spoken);
    if (!mounted) return;
    setState(() {});
    _showValue();
  }

  void _restoreValue() {
    _texts.remove(edit.spoken);
    if (_typing) edit.cancel();
    dropHold();
    _free();
  }

  void _restore() {
    _restoreValue();
    _leave();
  }

  void _leave() =>
      Focus.maybeOf(context, createDependency: false)?.requestFocus();

  void _step(int steps) {
    if (!_settle()) _restoreValue();
    final onStep = _onStep ??= _entry.onStep;
    edit.set(onStep!(edit.value, steps));
    _showValue();
  }

  void _take() {
    if (!_settle()) _restoreValue();
    _onStep = _entry.onStep;
    _dragged = (edit.value, 0);
    hold();
  }

  void _drag(DragUpdateDetails details) {
    final (from, before) = _dragged!;
    final along = before + details.delta.dx;
    _dragged = (from, along);
    edit.change(_onStep!(from, (along / 2).round()));
  }

  void _drop() {
    if (_dragged == null) return;
    _dragged = null;
    _onStep = null;
    letGo();
  }

  Widget? get _lead {
    final lead = _entry.lead;
    if (lead == null) return null;
    final text = Padding(
      padding: const EdgeInsets.only(left: 9, right: 6),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: ExcludeSemantics(
          child: Text(lead, style: 12.0.chrome(color: ChromeColors.muted)),
        ),
      ),
    );
    if (_entry.onStep == null) return text;
    return MouseRegion(
      cursor: SystemMouseCursors.resizeLeftRight,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onHorizontalDragStart: (_) => _take(),
        onHorizontalDragUpdate: _drag,
        onHorizontalDragEnd: (_) => _drop(),
        onHorizontalDragCancel: _drop,
        child: text,
      ),
    );
  }

  static OutlineInputBorder _outline(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(6),
    borderSide: BorderSide(color: color),
  );

  @override
  Widget build(BuildContext context) {
    final stepped = _entry.onStep != null;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): _restore,
        if (stepped) ...{
          const SingleActivator(LogicalKeyboardKey.arrowUp): () => _step(1),
          const SingleActivator(LogicalKeyboardKey.arrowDown): () => _step(-1),
          const SingleActivator(LogicalKeyboardKey.arrowUp, shift: true): () =>
              _step(10),
          const SingleActivator(
            LogicalKeyboardKey.arrowDown,
            shift: true,
          ): () =>
              _step(-10),
        },
      },
      child: MergeSemantics(
        child: Semantics(
          label: edit.spoken,
          child: TextField(
            focusNode: _focus,
            controller: _text,
            minLines: 1,
            maxLines: _entry.lines,
            textAlign: _entry.align,
            style: 13.0.chrome(),
            cursorColor: StudioColors.accent,
            onChanged: _typed,
            onEditingComplete: () {},
            onSubmitted: (_) {
              if (_settle()) _leave();
            },
            onTapOutside: (_) {
              if (_focus.hasFocus) _leave();
            },
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: StudioColors.field,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 9,
                vertical: 8,
              ),
              errorText: _unread?.reason,
              errorStyle: 12.0.chrome(color: StudioColors.problem),
              errorMaxLines: 4,
              hintText: _entry.hint,
              hintStyle: 13.0.chrome(color: ChromeColors.muted),
              prefixIcon: _lead,
              prefixIconConstraints: const BoxConstraints(minHeight: 30),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: BorderSide.none,
              ),
              focusedBorder: _outline(StudioColors.accent),
              focusedErrorBorder: _outline(StudioColors.problem),
              errorBorder: _outline(StudioColors.problem),
            ),
          ),
        ),
      ),
    );
  }
}
