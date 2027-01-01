part of "studio_screen.dart";

final _tight = IconButton.styleFrom(
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
);

/// What two people or two branches edited differently, one at a time: what it is
/// and where, and each version to look at on the slide and to choose.
class _ConflictPanel extends StatefulWidget {
  const _ConflictPanel({
    required this.studio,
    required this.conflict,
    super.key,
  });

  final StudioController studio;
  final StudioConflict conflict;

  @override
  State<_ConflictPanel> createState() => _ConflictPanelState();
}

class _ConflictPanelState extends State<_ConflictPanel> {
  /// How long a choice keeps the next one from being made by the same double
  /// click.
  static final _settles = 400.ms;

  ConflictVersion? _picked;
  Timer? _settling;

  StudioController get _studio => widget.studio;

  @override
  void didUpdateWidget(_ConflictPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conflict != widget.conflict) _picked = null;
  }

  @override
  void dispose() {
    _settling?.cancel();
    final studio = _studio;
    WidgetsBinding.instance.addPostFrameCallback((_) => studio.look(null));
    super.dispose();
  }

  void _choose(VoidCallback choose) {
    choose();
    setState(() {
      _settling = Timer(_settles, () => setState(() => _settling = null));
    });
  }

  void _pick(ConflictVersion version) {
    _picked = version;
    _studio.look(version);
  }

  /// Ends the look once the keys go on to something else, which may change
  /// the talk.
  void _focused(bool focused) {
    if (focused) return;
    _picked = null;
    _studio.look(null);
  }

  /// Shows [version] while the pointer or the focus is on it. Leaving it
  /// changes nothing once another version is shown.
  void _point(ConflictVersion version, {required bool on}) {
    if (_studio.playing) return;
    if (on) return _studio.look(version);
    if (_studio.lookedAt == version) _studio.look(_picked);
  }

  String _introduce(List<ConflictVersion> versions) {
    if (!versions.any(
      (one) => one.origin != VersionOrigin.inUse && one.change != null,
    )) {
      return "Only the current version is available. You can decide later.";
    }
    if (_studio.recording) return "You can compare versions after recording.";
    if (_studio.playing) return "Pause to preview the versions.";
    return "Point to a version or use Tab to preview it.";
  }

  @override
  Widget build(BuildContext context) {
    final conflict = widget.conflict;
    if (_studio.lookedAt == null) _picked = null;
    final all = _studio.conflicts;
    final at = all.indexOf(conflict);
    final versions = _studio.versionsOf(conflict);
    final (:what, :where) = _studio.describe(conflict);
    Widget step(String tip, IconData icon, int to) => IconButton(
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 26, height: 32),
      style: _tight,
      tooltip: tip,
      icon: Icon(icon, size: 18),
      color: ChromeColors.text,
      onPressed: () => _studio.openToChoose(all[to % all.length]),
    );
    return AbsorbPointer(
      key: const ValueKey("studio_conflict"),
      absorbing: _settling != null || _studio.recording,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: _focused,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 32,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      "Choose a version",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: 14.0.chrome(
                        weight: 650,
                        color: StudioColors.problem,
                      ),
                    ),
                  ),
                  if (all.length > 1) ...[
                    Text(
                      "${at + 1} of ${all.length}",
                      style: 12.0.chrome(color: ChromeColors.muted),
                    ),
                    step("Previous choice", Icons.chevron_left_rounded, at - 1),
                    step("Next choice", Icons.chevron_right_rounded, at + 1),
                  ],
                ],
              ),
            ),
            Text(
              _introduce(versions),
              style: 12.0.chrome(color: ChromeColors.muted),
            ),
            const SizedBox(height: 12),
            Text(what, style: 17.0.chrome(weight: 650)),
            const SizedBox(height: 2),
            Text(where, style: 12.0.chrome(color: const Color(0xFFC6BAFF))),
            const SizedBox(height: 10),
            for (final version in versions)
              _VersionCard(
                key: ValueKey((conflict, version.name)),
                studio: _studio,
                version: version,
                versions: versions,
                onPoint: (on) => _point(version, on: on),
                onPick: () => _pick(version),
                onChoose: () => _choose(() => _studio.choose(version)),
              ),
            if (all.length > 1) ...[
              const SizedBox(height: 4),
              Text(
                "${all.length} choices left in this talk",
                style: 12.0.chrome(color: ChromeColors.muted),
              ),
              for (final (origin, words) in [
                (VersionOrigin.inUse, "Keep all current versions"),
                (VersionOrigin.other, "Use the other version when possible"),
              ])
                TextButton(
                  key: ValueKey(("every", origin)),
                  style: TextButton.styleFrom(
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    foregroundColor: ChromeColors.text,
                    disabledForegroundColor: ChromeColors.muted.withValues(
                      alpha: 0.55,
                    ),
                    textStyle: 13.0.chrome(weight: 550),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  onPressed: _studio.canChooseEvery(origin)
                      ? () => _choose(() => _studio.chooseEvery(origin))
                      : null,
                  child: Text(words),
                ),
            ],
            const Divider(height: 28, color: ChromeColors.line),
          ],
        ),
      ),
    );
  }
}

