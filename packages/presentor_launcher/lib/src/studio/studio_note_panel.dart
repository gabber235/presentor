part of "studio_screen.dart";

const _noteWell = Color(0xFF101318);

/// Asks for the words of a note and writes it: of [on], or else of the
/// selected note the presenter is with, or a new one where the presenter is.
/// The talk stops for as long as that takes and plays on after.
Future<void> _writeNote(
  BuildContext context,
  StudioController studio, {
  PlacedNote? on,
}) async {
  if (studio.recording || studio.importing) return;
  final note = on ?? studio.noteToWriteOn;
  final spot = studio.noteSpot;
  final plays = studio.playing && !studio.trying;
  if (studio.playing) studio.togglePlay();
  studio.stopPreview();
  final written = await showDialog<({NoteSpot spot, String text})>(
    context: context,
    barrierColor: const Color(0x55000000),
    builder: (_) => _NoteComposer(studio: studio, spot: spot, note: note),
  );
  if (written != null) {
    if (note == null) {
      studio.leaveNote(written.spot, written.text);
    } else if (note.note.state == NoteState.check) {
      studio.sendBack(note.note.id, written.text);
    } else {
      studio.setNoteText(note.note.id, written.text);
    }
  }
  if (plays && !studio.playing) studio.togglePlay();
}

/// What a note is about, in a line: the name of its sound, or else its time.
String _aboutNote(
  StudioController studio, {
  required Duration start,
  required Duration? end,
  required PlacedClip? sound,
}) => [
  if (sound != null) audioTitle(sound.sound.name),
  if (sound == null || end != null) studioTime(start),
  if (end != null) "to ${studioTime(end)}",
].join(" ");

class _NoteComposer extends StatefulWidget {
  const _NoteComposer({
    required this.studio,
    required this.spot,
    required this.note,
  });

  final StudioController studio;
  final NoteSpot spot;

  /// The selected note that is written on, or null for the note of [spot].
  final PlacedNote? note;

  @override
  State<_NoteComposer> createState() => _NoteComposerState();
}

class _NoteComposerState extends State<_NoteComposer> {
  late NoteSpot _spot = widget.spot;
  late final _text = TextEditingController(text: _known);

  StudioNote? get _on => widget.note?.note ?? widget.studio.noteOn(_spot);

  String get _known => switch (_on) {
    final note? when note.state == NoteState.open => note.text ?? "",
    _ => "",
  };

  bool get _sendsBack => _on?.state == NoteState.check;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() =>
      Navigator.of(context).pop((spot: _spot, text: _text.text.trim()));

  void _leaveSound() {
    final known = _known;
    setState(() => _spot = (at: _spot.at, range: _spot.range, sound: null));
    if (_text.text == known) _text.text = _known;
  }

  @override
  Widget build(BuildContext context) {
    final sound = widget.note == null ? _spot.sound : widget.note!.sound;
    final range = _spot.range;
    final about = switch (widget.note) {
      final placed? => _aboutNote(
        widget.studio,
        start: placed.start,
        end: placed.note.length == null ? null : placed.end,
        sound: sound,
      ),
      null => _aboutNote(
        widget.studio,
        start: range?.start ?? _spot.at,
        end: range?.end,
        sound: sound,
      ),
    };
    return Dialog(
      key: const ValueKey("note_composer"),
      alignment: const Alignment(0, .3),
      backgroundColor: Colors.transparent,
      child: ChromeSurface(
        padding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    sound == null
                        ? Icons.flag_rounded
                        : Icons.graphic_eq_rounded,
                    size: 17,
                    color: NoteLook.open,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      about,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: 15.0.chrome(weight: 650),
                    ),
                  ),
                  if (widget.note == null && _spot.sound != null)
                    _ChromeButton(
                      key: const ValueKey("note_leave_sound"),
                      label: range == null
                          ? "Not this sound"
                          : "Only the selection",
                      dense: true,
                      onPressed: _leaveSound,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey("note_text"),
                controller: _text,
                autofocus: true,
                minLines: 1,
                maxLines: 6,
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.done,
                style: 14.0.chrome(height: 1.35),
                cursorColor: NoteLook.open,
                onEditingComplete: () {},
                onSubmitted: (_) => _save(),
                decoration: _noteField(
                  _sendsBack
                      ? "What should change?"
                      : sound != null
                      ? "What is wrong? Empty means replace it"
                      : "What should be heard here?",
                ),
              ),
              const SizedBox(height: 12),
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
      ),
    );
  }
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
          text: note.text ?? "",
          hint: note.clip == null ? "Say what should be here" : "Replace it",
          onSet: (text) => studio.setNoteText(note.id, text),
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

/// What a note says, written on in place and kept once the field is left.
class _NoteText extends StatefulWidget {
  const _NoteText({
    required this.text,
    required this.hint,
    required this.onSet,
    super.key,
  });

  final String text;
  final String hint;
  final ValueChanged<String> onSet;

  @override
  State<_NoteText> createState() => _NoteTextState();
}

class _NoteTextState extends State<_NoteText> {
  late final _text = TextEditingController(text: widget.text);
  late final _focus = FocusNode()..addListener(_left);

  void _left() {
    if (!_focus.hasFocus) _keep();
  }

  void _keep() {
    if (_text.text.trim() != widget.text) widget.onSet(_text.text.trim());
  }

  void _leave() =>
      Focus.maybeOf(context, createDependency: false)?.requestFocus();

  @override
  void didUpdateWidget(_NoteText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) _text.text = widget.text;
  }

  @override
  void dispose() {
    _focus
      ..removeListener(_left)
      ..dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.escape): () {
        _text.text = widget.text;
        _leave();
      },
    },
    child: TextField(
      controller: _text,
      focusNode: _focus,
      minLines: 1,
      maxLines: 8,
      keyboardType: TextInputType.text,
      textInputAction: TextInputAction.done,
      style: 14.0.chrome(height: 1.35),
      cursorColor: NoteLook.open,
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
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: 13.0.chrome(),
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
