part of "studio_screen.dart";

class _Heading extends StatelessWidget {
  const _Heading(this.kind, this.name, {this.color = StudioColors.problem});
  final Color color;

  final String kind;
  final String name;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            kind,
            style: 12.0.chrome(color: color),
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
          ),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: 19.0.chrome(weight: 650),
          ),
        ],
      ),
    );
  }
}

class _TimingSpan extends StatelessWidget {
  const _TimingSpan(this.studio, this.start, this.end, {this.editColor});
  final Color? editColor;

  final StudioController studio;
  final Duration start;
  final Duration end;

  @override
  Widget build(BuildContext context) {
    Widget jump(String label, Duration time) => Tooltip(
      message: "Go to $label",
      child: InkWell(
        onTap: () => studio.seek(time, sound: false),
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(
            studioTime(time),
            style: (editColor == null ? 13.0 : 11.0)
                .chrome(color: ChromeColors.muted)
                .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ),
      ),
    );
    return Row(
      children: [
        jump("start", start),
        if (editColor != null)
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                "Edit waveform",
                style: 12.0.chrome(color: editColor!, weight: 600),
              ),
            ),
          )
        else
          const Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Divider(color: ChromeColors.line),
            ),
          ),
        jump("end", end),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        spacing: 8,
        children: [
          SizedBox(
            width: 96,
            child: Text(label, style: 13.0.chrome(color: ChromeColors.muted)),
          ),
          Expanded(child: Text(value, style: 13.0.chrome())),
        ],
      ),
    );
  }
}

/// A field that edits a time and says where its value comes from.
class _TimeField extends StatelessWidget {
  const _TimeField({
    required this.label,
    required this.value,
    required this.from,
    required this.onSet,
    this.onReset,
    super.key,
  });

  final String label;
  final Duration value;
  final StudioSource? from;
  final ValueChanged<Duration> onSet;
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) {
    return _TextEntry(
      label: label,
      text: studioTime(value),
      note: from?.name,
      onSubmit: (text) => onSet(studioTimeInput(text)),
      onReset: onReset,
    );
  }
}

class _ClipField extends StatelessWidget {
  const _ClipField({
    required this.label,
    required this.clip,
    required this.field,
    required this.onSet,
    this.hint,
    super.key,
  });

  final String label;
  final StudioClip clip;
  final ClipField field;

  /// The value in effect where [clip] sets none.
  final Duration? hint;
  final ValueChanged<StudioClip> onSet;

  @override
  Widget build(BuildContext context) {
    final set = clip.values[field] != null;
    return _TextEntry(
      label: label,
      inline: field == ClipField.offset,
      text: set ? studioTime(clip.values[field]! as Duration) : "",
      hint: switch (hint) {
        final hint? => studioTime(hint),
        null => null,
      },
      onSubmit: (text) => onSet(
        clip.withValues({
          field: field.optional && text == StudioTable.auto
              ? null
              : studioTimeInput(text, field.kind),
        }),
      ),
      onReset: set && field.fallback == null
          ? () => onSet(clip.withValues({field: null}))
          : null,
    );
  }
}

/// The screen of the studio around [context].
_StudioScreenState _screenAround(BuildContext context) =>
    context.findAncestorStateOfType<_StudioScreenState>()!;

/// A field for one text of what is selected, which [onSubmit] takes or refuses
/// with a [FormatException]. It is kept on Enter, on leaving the field and when
/// the studio closes ([TypedText]). Escape puts the text in effect back, and
/// what does not read stays with the reason.
class _TypedField extends StatelessWidget {
  const _TypedField({
    required this.label,
    required this.text,
    required this.onSubmit,
    this.hint,
    this.align = TextAlign.start,
    this.focusNode,
  });

  final String label;
  final String text;
  final ValueChanged<String> onSubmit;
  final String? hint;
  final TextAlign align;
  final FocusNode? focusNode;

