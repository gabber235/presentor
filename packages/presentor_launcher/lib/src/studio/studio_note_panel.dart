part of "studio_screen.dart";

const _noteWell = Color(0xFF101318);

/// Asks for the words of a note and writes it: of [on], or else of the
/// selected note the presenter is with, or a new one where the presenter is.
/// The talk stops for as long as that takes and plays on after. Words the
/// file does not take come back to be saved again: those of [left].
Future<void> _writeNote(
  BuildContext context,
  StudioController studio, {
  PlacedNote? on,
  ({NoteSpot spot, String text})? left,
}) async {
  if (studio.recording || studio.importing) return;
  final note = on ?? studio.noteToWriteOn;
  final spot = left?.spot ?? studio.noteSpot;
  final plays = studio.playing && !studio.trying;
  if (studio.playing) studio.togglePlay();
  studio.stopPreview();
  final screen = switch (context) {
    StatefulElement(state: final _StudioScreenState state) => state,
    _ => context.findAncestorStateOfType<_StudioScreenState>(),
  };
  final timeline = screen?._timeline;
  Future<bool> save(({NoteSpot spot, String text}) written) =>
      switch (note?.note) {
        null => studio.leaveNote(written.spot, written.text),
        final note when note.state == NoteState.check => studio.sendBack(
          note.id,
          written.text,
        ),
        final note => studio.setNoteText(note, written.text),
      };
  ({NoteSpot spot, String text})? written;
  Future<bool>? saving;
  await showDialog<void>(
    context: context,
    barrierColor: const Color(0x33000000),
    barrierDismissible: false,
    useSafeArea: false,
    builder: (_) => _NoteComposer(
      studio: studio,
      spot: spot,
      note: note,
      words: left?.text,
      onKeep: (said) {
        written = said;
        return saving = save(said);
      },
      pointAt: (start, end) => timeline == null
          ? null
          : StudioTimelineView.pointAt(timeline, start, end),
    ),
  );
  if (plays && !studio.playing && !studio.closed) studio.togglePlay();
  if (saving == null || await saving! || !context.mounted) return;
  await _writeNote(context, studio, on: note, left: written);
}

class _NoteComposer extends StatefulWidget {
  const _NoteComposer({
    required this.studio,
    required this.spot,
    required this.note,
    required this.words,
    required this.onKeep,
    required this.pointAt,
  });

  final StudioController studio;
  final NoteSpot spot;

  /// The selected note that is written on, or null for the note of [spot].
  final PlacedNote? note;

  /// The words it opens with, or null for what the note says.
  final String? words;

  /// Keeps what is written.
  final Future<void> Function(({NoteSpot spot, String text}) written) onKeep;

  /// Where on the screen a part of the timeline is, or null while the
  /// timeline is hidden.
  final Offset? Function(Duration start, Duration end) pointAt;

  @override
  State<_NoteComposer> createState() => _NoteComposerState();
}

class _NoteComposerState extends State<_NoteComposer> with TypedDialog {
  static const _edge = 12.0;

  late NoteSpot _spot = widget.spot;
  late final _text = _NoteWords(widget.words ?? _known);

  ({String words, bool answered}) get _said => switch (widget.note?.note) {
    null => widget.studio.saidOn(_spot),
    final note when note.state == NoteState.open => (
      words: note.text ?? "",
      answered: false,
    ),
    _ => (words: "", answered: true),
  };

  String get _known => _said.words;

  bool get _sendsBack => _said.answered;

  List<PlacedClip> get _sounds =>
      widget.note == null ? _spot.sounds : [?widget.note!.sound];

  /// The part of the talk the note covers, or null for a moment or a sound.
  ({Duration start, Duration end})? get _part => switch (widget.note) {
    final placed? when placed.note.length != null => (
      start: placed.start,
      end: placed.end,
    ),
    null => _spot.range,
    _ => null,
  };

  @override
  StudioController get typedFor => widget.studio;

  @override
  String get typedLabel => "Note";

  @override
  FutureOr<void> keepTyped(String text) =>
      _isSaved || _hasNews ? widget.onKeep(_written) : null;

  /// Whether the presenter asked to save it as it is, also when it says
  /// nothing new.
  bool _isSaved = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  ({NoteSpot spot, String text}) get _written =>
      (spot: _spot, text: _text.text.trim());

  /// Whether it says something that is not kept yet.
  bool get _hasNews => _written.text.isNotEmpty && _written.text != _known;

  void _save() {
    _isSaved = true;
    typed.keep();
  }