class _VersionCard extends StatelessWidget {
  const _VersionCard({
    required this.studio,
    required this.version,
    required this.versions,
    required this.onPoint,
    required this.onPick,
    required this.onChoose,
    super.key,
  });

  final StudioController studio;
  final ConflictVersion version;
  final List<ConflictVersion> versions;
  final ValueChanged<bool> onPoint;
  final VoidCallback onPick;
  final VoidCallback onChoose;

  bool get _inUse => version.origin == VersionOrigin.inUse;

  List<String> get _titles => switch (version) {
    ConflictVersion(origin: VersionOrigin.inUse) => const [
      "Current version",
      "Current",
    ],
    ConflictVersion(origin: VersionOrigin.before) => const ["Earlier version"],
    ConflictVersion(:final number?) => ["Other version $number"],
    _ => const ["Other version"],
  };

  /// What the version is of where it is one without it: a clip or a note.
  String? get _absent {
    final conflict = version.conflict;
    final isAbsent = conflict.column == null
        ? version.side == null
        : version.isGone;
    return switch (conflict.described) {
      StudioTable.clips when isAbsent => "clip",
      StudioTable.notes when isAbsent => "note",
      _ => null,
    };
  }

  String get _act => switch (_absent) {
    null => _inUse ? "Keep this" : "Use this",
    _ when _inUse => "Leave out",
    final noun => "Remove $noun",
  };

  /// What there is to see of a version other than the one in use.
  String get _seen {
    if (version.change == null) return "No preview";
    final knob = studio.knobOfConflict(version.conflict);
    return knob == null || studio.isRead(knob)
        ? "In preview"
        : "No change here now";
  }

