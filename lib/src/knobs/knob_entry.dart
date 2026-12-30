import "dart:async";

import "package:flutter/gestures.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A field whose text is a value. The slide follows while it is typed;
/// Enter and leaving the field keep it, Escape puts back what there was. A
/// text [read] does not take shows why, and is not kept.
class KnobEntry<T extends Object> extends StatefulWidget {
  /// Creates the field of [edit].
  const KnobEntry(
    this.edit, {
    required this.show,
    required this.read,
    this.lead,
    this.lines = 1,
    this.onStep,
    this.align = TextAlign.start,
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

  /// How many lines there is room for.
  final int lines;

  /// Gives [value] changed by a number of steps, which the arrow keys and
  /// [lead] do.
  final T Function(T value, int steps)? onStep;

  /// How the text stands in the field.
  final TextAlign align;

  @override
  State<KnobEntry<T>> createState() => _KnobEntryState();
}

class _KnobEntryState<T extends Object> extends State<KnobEntry<T>> {
  late final _text = TextEditingController(text: _shown);
  final _focus = FocusNode();
  String? _problem;
  bool _typing = false;

  /// The value the lead was taken at and how far it was dragged since.
  (T, double)? _dragged;

  String get _shown => widget.show(widget.edit.value);

  @override
  void initState() {
    super.initState();
    _focus.addListener(_leftField);
  }

  @override
  void didUpdateWidget(KnobEntry<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_typing) _showValue();
  }

  @override
  void dispose() {
    if (_typing) scheduleMicrotask(widget.edit.done);
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  void _showValue() {
    final shown = _shown;
    if (_text.text != shown) _text.text = shown;
  }

  void _leftField() {
    if (!_focus.hasFocus) _settle();
    if (_focus.hasFocus && widget.lines == 1) {
      _text.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _text.text.length,
      );
    }
  }

  void _typed(String text) {
    _typing = true;
    String? problem;
    try {
      widget.edit.change(widget.read(text));
    } on FormatException catch (error) {
      problem = error.message;
    }
    if (problem != _problem) setState(() => _problem = problem);
  }

  void _settle() {
    if (!_typing) return;
    _typing = false;
    _problem == null ? widget.edit.done() : widget.edit.cancel();
    if (!mounted) return;
    setState(() => _problem = null);
    _showValue();
  }

  void _restore() {
    if (_typing) widget.edit.cancel();
    _typing = false;
    setState(() => _problem = null);
    _showValue();
    _leave();
  }

  void _leave() =>
      Focus.maybeOf(context, createDependency: false)?.requestFocus();

  void _step(int steps) {
    final onStep = widget.onStep;
    if (onStep == null) return;
    _settle();
    widget.edit.set(onStep(widget.edit.value, steps));
    _showValue();
  }

  void _drag(DragUpdateDetails details) {
    final (from, before) = _dragged!;
    final along = before + details.delta.dx;
    _dragged = (from, along);
    widget.edit.change(widget.onStep!(from, (along / 2).round()));
  }

  void _dropped() {
    if (_dragged == null) return;
    _dragged = null;
    widget.edit.done();
  }

  Widget? get _lead {
    final lead = widget.lead;
    if (lead == null) return null;
    final text = Padding(
      padding: const EdgeInsets.only(left: 9, right: 6),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Text(lead, style: 12.0.chrome(color: ChromeColors.muted)),
      ),
    );
    if (widget.onStep == null) return text;
    return MouseRegion(
      cursor: SystemMouseCursors.resizeLeftRight,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onHorizontalDragStart: (_) {
          _settle();
          _dragged = (widget.edit.value, 0);
        },
        onHorizontalDragUpdate: _drag,
        onHorizontalDragEnd: (_) => _dropped(),
        onHorizontalDragCancel: _dropped,
        child: text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final stepped = widget.onStep != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): _restore,
            if (stepped) ...{
              const SingleActivator(LogicalKeyboardKey.arrowUp): () => _step(1),
              const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                  _step(-1),
              const SingleActivator(
                LogicalKeyboardKey.arrowUp,
                shift: true,
              ): () =>
                  _step(10),
              const SingleActivator(
                LogicalKeyboardKey.arrowDown,
                shift: true,
              ): () =>
                  _step(-10),
            },
          },
          child: TextField(
            focusNode: _focus,
            controller: _text,
            minLines: 1,
            maxLines: widget.lines,
            textAlign: widget.align,
            style: 13.0.chrome(),
            cursorColor: KnobLook.accent,
            onChanged: _typed,
            onEditingComplete: () {},
            onSubmitted: (_) {
              _settle();
              _leave();
            },
            onTapOutside: (_) {
              if (!_focus.hasFocus) return;
              _settle();
              _leave();
            },
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: KnobLook.field,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 9,
                vertical: 8,
              ),
              prefixIcon: _lead,
              prefixIconConstraints: const BoxConstraints(minHeight: 30),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: BorderSide(
                  color: _problem == null ? KnobLook.accent : KnobLook.problem,
                ),
              ),
            ),
          ),
        ),
        if (_problem case final problem?)
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 2),
            child: Text(problem, style: 12.0.chrome(color: KnobLook.problem)),
          ),
      ],
    );
  }
}