  void _leaveSound() {
    final known = _known;
    setState(
      () => _spot = (at: _spot.at, range: _spot.range, sounds: const []),
    );
    if (_text.text == known) _text.write(_known);
  }

  Widget _header() {
    final part = _part;
    final at = widget.note?.start ?? _spot.at;
    final time = part == null
        ? studioTime(at)
        : "${studioTime(part.start)} to ${studioTime(part.end)}";
    final sounds = _sounds;
    final about = switch (sounds) {
      [] => null,
      [final sound] => audioTitle(sound.sound.name),
      _ => "${sounds.length} sounds",
    };
    return Row(
      children: [
        const Icon(Icons.flag_rounded, size: 14, color: NoteLook.open),
        const SizedBox(width: 7),
        Expanded(
          child: Text.rich(
            TextSpan(
              text: about,
              children: [
                if (about == null || part != null)
                  TextSpan(
                    text: about == null ? time : "  $time",
                    style: 12.0.chrome(color: ChromeColors.muted),
                  ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: 12.0.chrome(weight: 600),
          ),
        ),
        if (widget.note == null && _spot.sounds.isNotEmpty)
          InkWell(
            key: const ValueKey("note_leave_sound"),
            borderRadius: BorderRadius.circular(5),
            onTap: _leaveSound,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              child: Text(
                part != null
                    ? "Only the selection"
                    : sounds.length == 1
                    ? "Not this sound"
                    : "Not these sounds",
                style: 12.0.chrome(color: const Color(0xFFB9AFFF)),
              ),
            ),
          ),
      ],
    );
  }

  Widget _card() => Material(
    type: MaterialType.transparency,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 12, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(),
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 14, right: 4),
            child: TextField(
              key: const ValueKey("note_text"),
              controller: _text,
              autofocus: true,
              selectAllOnFocus: false,
              minLines: 2,
              maxLines: 8,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.done,
              style: 15.0.chrome(weight: 450, height: 1.45),
              cursorColor: NoteLook.open,
              onEditingComplete: () {},
              onSubmitted: (_) => _save(),
              decoration: InputDecoration.collapsed(
                hintText: _sendsBack
                    ? "What should change?"
                    : _sounds.length > 1
                    ? "What is wrong? Leave empty to just replace them"
                    : _sounds.isNotEmpty
                    ? "What is wrong? Leave empty to just replace it"
                    : "What should be heard here?",
                hintStyle: 15.0.chrome(
                  weight: 450,
                  color: const Color(0xFF7F8797),
                  height: 1.45,
                ),
              ),
            ),
          ),
          Row(
            children: [
              const ChromeKeyHint(keys: ["Esc"], label: "cancel"),
              const Spacer(),
              _ChromeButton(
                key: const ValueKey("note_save"),
                label: _sendsBack ? "Send back" : "Save",
                on: true,
                onPressed: _save,
              ),
            ],
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final part = _part;
    final sounds = _sounds;
    final start =
        part?.start ??
        sounds.firstOrNull?.start ??
        widget.note?.start ??
        _spot.at;
    final end =
        part?.end ??
        sounds.fold<Duration>(
          start,
          (end, sound) => sound.end > end ? sound.end : end,
        );
    final screen = MediaQuery.sizeOf(context);
    final pointed = widget.pointAt(start, end);
    final at = pointed ?? Offset(screen.width / 2, screen.height * .8);
    final width = min(400.0, screen.width - 2 * _edge);
    final left = (at.dx - width / 2).clamp(_edge, screen.width - width - _edge);
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): typed.drop},
      child: Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(behavior: HitTestBehavior.opaque, onTap: typed.keep),
          Positioned(
            left: left,
            width: width,
            top: _edge,
            bottom: screen.height - at.dy + _BubblePainter.tail,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: CustomPaint(
                key: const ValueKey("note_composer"),
                painter: _BubblePainter(pointed == null ? null : at.dx - left),
                child: _card(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The words of a note, with the caret after them.
class _NoteWords extends TextEditingController {
  _NoteWords(String text)
    : super.fromValue(
        TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        ),
      );

  void write(String text) => value = TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: text.length),
  );
}

/// A card with a tail below it at [pointer] from its left, or without one
/// where that is null.
class _BubblePainter extends CustomPainter {
  const _BubblePainter(this.pointer);

  static const tail = 9.0;
  static const _radius = 12.0;

  final double? pointer;