  @override
  Widget build(BuildContext context) {
    final shown = _inUse
        ? !studio.looking
        : studio.looking && studio.lookedAt == version;
    final isUnavailable = version.change == null;
    final sounds =
        version.conflict.table == StudioTable.clips.name &&
        version.change != null &&
        !version.isGone &&
        (version.conflict.column != null || version.side != null);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: onPoint,
        child: Material(
          color: StudioColors.field,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: shown
                ? const BorderSide(color: StudioColors.accent)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            canRequestFocus: false,
            focusColor: Colors.transparent,
            onHover: onPoint,
            onTap: onPick,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  Row(
                    spacing: 6,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _FirstThatFits(
                              _titles,
                              style: 12.0.chrome(
                                weight: 600,
                                color: ChromeColors.muted,
                              ),
                            ),
                            if (!_inUse)
                              Visibility(
                                visible: shown || isUnavailable,
                                maintainSize: true,
                                maintainAnimation: true,
                                maintainState: true,
                                child: Text(
                                  _seen,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: 11.0.chrome(
                                    color: isUnavailable
                                        ? ChromeColors.muted
                                        : StudioColors.accent,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (sounds)
                        IconButton(
                          key: ValueKey(("listen", version.name)),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(
                            width: 32,
                            height: 32,
                          ),
                          style: _tight,
                          tooltip: "Listen to this version",
                          icon: const Icon(Icons.headphones_rounded, size: 17),
                          color: ChromeColors.text,
                          onPressed: () => studio.listenToVersion(version),
                        ),
                      _ChromeButton(
                        key: ValueKey(("choose", version.name)),
                        label: _act,
                        on: true,
                        onPressed: version.change == null ? null : onChoose,
                      ),
                    ],
                  ),
                  _VersionValue(
                    studio: studio,
                    version: version,
                    versions: versions,
                  ),
                  if (version.ends case final ends when ends.isNotEmpty)
                    Text(
                      "This also clears the choice"
                      "${ends.length == 1 ? "" : "s"} for "
                      "${_listed([for (final one in ends) studio.describe(one).what])}.",
                      style: 12.0.chrome(color: StudioColors.problem),
                    ),
                  if (version.problem case final problem?)
                    Text(
                      "This version is unavailable. $problem",
                      style: 12.0.chrome(color: StudioColors.problem),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A version as Studio shows such a value elsewhere, with what sets it apart
/// from the version in use.
class _VersionValue extends StatelessWidget {
  const _VersionValue({
    required this.studio,
    required this.version,
    required this.versions,
  });

  final StudioController studio;
  final ConflictVersion version;
  final List<ConflictVersion> versions;

  StudioConflict get _conflict => version.conflict;

  /// What the other versions say of what this one does, that in use first.
  List<String> _others(String Function(ConflictVersion version) say) => [
    for (final other in versions)
      if (other.name != version.name) say(other),
  ];

  _Said _saidBeside(String Function(ConflictVersion version) say) => _Said(
    say(version),
    others: _others(say),
    marks: version.origin != VersionOrigin.inUse,
  );

  static Object? _valueIn(StudioConflict conflict, Object? side) =>
      switch (side) {
        final Map<String, Object?> row => row[SettingField.value.columnName],
        _ => conflict.column == null ? null : side,
      };

  @override
  Widget build(BuildContext context) {
    final table = _conflict.described;
    if (table == null) {
      return _saidBeside((version) => _conflict.show(version.side));
    }
    if (table.name != StudioTable.settings.name) return _facts(table);
    final setting = StudioSetting.named("${_conflict.key.last}");
    Object? read(Object? side) =>
        setting?.value.load(_valueIn(_conflict, side));
    final value = read(version.side);
    if (studio.knobOfConflict(_conflict) case final knob?) {
      if (knob.kind is TextKind || knob.kind is PartsKind) {
        final coded = studio.codedValueOf(knob);
        String say(ConflictVersion version) {
          final value = read(version.side) ?? coded;
          return knob.problemOf(value) == null
              ? knob.describe(value)
              : "$value";
        }

        SaidParts? partsOf(ConflictVersion version) {
          final value = read(version.side) ?? coded;
          return switch (knob.kind) {
            final PartsKind<Object> kind when knob.problemOf(value) == null =>
              kind.partsOf(kind.load(value)),
            _ => null,
          };
        }

        return _KnobNote(
          knob: knob,
          saved: value,
          coded: coded,
          child: switch (partsOf(version)) {
            final said? => _PartsSaid(
              said,
              others: [
                for (final other in versions)
                  if (other.name != version.name) partsOf(other),
              ],
              marks: version.origin != VersionOrigin.inUse,
            ),
            null => _saidBeside(say),
          },
        );
      }
      return _KnobVersion(
        knob: knob,
        saved: value,
        coded: studio.codedValueOf(knob),
        beside: version.origin == VersionOrigin.inUse
            ? null
            : (saved: read(versions.first.side)),
      );
    }
    return _Said(switch (value) {
      null when _valueIn(_conflict, version.side) != null =>
        "${_valueIn(_conflict, version.side)}",
      null
          when setting == StudioSetting.hold &&
              studio.voiceOf("${_conflict.key.first}") != null =>
        "Follows the voice",
      null => "Talk default",
      final Duration time => studioTime(time),
      final double speed => speedText(speed),
      final value => "$value",
    });
  }

  /// The columns the versions differ in, or that a row was changed in where
  /// another version removed it.
  Widget _facts(StudioTable table) {
    if (version.isGone) return const _Said("Removed", gone: true);
    if (_conflict.column case final column?) {
      return _saidBeside(
        (version) => version.isGone
            ? ""
            : studio.sayCell(table, column, {column: version.side}),
      );
    }
    final row = version.side;
    if (row is! Map<String, Object?>) return const _Said("Removed", gone: true);
    final others = [
      _conflict.base,
      for (final version in versions) version.side,
    ].whereType<Map<String, Object?>>();
    final columns = [
      for (final column in table.columns)
        if (others.any(
          (other) => other[column.columnName] != row[column.columnName],
        ))
          column,
    ];
    return Column(
      children: [
        for (final column in columns)
          _Fact(
            table.wordFor(column.columnName),
            studio.sayCell(table, column.columnName, row),
          ),
      ],
    );
  }
}

/// The first of [texts] there is room for on one line, or the last.
class _FirstThatFits extends StatelessWidget {
  const _FirstThatFits(this.texts, {required this.style});

  final List<String> texts;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Text(
      texts.firstWhere(
        (text) => !_isCut(context, text, style, box.maxWidth, lines: 1),
        orElse: () => texts.last,
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    ),
  );
}

/// Whether [text] needs more than [lines] of [width].
bool _isCut(
  BuildContext context,
  String text,
  TextStyle style,
  double width, {
  required int lines,
}) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: lines,
  )..layout(maxWidth: width);
  final cut = painter.didExceedMaxLines;
  painter.dispose();
  return cut;
}

String _listed(List<String> names) => names.length < 2
    ? names.join()
    : "${names.take(names.length - 1).join(", ")} and ${names.last}";

/// The words of a version. A text there is no room for starts at what sets it
/// apart from the [others], which it marks where it [marks] them, and shows
/// all of it on request.
class _Said extends StatefulWidget {
  const _Said(
    this.text, {
    this.others = const [],
    this.marks = false,
    this.gone = false,
    this.weight = 600,
  });

  final String text;

  /// What the other versions say, that in use first.
  final List<String> others;
  final bool marks;
  final bool gone;
  final double weight;

  @override
  State<_Said> createState() => _SaidState();
}

/// Turns the whole of something long on and off.
class _ShowAll extends StatelessWidget {
  const _ShowAll({required this.isOn, required this.onPressed});

  final bool isOn;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton(
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 4),
        minimumSize: const Size(0, 24),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        foregroundColor: const Color(0xFFC6BAFF),
        textStyle: 12.0.chrome(weight: 550),
      ),
      onPressed: onPressed,
      child: Text(isOn ? "Show less" : "Show all"),
    ),
  );
}

/// The parts of a version under each other, each with its name. Where there are
/// many it has those that differ from the [others], and all on request.
class _PartsSaid extends StatefulWidget {
  const _PartsSaid(this.said, {required this.others, required this.marks});

