part of "studio_screen.dart";

final _tight = IconButton.styleFrom(
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
);

/// What a git merge left with more than one version, one at a time: what it is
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
            Text(switch (conflict.versions.length) {
              2 =>
                "A merge found two versions of this. Both stay until you "
                    "choose.",
              final count =>
                "Merges found $count versions of this. All of them stay until "
                    "you choose.",
            }, style: 12.0.chrome(color: ChromeColors.muted)),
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
                "All ${all.length} at once",
                style: 12.0.chrome(color: ChromeColors.muted),
              ),
              for (final (origin, words) in [
                (VersionOrigin.inUse, "Keep everything as it is now"),
                (VersionOrigin.other, "Use the other version everywhere"),
              ])
                TextButton(
                  key: ValueKey(("every", origin)),
                  style: TextButton.styleFrom(
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    foregroundColor: ChromeColors.text,
                    textStyle: 13.0.chrome(weight: 550),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  onPressed: () => _choose(() => _studio.chooseEvery(origin)),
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

  String get _title => switch (version) {
    ConflictVersion(origin: VersionOrigin.inUse) => "In use now",
    ConflictVersion(origin: VersionOrigin.before) => "Before the last edit",
    ConflictVersion(:final number?) => "Other version $number",
    _ => "The other version",
  };

  @override
  Widget build(BuildContext context) {
    final shown = _inUse
        ? studio.lookedAt == null || studio.lookedAt == version
        : studio.lookedAt == version;
    final onSlide = studio.knobOfConflict(version.conflict) != null;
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
                            Text(
                              _title,
                              style: 12.0.chrome(
                                weight: 600,
                                color: ChromeColors.muted,
                              ),
                            ),
                            Visibility.maintain(
                              visible: shown,
                              child: Text(
                                onSlide ? "On the slide" : "On the timeline",
                                style: 11.0.chrome(color: StudioColors.accent),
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
                        label: _inUse ? "Keep this" : "Use this",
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
                      "This also removes what else you can choose: "
                      "${ends.map((one) => studio.describe(one).what).join(", ")}",
                      style: 12.0.chrome(color: StudioColors.problem),
                    ),
                  if (version.problem case final problem?)
                    Text(
                      "This version does not fit any more. $problem",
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

  static Object? _valueIn(StudioConflict conflict, Object? side) =>
      switch (side) {
        final Map<String, Object?> row => row[SettingField.value.columnName],
        _ => conflict.column == null ? null : side,
      };

  @override
  Widget build(BuildContext context) {
    final table = _conflict.described;
    if (table == null) return _Said(_conflict.show(version.side));
    if (table.name != StudioTable.settings.name) return _facts(table);
    final setting = StudioSetting.named("${_conflict.key.last}");
    Object? read(Object? side) =>
        setting?.value.load(_valueIn(_conflict, side));
    final value = read(version.side);
    if (studio.knobOfConflict(_conflict) case final knob?) {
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
      null => "What the code says",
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
      return _Said(_said(table, column, {column: version.side}));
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
            _conflict.wordFor(column.columnName),
            _said(table, column.columnName, row),
          ),
      ],
    );
  }

  String _said(StudioTable table, String name, Map<String, Object?> row) {
    final column = table.column(name);
    final value = column?.kindIn(row)?.load(row[name]) ?? column?.fallback;
    return switch (value) {
      null => "Not set",
      final Duration time => studioTime(time),
      final double gain => StudioValue.decibels.show(gain),
      final bool on => on ? "On" : "Off",
      final String hash when name == ClipField.sound.columnName =>
        studio.nameOfSound(hash) ?? hash,
      final String key when name == ClipField.key.columnName => studioName(key),
      final value => "$value",
    };
  }
}

class _Said extends StatelessWidget {
  const _Said(this.text, {this.gone = false});

  final String text;
  final bool gone;

  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: 6,
    overflow: TextOverflow.ellipsis,
    style: 15.0.chrome(
      weight: 600,
      color: gone ? ChromeColors.muted : ChromeColors.text,
    ),
  );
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
      ChoiceKind() ||
      TextKind() => _Said(knob.describe(value)),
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
    if (saved != null && problem == null) return shown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        shown,
        Text(
          problem == null
              ? "What the code says"
              : "The talk does not take this. $problem",
          style: 12.0.chrome(
            color: problem == null ? ChromeColors.muted : StudioColors.problem,
          ),
        ),
      ],
    );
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
              left == 1 ? "1 row is the same" : "$left rows are the same",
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
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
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