  @override
  void paint(Canvas canvas, Size size) {
    var shape = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(_radius),
        ),
      );
    if (pointer case final pointer?) {
      final x = pointer.clamp(_radius + tail, size.width - _radius - tail);
      shape = Path.combine(
        PathOperation.union,
        shape,
        Path()
          ..moveTo(x - tail, size.height - 1)
          ..lineTo(x, size.height + tail - 2)
          ..lineTo(x + tail, size.height - 1)
          ..close(),
      );
    }
    canvas
      ..drawPath(
        shape.shift(const Offset(0, 8)),
        Paint()
          ..color = const Color(0x80000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
      )
      ..drawPath(shape, Paint()..color = const Color(0xFF262A34))
      ..drawPath(
        shape,
        Paint()
          ..color = const Color(0xFF414754)
          ..style = PaintingStyle.stroke,
      );
  }

  @override
  bool shouldRepaint(_BubblePainter oldDelegate) =>
      oldDelegate.pointer != pointer;
}

InputDecoration _noteField(String hint) => InputDecoration(
  isDense: true,
  filled: true,
  fillColor: _noteWell,
  hintText: hint,
  hintStyle: 14.0.chrome(color: ChromeColors.muted),
  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: BorderSide.none,
  ),
);

/// The selected note in the inspector: what it says, the answers to hear and
/// what to do with it.
class _NotePanel extends StatelessWidget {
  const _NotePanel({required this.studio, required this.placed});

  final StudioController studio;
  final PlacedNote placed;