  /// What is typed in the field called [label] of what the inspector around
  /// [context] is about, or null.
  static TypedText? typedIn(BuildContext context, String label) {
    final screen = _screenAround(context);
    return screen._studio.typedIn((screen._place, label));
  }

  @override
  Widget build(BuildContext context) {
    final screen = _screenAround(context);
    final studio = screen._studio;
    final field = (screen._place, label);
    TypedText begun() => studio.typing(
      field,
      label: label,
      onKeep: (text) => onSubmit(text.trim()),
      place: screen._typedPlace,
    );
    return KnobEntry<String>(
      KnobEdit(
        label: label,
        value: () => studio.typedIn(field)?.text ?? text,
        original: () => text,
        unread: studio.unreadIn(field),
        onChange: (text) => begun().text = text,
        onDone: () => studio.typedIn(field)?.keep(),
        onCancel: () {
          if (studio.unreadIn(field).isEmpty) studio.typedIn(field)?.drop();
        },
      ),
      key: ValueKey(field),
      show: (text) => text,
      read: (text) => text,
      hint: hint,
      align: align,
      focusNode: focusNode,
    );
  }
}

/// A [_TypedField] with its name, where its text comes from and a way back.
class _TextEntry extends StatelessWidget {
  const _TextEntry({
    required this.label,
    required this.text,
    required this.onSubmit,
    this.note,
    this.hint,
    this.onReset,
    this.inline = false,
    super.key,
  });

  final String label;
  final String text;
  final String? note;
  final String? hint;
  final ValueChanged<String> onSubmit;
  final VoidCallback? onReset;

  /// Whether the field stands beside its name instead of below it.
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final name = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: 12.0.chrome(color: ChromeColors.muted)),
        if (note case final note?)
          Text(" ($note)", style: 12.0.chrome(color: ChromeColors.muted)),
        if (onReset case final reset?) ...[
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () {
              _TypedField.typedIn(context, label)?.drop();
              reset();
            },
            child: Text(
              note == null ? "Reset" : "use code",
              style: 12.0.chrome(color: StudioColors.accent),
            ),
          ),
        ],
      ],
    );
    final input = _TypedField(
      label: label,
      text: text,
      onSubmit: onSubmit,
      hint: hint,
      align: inline ? TextAlign.end : TextAlign.start,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: inline
          ? Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                SizedBox(width: 66, child: name),
                Expanded(child: input),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [name, const SizedBox(height: 4), input],
            ),
    );
  }
}

/// The texts that do not read, before Studio is left: each with the reason, a
/// way to its field and a way to give it up.
class _UnreadCards extends StatelessWidget {
  const _UnreadCards();

  @override
  Widget build(BuildContext context) {
    final screen = _screenAround(context);
    final studio = screen._studio;
    return KeyedSubtree(
      key: screen._unreadCards,
      child: Column(
        key: const ValueKey("studio_unread"),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final text in studio.unreadTexts)
            _ProblemCard(
              title: studio.typedIn(text.field)?.place?.name,
              text: [
                "${text.label} wasn't saved.",
                if (_isToldOf(text.unread))
                  'You entered "${text.unread.text}".',
                text.unread.reason,
                if (!studio.canShow(text)) "This field is no longer available.",
              ].join(" "),
              actions: [
                if (studio.canShow(text))
                  _ChromeButton(
                    key: ValueKey("unread_show:${text.label}"),
                    label: "Show field",
                    onPressed: () => screen._showUnread(text),
                  ),
                _ChromeButton(
                  key: ValueKey("unread_drop:${text.label}"),
                  label: "Discard edit",
                  onPressed: () => studio.dropUnread(text),
                ),
              ],
            ),
        ],
      ),
    );
  }

  /// Whether the card says the text itself, which the reason does not quote.
  static bool _isToldOf(UnreadText unread) =>
      unread.text.isNotEmpty && !unread.reason.contains('"${unread.text}"');
}