  final SaidParts said;

  /// What the other versions say, that in use first, with null for one that
  /// has no parts to say.
  final List<SaidParts?> others;
  final bool marks;

  @override
  State<_PartsSaid> createState() => _PartsSaidState();
}

class _PartsSaidState extends State<_PartsSaid> {
  static const _few = 3;

  bool _all = false;

  /// What the other versions say of the part called [name].
  List<String> _beside(String name) => [
    for (final other in widget.others)
      other?.parts.firstWhereOrNull((part) => part.name == name)?.words ?? "",
  ];

  @override
  Widget build(BuildContext context) {
    final _PartsSaid(said: (:parts, :note), :marks) = widget;
    final isLong = parts.length > _few;
    final apart = [
      for (final part in parts)
        if (_beside(part.name).any((words) => words != part.words)) part,
    ];
    final shown = isLong && !_all
        ? (apart.isEmpty ? parts : apart).take(_few)
        : parts;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        for (final (:name, :words) in shown)
          Column(
            key: ValueKey(name),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: 15.0.chrome(weight: 650)),
              _Said(words, others: _beside(name), marks: marks, weight: 450),
            ],
          ),
        if (isLong)
          _ShowAll(isOn: _all, onPressed: () => setState(() => _all = !_all)),
        if (note case final note?)
          Text(note, style: 12.0.chrome(color: ChromeColors.muted)),
      ],
    );
  }
}

class _SaidState extends State<_Said> {
  static const _lines = 6;

  /// How much of what is the same goes before the difference.
  static const _lead = 40;

  bool _all = false;

  /// How many characters of [one] and [other] are the same, from the start.
  static int _shared(String one, String other) {
    final most = min(one.length, other.length);
    var at = 0;
    while (at < most && one[at] == other[at]) {
      at++;
    }
    return at;
  }

  /// Where the text starts to differ from any of the others.
  int get _apart =>
      [
        for (final other in widget.others)
          if (other != widget.text) _shared(widget.text, other),
      ].minOrNull ??
      0;