  @override
  Widget build(BuildContext context) {
    final note = placed.note;
    final checks = note.state == NoteState.check;
    final offered = studio.offeredFor(note);
    final chosen = studio.chosenFor(placed);
    final sound = placed.sound;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.flag_rounded, size: 15, color: note.state.look),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                "Note ${note.id}, ${checks ? "to check" : "waiting"}",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: 12.0.chrome(color: note.state.look, weight: 600),
              ),
            ),
            for (final forward in [false, true])
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: forward ? "Next note (Shift M)" : "Previous note",
                icon: Icon(
                  forward
                      ? Icons.keyboard_arrow_right_rounded
                      : Icons.keyboard_arrow_left_rounded,
                  size: 19,
                  color: ChromeColors.text,
                ),
                onPressed: () => studio.stepNote(forward: forward),
              ),
            IconButton(
              key: const ValueKey("note_play"),
              visualDensity: VisualDensity.compact,
              tooltip: studio.trying ? "Stop" : "Play it with the slide",
              icon: Icon(
                studio.trying ? Icons.stop_rounded : Icons.play_arrow_rounded,
                size: 19,
                color: ChromeColors.text,
              ),
              onPressed: () =>
                  studio.trying ? studio.endTry() : studio.playNote(note.id),
            ),
          ],
        ),
        Text(
          sound != null
              ? audioTitle(sound.sound.name)
              : note.length != null
              ? "Marked part"
              : note.clip == null
              ? "Missing sound"
              : "No sound now",
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: 17.0.chrome(weight: 600, height: 1.2),
        ),
        _TimingSpan(studio, placed.start, placed.end),
        const SizedBox(height: 10),
        _NoteText(
          key: ValueKey("note_words:${note.id}"),
          id: note.id,
          text: note.text ?? "",
          hint: note.clip == null ? "Say what should be here" : "Replace it",
          onSet: (text) => studio.setNoteText(note, text),
        ),
        if (checks) ...[
          if (note.reply case final reply?) ...[
            const SizedBox(height: 12),
            Text(
              reply,
              style: 13.0.chrome(color: const Color(0xFFAAB1C1), height: 1.4),
            ),
          ],
          const SizedBox(height: 12),
          if (offered.isNotEmpty) ...[
            for (final sound in offered)
              _NoteChoice(
                key: ValueKey("note_choice:${sound.name}"),
                label: audioTitle(sound.name),
                chosen: chosen == sound,
                onTap: () => unawaited(studio.chooseForNote(note.id, sound)),
              ),
            _NoteChoice(
              key: const ValueKey("note_before"),
              label: studio.beforeNote(note),
              chosen: chosen == null,
              onTap: () => unawaited(studio.chooseForNote(note.id, null)),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Expanded(
                child: _ChromeButton(
                  key: const ValueKey("note_keep"),
                  label: "Keep this",
                  dense: true,
                  icon: Icons.check_rounded,
                  on: true,
                  onPressed: () => studio.finishNote(note.id),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ChromeButton(
                  key: const ValueKey("note_back"),
                  label: "Send back",
                  dense: true,
                  icon: Icons.undo_rounded,
                  onPressed: () =>
                      unawaited(_writeNote(context, studio, on: placed)),
                ),
              ),
            ],
          ),
        ] else ...[
          const SizedBox(height: 12),
          Row(
            children: [
              if (sound != null) ...[
                Expanded(
                  child: _ChromeButton(
                    label: "Open sound",
                    dense: true,
                    onPressed: () => studio.selectPlacement(sound),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: _ChromeButton(
                  key: const ValueKey("note_done"),
                  label: "Done",
                  icon: Icons.check_rounded,
                  onPressed: () => studio.finishNote(note.id),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// What a note says, written on in place and kept once the field is left or
/// the studio closes.
class _NoteText extends StatefulWidget {
  const _NoteText({
    required this.id,
    required this.text,
    required this.hint,
    required this.onSet,
    super.key,
  });

  /// The id of the note.
  final String id;
  final String text;
  final String hint;
  final Future<void> Function(String text) onSet;

  @override
  State<_NoteText> createState() => _NoteTextState();
}

class _NoteTextState extends State<_NoteText> {
  late final _screen = _screenAround(context);
  late final _field = (note: widget.id);
  late final _text = TextEditingController(text: _typed?.text ?? widget.text);
  late final _focus = FocusNode()..addListener(_changedFocus);

  TypedText? get _typed => _screen._studio.typedIn(_field);

  void _type(String text) {
    final _NoteText(text: before, :onSet) = widget;
    final place = _screen._place;
    _screen._studio
            .typing(
              _field,
              label: "Note",
              onKeep: (text) {
                final said = text.trim();
                return said == before ? null : onSet(said);
              },
              onShow: () => _screen._goTo(place),
            )
            .text =
        text;
  }

  void _changedFocus() {
    if (!_focus.hasFocus) _end((typed) => typed.keep());
  }

  void _end(void Function(TypedText typed) how) {
    if (_typed case final typed?) how(typed);
    _text.text = widget.text;
  }

  void _leave() =>
      Focus.maybeOf(context, createDependency: false)?.requestFocus();

  @override
  void didUpdateWidget(_NoteText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_typed == null && oldWidget.text != widget.text) {
      _text.text = widget.text;
    }
  }

  @override
  void dispose() {
    if (_typed case final typed?) scheduleMicrotask(typed.keep);
    _focus
      ..removeListener(_changedFocus)
      ..dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.escape): () {
        _end((typed) => typed.drop());
        _leave();
      },
    },
    child: TextField(
      controller: _text,
      focusNode: _focus,
      selectAllOnFocus: false,
      minLines: 1,
      maxLines: 8,
      keyboardType: TextInputType.text,
      textInputAction: TextInputAction.done,
      style: 14.0.chrome(height: 1.35),
      cursorColor: NoteLook.open,
      onChanged: _type,
      onEditingComplete: () {},
      onSubmitted: (_) => _leave(),
      decoration: _noteField(widget.hint),
    ),
  );
}

/// One sound to hear for a note, played with the slide once chosen.
class _NoteChoice extends StatelessWidget {
  const _NoteChoice({
    required this.label,
    required this.chosen,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Semantics(
      selected: chosen,
      child: Material(
        color: chosen ? const Color(0xFF353152) : const Color(0xFF22262F),
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Row(
              children: [
                Icon(
                  chosen ? Icons.volume_up_rounded : Icons.play_arrow_rounded,
                  size: 17,
                  color: chosen ? NoteLook.check : ChromeColors.muted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: 13.0.chrome(weight: chosen ? 650 : 500),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Every note, to go to one, below what plays at the playhead.
class _NoteList extends StatelessWidget {
  const _NoteList({required this.studio});

  final StudioController studio;

  @override
  Widget build(BuildContext context) {
    final waiting = studio.notesToCheck.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 26, color: ChromeColors.line),
        Text(
          studio.notes.length == 1 ? "1 note" : "${studio.notes.length} notes",
          style: 14.0.chrome(weight: 650),
        ),
        const SizedBox(height: 6),
        if (waiting > 0) ...[
          _ChromeButton(
            key: const ValueKey("notes_check"),
            label: waiting == 1 ? "Check 1 answer" : "Check $waiting answers",
            icon: Icons.play_arrow_rounded,
            on: true,
            onPressed: studio.stepNote,
          ),
          const SizedBox(height: 6),
        ],
        for (final placed in studio.notes)
          InkWell(
            key: ValueKey("note_row:${placed.note.id}"),
            onTap: () => studio.goToNote(placed.note.id),
            borderRadius: BorderRadius.circular(5),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.flag_rounded,
                    size: 14,
                    color: placed.note.state.look,
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 22,
                    child: Text(
                      placed.note.id,
                      style: 12.0.chrome(color: ChromeColors.muted),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      studio.noteLine(placed),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: 13.0.chrome(weight: 450, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
