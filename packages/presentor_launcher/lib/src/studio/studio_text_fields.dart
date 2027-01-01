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
      onSubmit: (text) {
        final time = StudioValue.duration.parse(studioTimeInput(text));
        if (time is Duration) onSet(time);
      },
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
      text: set ? studioTime(clip.values[field]! as Duration) : "",
      hint: switch (hint) {
        final hint? => studioTime(hint),
        null => null,
      },
      onSubmit: (text) => onSet(
        clip.withText(
          field,
          studioTimeInput(text),
          sounds: {?clip.talkSound?.hash: ?clip.talkSound},
        ),
      ),
      onReset: set && field.fallback == null
          ? () => onSet(clip.withValues({field: null}))
          : null,
    );
  }
}

/// The studio around [context], or null outside one.
StudioController? _studioAround(BuildContext context) =>
    context.findAncestorStateOfType<_StudioScreenState>()?._studio;

/// The talk as it is before the presenter in the studio around [context], or
/// null outside one.
SeenTalk? _seenIn(BuildContext context) => _studioAround(context)?.seen;

/// A field that keeps what is typed on Enter, on leaving it and when the studio
/// closes. Escape puts the value in effect back, and what does not read stays with the reason.
class _TextEntry extends StatefulWidget {
  const _TextEntry({
    required this.label,
    required this.text,
    required this.onSubmit,
    this.note,
    this.hint,
    this.onReset,
    super.key,
  });

  final String label;
  final String text;
  final String? note;
  final String? hint;
  final ValueChanged<String> onSubmit;
  final VoidCallback? onReset;

  @override
  State<_TextEntry> createState() => _TextEntryState();
}

class _TextEntryState extends State<_TextEntry> {
  /// What was typed and is not in effect yet, and the talk it is typed in.
  String? _typed;
  SeenTalk? _seen;
  StudioController? _studio;

  void _begin() {
    if (_studio != null) return;
    _seen = _seenIn(context);
    _studio = _studioAround(context)?..startTyping(this, _keep);
  }

  void _keep() {
    final typed = _typed;
    if (typed == null) return _drop();
    void submit() => widget.onSubmit(typed.trim());
    try {
      _seen == null ? submit() : _seen!.edit(submit);
    } on FormatException {
      if (mounted) rethrow;
    }
    _drop();
  }

  void _drop() {
    _studio?.endTyping(this);
    _typed = _seen = _studio = null;
  }

  @override
  Widget build(BuildContext context) {
    final inline = const {
      "Start",
      "Offset",
      "Plays",
      "Fade over",
    }.contains(widget.label);
    final label = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(widget.label, style: 12.0.chrome(color: ChromeColors.muted)),
        if (widget.note case final note?)
          Text(" ($note)", style: 12.0.chrome(color: ChromeColors.muted)),
        if (widget.onReset case final reset?) ...[
          const SizedBox(width: 8),
          GestureDetector(
            onTap: reset,
            child: Text(
              widget.note == null ? "Reset" : "use code",
              style: 12.0.chrome(color: StudioColors.accent),
            ),
          ),
        ],
      ],
    );
    final input = KnobEntry<String>(
      KnobEdit(
        label: widget.label,
        value: () => _typed ?? widget.text,
        original: () => widget.text,
        onStart: _begin,
        onChange: (text) {
          _begin();
          _typed = text;
        },
        onDone: _keep,
        onCancel: _drop,
      ),
      show: (text) => text,
      read: (text) => text,
      hint: widget.hint,
      align: inline ? TextAlign.end : TextAlign.start,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: inline
          ? Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                SizedBox(width: 66, child: label),
                Expanded(child: input),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [label, const SizedBox(height: 4), input],
            ),
    );
  }
}