  /// The words that differ from the version in use.
  ({int start, int end}) get _difference {
    final text = widget.text;
    final used = widget.others.first;
    final start = _shared(text, used);
    var end = text.length;
    var back = used.length;
    while (end > start && back > start && text[end - 1] == used[back - 1]) {
      end--;
      back--;
    }
    final space = RegExp(r"\s");
    return (
      start: start == 0 ? 0 : text.lastIndexOf(space, start - 1) + 1,
      end: switch (text.indexOf(space, end)) {
        -1 => text.length,
        final next => next,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final _Said(:text, :others, :marks, :gone, :weight) = widget;
    final style = 15.0.chrome(
      weight: weight,
      color: gone ? ChromeColors.muted : ChromeColors.text,
    );
    return LayoutBuilder(
      builder: (context, box) {
        if (!_isCut(context, text, style, box.maxWidth, lines: _lines)) {
          return Text(text, style: style);
        }
        final lead = _apart - _lead;
        final from = _all || lead <= 0 ? 0 : text.lastIndexOf(" ", lead) + 1;
        final (:start, :end) = marks && others.isNotEmpty
            ? _difference
            : (start: text.length, end: text.length);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  if (from > 0) const TextSpan(text: "… "),
                  TextSpan(text: text.substring(from, max(from, start))),
                  TextSpan(
                    text: text.substring(max(from, start), max(from, end)),
                    style: const TextStyle(color: StudioColors.accent),
                  ),
                  TextSpan(text: text.substring(max(from, end))),
                ],
              ),
              maxLines: _all ? null : _lines,
              overflow: _all ? null : TextOverflow.ellipsis,
              style: style,
            ),
            _ShowAll(isOn: _all, onPressed: () => setState(() => _all = !_all)),
          ],
        );
      },
    );
  }
}

/// Says under [child], the value of a knob, where it is not one the version
/// saves or not one the talk takes.
class _KnobNote extends StatelessWidget {
  const _KnobNote({
    required this.knob,
    required this.saved,
    required this.coded,
    required this.child,
  });

  final Knob<Object> knob;
  final Object? saved;

  /// What the code gives, as it is saved, which a version without a value has.
  final Object coded;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final problem = knob.problemOf(saved ?? coded);
    if (saved != null && problem == null) return child;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        child,
        Text(
          problem ?? "Talk default",
          style: 12.0.chrome(
            color: problem == null ? ChromeColors.muted : StudioColors.problem,
          ),
        ),
      ],
    );
  }
}

/// The value [saved] of a knob: a colour with its colour, rows with what sets
/// them apart from those [beside] it, and a kind of the talk's own as its own
/// control shows it.
class _KnobVersion extends StatelessWidget {
  const _KnobVersion({
    required this.knob,
    required this.saved,
    required this.coded,
    required this.beside,
  });

  final Knob<Object> knob;
  final Object? saved;

  /// What the code gives, as it is saved, which a version without a value has.
  final Object coded;
  final ({Object? saved})? beside;

  @override
  Widget build(BuildContext context) {
    final value = saved ?? coded;
    final problem = knob.problemOf(value);
    final shown = switch (knob.kind) {
      _ when problem != null => _Said("$value"),
      final RowsKind kind => _RowsVersion(
        fields: kind.fields,
        rows: kind.load(value),
        beside: switch (beside) {
          (:final saved) when knob.problemOf(saved ?? coded) == null =>
            kind.load(saved ?? coded),
          _ => null,
        },
      ),
      final ColorKind kind => _ColorSaid(kind, kind.load(value)),
      NumberKind() ||
      IntegerKind() ||
      DurationKind() ||
      ToggleKind() ||
      ChoiceKind() => _Said(knob.describe(value)),
      final PositionKind kind => _Said(_place(kind.load(value))),
      final BoxKind kind => _Said(_box(kind.load(value))),
      _ => ExcludeFocus(
        child: IgnorePointer(
          child: ControlGuard(
            label: knob.label,
            builder: (context) => knob.build(context, _readOnly(value)),
          ),
        ),
      ),
    };
    return _KnobNote(knob: knob, saved: saved, coded: coded, child: shown);
  }

  static final _number = const NumberKind().show;

  static String _place(Offset at) =>
      "X ${_number(at.dx)}   Y ${_number(at.dy)}";

  static String _box(Rect box) =>
      "${_place(box.topLeft)}   ${_number(box.width)} × ${_number(box.height)}";

  KnobEdit<KnobValues> _readOnly(Object value) {
    final values = KnobValues.saved([knob], (_) => value);
    return KnobEdit(
      label: knob.label,
      value: () => values,
      original: () => values,
      onChange: (_) {},
      onDone: () {},
      onCancel: () {},
    );
  }
}

class _ColorSaid extends StatelessWidget {
  const _ColorSaid(this.kind, this.color);

  final ColorKind kind;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 9,
    children: [
      Container(
        width: 44,
        height: 28,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: StudioColors.raised),
        ),
      ),
      Flexible(child: _Said(kind.show(color))),
    ],
  );
}

/// How a row of a version differs from the version in use.
typedef _RowPair = ({KnobValues? was, KnobValues? now});

/// The [rows] of a version, and where it is laid [beside] another, which of
/// them it changes, adds and removes.
class _RowsVersion extends StatelessWidget {
  const _RowsVersion({
    required this.fields,
    required this.rows,
    required this.beside,
  });

  /// How many rows are shown in full. Of more, those that are the same are
  /// only counted.
  static const _few = 8;

  final List<Knob<Object>> fields;
  final List<KnobValues> rows;
  final List<KnobValues>? beside;

  bool _same(Knob<Object> field, KnobValues? one, KnobValues? other) =>
      const DeepCollectionEquality().equals(
        one?.savedOf(field),
        other?.savedOf(field),
      );

  /// The rows of [was] and of [now] beside each other, with as little
  /// changed, added and removed as there can be. Two rows are the same one,
  /// changed, when they have a field in common.
  List<_RowPair> _aligned(List<KnobValues> was, List<KnobValues> now) {
    double change(KnobValues one, KnobValues other) {
      final differs = fields.where((field) => !_same(field, one, other)).length;
      return differs == fields.length ? 2 : differs / fields.length;
    }

    final cost = List.generate(
      was.length + 1,
      (i) => List.filled(now.length + 1, 0.0),
    );
    for (var i = was.length; i >= 0; i--) {
      for (var j = now.length; j >= 0; j--) {
        if (i == was.length || j == now.length) {
          cost[i][j] = (was.length - i + now.length - j).toDouble();
          continue;
        }
        cost[i][j] = [
          cost[i + 1][j + 1] + change(was[i], now[j]),
          cost[i + 1][j] + 1,
          cost[i][j + 1] + 1,
        ].min;
      }
    }
    final pairs = <_RowPair>[];
    var (i, j) = (0, 0);
    while (i < was.length || j < now.length) {
      if (i < was.length &&
          j < now.length &&
          change(was[i], now[j]) < 2 &&
          cost[i][j] == cost[i + 1][j + 1] + change(was[i], now[j])) {
        pairs.add((was: was[i++], now: now[j++]));
        continue;
      }
      final removes = i < was.length && cost[i][j] == cost[i + 1][j] + 1;
      pairs.add(
        removes ? (was: was[i++], now: null) : (was: null, now: now[j++]),
      );
    }
    return pairs;
  }

  @override
  Widget build(BuildContext context) {
    final pairs = switch (beside) {
      final was? => _aligned(was, rows),
      null => [for (final row in rows) (was: row, now: row)],
    };
    if (pairs.isEmpty) return const _Said("No rows");
    bool isSame(_RowPair pair) =>
        fields.every((field) => _same(field, pair.was, pair.now));
    final shown = beside == null || pairs.length <= _few
        ? pairs
        : pairs.whereNot(isSame).toList();
    final left = pairs.length - shown.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const SizedBox(width: 20),
            for (final field in fields)
              Expanded(
                child: Text(
                  field.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: 11.0.chrome(color: ChromeColors.muted),
                ),
              ),
          ],
        ),
        const SizedBox(height: 2),
        for (final pair in shown) _row(pair),
        if (left > 0)
          Padding(
            padding: const EdgeInsets.only(left: 20, top: 3),
            child: Text(
              left == 1 ? "1 unchanged row" : "$left unchanged rows",
              style: 12.0.chrome(color: ChromeColors.muted),
            ),
          ),
      ],
    );
  }

  Widget _row(_RowPair pair) {
    final (:was, :now) = pair;
    final row = now ?? was!;
    final (icon, word) = switch (pair) {
      (was: null, now: _) => (Icons.add_rounded, "Added"),
      (was: _, now: null) => (Icons.remove_rounded, "Removed"),
      _ when fields.every((field) => _same(field, was, now)) => (null, null),
      _ => (Icons.edit_rounded, "Changed"),
    };
    final gone = now == null;
    return Semantics(
      label: word,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 20,
              child: switch (icon) {
                final icon? => Tooltip(
                  message: word,
                  child: Icon(
                    icon,
                    size: 14,
                    color: gone ? ChromeColors.muted : StudioColors.accent,
                  ),
                ),
                null => null,
              },
            ),
            for (final field in fields)
              Expanded(
                child: _cell(
                  field,
                  row,
                  gone: gone,
                  differs: !gone && !_same(field, was, now),
                  isWhole: beside == null || icon != null,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _cell(
    Knob<Object> field,
    KnobValues row, {
    required bool gone,
    required bool differs,
    required bool isWhole,
  }) => Padding(
    padding: const EdgeInsets.only(right: 6),
    child: Row(
      spacing: 5,
      children: [
        if (row.read(field) case final Color color)
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: StudioColors.raised),
            ),
          ),
        Flexible(
          child: Text(
            field.describe(row.savedOf(field)),
            maxLines: isWhole ? null : 2,
            overflow: isWhole ? null : TextOverflow.ellipsis,
            style: 13.0
                .chrome(
                  weight: differs ? 650 : 500,
                  color: gone
                      ? ChromeColors.muted
                      : differs
                      ? StudioColors.accent
                      : ChromeColors.text,
                )
                .copyWith(decoration: gone ? TextDecoration.lineThrough : null),
          ),
        ),
      ],
    ),
  );
}

/// The [child] of the inspector, which scrolls, and under it how many versions
/// of the choice in [panel] are still below what is in view.
class _VersionsBelow extends StatefulWidget {
  const _VersionsBelow({required this.panel, required this.child});

  final GlobalKey panel;
  final Widget child;

  @override
  State<_VersionsBelow> createState() => _VersionsBelowState();
}

class _VersionsBelowState extends State<_VersionsBelow> {
  /// How much of a card has to be in view to see that it is there: its title.
  static const _head = 24.0;

  final _view = GlobalKey();
  final _scroll = ScrollController();
  final _below = ValueNotifier(0);

  @override
  void initState() {
    super.initState();
    _countSoon();
  }

  @override
  void didUpdateWidget(_VersionsBelow oldWidget) {
    super.didUpdateWidget(oldWidget);
    _countSoon();
  }

  @override
  void dispose() {
    _scroll.dispose();
    _below.dispose();
    super.dispose();
  }

  void _countSoon() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _below.value = _hidden.length;
  });

  /// The cards whose title is below what is in view, the nearest first.
  List<RenderBox> get _hidden {
    final view = _view.currentContext!.findRenderObject()! as RenderBox;
    final cards = <RenderBox>[];
    void find(Element element) {
      if (element.widget is! _VersionCard) {
        return element.visitChildElements(find);
      }
      final card = element.renderObject! as RenderBox;
      final head = card.localToGlobal(const Offset(0, _head), ancestor: view);
      if (head.dy > view.size.height) cards.add(card);
    }

    widget.panel.currentContext?.visitChildElements(find);
    return cards;
  }

  void _goOn() {
    final next = _hidden.firstOrNull;
    if (next == null) return;
    final view = RenderAbstractViewport.of(next);
    final to = min(
      view.getOffsetToReveal(next, 1).offset,
      view.getOffsetToReveal(next, 0).offset,
    );
    unawaited(
      _scroll.animateTo(
        min(to, _scroll.position.maxScrollExtent),
        duration: 180.ms,
        curve: Curves.easeOut,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => NotificationListener<Notification>(
    onNotification: (notification) {
      if (notification is ScrollUpdateNotification ||
          notification is ScrollMetricsNotification) {
        _countSoon();
      }
      return false;
    },
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            key: _view,
            controller: _scroll,
            child: widget.child,
          ),
        ),
        ValueListenableBuilder(
          valueListenable: _below,
          builder: (context, below, _) => below == 0
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Material(
                    key: const ValueKey("versions_below"),
                    color: StudioColors.field,
                    borderRadius: BorderRadius.circular(8),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      canRequestFocus: false,
                      onTap: _goOn,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          spacing: 4,
                          children: [
                            Text(
                              below == 1
                                  ? "1 more version below"
                                  : "$below more versions below",
                              style: 12.0.chrome(weight: 600),
                            ),
                            const Icon(
                              Icons.arrow_downward_rounded,
                              size: 14,
                              color: ChromeColors.text,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
        ),
      ],
    ),
  );
}
