part of "studio_screen.dart";

const _takeInk = Color(0xFFB9AFFF);
const _detourInk = Color(0xFFE8B45E);
const _outcomeInk = Color(0xFF6BD6A8);
const _problemInk = Color(0xFFFF9C8A);

/// The recorded performances of a talk: their list, and the open one with
/// its slides, its visits in the order they were performed and its edits.
class _TakeWorkspace extends StatefulWidget {
  const _TakeWorkspace({
    required this.takes,
    required this.onPerform,
    required this.onFilm,
    required this.onLeaveField,
  });

  final StudioTakes takes;
  final VoidCallback? onPerform;
  final VoidCallback? onFilm;
  final VoidCallback onLeaveField;

  @override
  State<_TakeWorkspace> createState() => _TakeWorkspaceState();
}

class _TakeWorkspaceState extends State<_TakeWorkspace>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  Brightness _brightness = Brightness.light;

  StudioTakes get _takes => widget.takes;

  @override
  void initState() {
    super.initState();
    _takes.addListener(_changed);
  }

  @override
  void dispose() {
    _takes.removeListener(_changed);
    _ticker.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _brightness = Theme.of(context).brightness;
    _drawPreview();
  }

  /// Has the archived code draw in the theme of this screen, once this frame
  /// is built.
  void _drawPreview() {
    final preview = _takes.preview;
    if (preview == null || preview.brightness == _brightness) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _takes.preview?.drawIn(_brightness);
    });
  }

  void _tick(Duration elapsed) {
    final step = elapsed - _last;
    _last = elapsed;
    _takes.advance(step);
  }

  void _changed() {
    final ticking = _takes.playing && !_takes.preparing;
    if (ticking && !_ticker.isActive) {
      _last = Duration.zero;
      unawaited(_ticker.start());
    }
    if (!ticking && _ticker.isActive) _ticker.stop();
    _drawPreview();
    setState(() {});
  }

  Future<void> _remove(TakeEntry entry) async {
    final remove = await showDialog<bool>(
      context: context,
      builder: (context) => _TakeDialog(
        title: "Remove this take?",
        text:
            "The recording and its edits are deleted from this computer. This "
            "cannot be undone.",
        actions: [
          _ChromeButton(
            label: "Keep it",
            onPressed: () => Navigator.of(context).pop(false),
          ),
          _ChromeButton(
            key: const ValueKey("take_remove_confirm"),
            label: "Remove",
            on: true,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (remove ?? false) await _takes.remove(entry.id);
    widget.onLeaveField();
  }

  Future<void> _export() async {
    if (_takes.playing) _takes.togglePlay();
    await showDialog<void>(
      context: context,
      builder: (_) => _TakeExportDialog(takes: _takes),
    );
    widget.onLeaveField();
  }

  @override
  Widget build(BuildContext context) {
    final open = _takes.opened != null;
    return LayoutBuilder(
      builder: (context, size) {
        final wide = size.maxWidth >= 1060;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (wide || !open)
              SizedBox(
                width: open ? 250 : min(420, size.maxWidth),
                child: _TakeList(
                  takes: _takes,
                  onPerform: widget.onPerform,
                  onRemove: _remove,
                ),
              ),
            if (open) ...[
              const VerticalDivider(width: 1, color: ChromeColors.line),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _TakeSlideView(takes: _takes)),
                    _TakeTransport(takes: _takes, onExport: _export),
                    SizedBox(height: 170, child: _TakeTimeline(takes: _takes)),
                  ],
                ),
              ),
              const VerticalDivider(width: 1, color: ChromeColors.line),
              SizedBox(
                width: min(290, size.maxWidth * .4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!wide ||
                        widget.onFilm != null ||
                        _takes.resolved.visibleOutcomes.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.all(10),
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          runSpacing: 6,
                          children: [
                            if (_takes.resolved.visibleOutcomes.isNotEmpty)
                              _ChromeButton(
                                key: const ValueKey("take_browse"),
                                label: "Outcomes",
                                icon: Icons.search_rounded,
                                onPressed: () {
                                  if (_takes.playing) _takes.togglePlay();
                                  unawaited(
                                    showDialog<void>(
                                      context: context,
                                      builder: (_) => _OutcomeBrowser(_takes),
                                    ),
                                  );
                                },
                              ),
                            if (!wide)
                              _ChromeButton(
                                label: "All takes",
                                onPressed: () => unawaited(_takes.close()),
                              ),
                            if (widget.onFilm case final film?)
                              _ChromeButton(
                                key: const ValueKey("take_film"),
                                label: "Export film",
                                icon: Icons.movie_outlined,
                                on: true,
                                onPressed: film,
                              ),
                          ],
                        ),
                      ),
                    Expanded(child: _TakeInspector(takes: _takes)),
                  ],
                ),
              ),
            ] else if (wide)
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Text(
                      "A take is a performance as you gave it: every step, "
                      "detour and answer at the moment it happened. Nothing is "
                      "recorded until you ask, and takes stay on this computer.",
                      textAlign: TextAlign.center,
                      style: 15.0.chrome(color: ChromeColors.muted),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _TakeList extends StatelessWidget {
  const _TakeList({
    required this.takes,
    required this.onPerform,
    required this.onRemove,
  });

  final StudioTakes takes;
  final VoidCallback? onPerform;
  final ValueChanged<TakeEntry> onRemove;

  static String _nameOf(TakeEntry entry) {
    final started = entry.started?.toLocal();
    if (started == null) return entry.id;
    String two(int number) => "$number".padLeft(2, "0");
    return "${started.year}-${two(started.month)}-${two(started.day)} "
        "${two(started.hour)}:${two(started.minute)}";
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFF15181F),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: _ChromeButton(
            key: const ValueKey("take_record"),
            label: "Record a performance",
            icon: Icons.fiber_manual_record_rounded,
            on: true,
            onPressed: onPerform,
          ),
        ),
        if (takes.opened == null)
          if (takes.message case final message?)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Text(message, style: 13.0.chrome(color: _problemInk)),
            ),
        Expanded(
          child: takes.entries.isEmpty
              ? Center(
                  child: Text(
                    "No takes yet",
                    style: 13.0.chrome(color: ChromeColors.muted),
                  ),
                )
              : ListView(
                  children: [
                    for (final entry in takes.entries)
                      _TakeRow(
                        key: ValueKey("take:${entry.id}"),
                        entry: entry,
                        name: _nameOf(entry),
                        isOpen: takes.opened?.take.id == entry.id,
                        onOpen: () => unawaited(takes.open(entry.id)),
                        onRemove: () => onRemove(entry),
                      ),
                  ],
                ),
        ),
      ],
    ),
  );
}

class _TakeRow extends StatelessWidget {
  const _TakeRow({
    required this.entry,
    required this.name,
    required this.isOpen,
    required this.onOpen,
    required this.onRemove,
    super.key,
  });

  final TakeEntry entry;
  final String name;
  final bool isOpen;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Material(
    color: isOpen ? const Color(0xFF2C303A) : Colors.transparent,
    child: InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: 14.0.chrome(weight: 600)),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (entry.length case final length?) length.browserLabel,
                      if (entry.length != null) "${entry.visits} visits",
                      if (!entry.isWhole) "not whole",
                    ].join(", "),
                    style: 12.0.chrome(
                      color: entry.isWhole ? ChromeColors.muted : _problemInk,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: "Remove this take",
              icon: const Icon(Icons.delete_outline_rounded, size: 17),
              color: ChromeColors.muted,
              onPressed: onRemove,
            ),
          ],
        ),
      ),
    ),
  );
}

class _TakeSlideView extends StatelessWidget {
  const _TakeSlideView({required this.takes, this.preview});

  final StudioTakes takes;
  final ResolvedTake? preview;

  @override
  Widget build(BuildContext context) {
    final size = takes.deck.canvasSize;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: AspectRatio(
          aspectRatio: size.width / size.height,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: ChromeColors.line),
            ),
            child: ClipRect(
              child: FittedBox(
                child: TakePicture(takes: takes, draft: preview),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TakeTransport extends StatelessWidget {
  const _TakeTransport({required this.takes, required this.onExport});

  final StudioTakes takes;
  final VoidCallback onExport;

  String _labelOf(TakeRecord record) => switch (record) {
    TakeVisit(:final key) => key,
    TakeCue(:final key) => key,
    TakeOutcome() => record.label(takes.deck),
    TakeCancel(:final reason) => "stopped: $reason",
    _ => "",
  };

  @override
  Widget build(BuildContext context) {
    final message = takes.message;
    final last = takes.last;
    return ColoredBox(
      color: const Color(0xFF191C23),
      child: LayoutBuilder(
        builder: (context, box) {
          final compact = box.maxWidth < 610;
          final status = message ?? (last == null ? "" : _labelOf(last));
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 46,
                child: Row(
                  children: [
                    const SizedBox(width: 10),
                    if (box.maxWidth >= 400)
                      _IconAction(
                        name: "take_back",
                        label: "Visit before",
                        icon: Icons.skip_previous_rounded,
                        onPressed: () => takes.jumpVisit(forward: false),
                      ),
                    _IconAction(
                      name: "take_play",
                      label: takes.playing ? "Stop" : "Play",
                      icon: takes.playing
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      onPressed: takes.togglePlay,
                    ),
                    if (box.maxWidth >= 400)
                      _IconAction(
                        name: "take_next",
                        label: "Next visit",
                        icon: Icons.skip_next_rounded,
                        onPressed: () => takes.jumpVisit(forward: true),
                      ),
                    const SizedBox(width: 8),
                    if (!compact)
                      Text(
                        "${studioTime(takes.playhead)} / "
                        "${studioTime(takes.resolved.length)}",
                        style: 13.0.chrome(weight: 600),
                      ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        compact ? studioTime(takes.playhead) : status,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: 12.0.chrome(color: ChromeColors.muted),
                      ),
                    ),
                    if (takes.hasLostEdit && !compact)
                      _ChromeButton(
                        key: const ValueKey("take_repeat"),
                        label: "Make it again",
                        onPressed: takes.repeatLostEdit,
                      ),
                    _IconAction(
                      name: "take_undo",
                      label: "Undo",
                      icon: Icons.undo_rounded,
                      onPressed: takes.branch.steps.isEmpty ? null : takes.undo,
                    ),
                    _IconAction(
                      name: "take_redo",
                      label: "Redo",
                      icon: Icons.redo_rounded,
                      onPressed: takes.branch.undone.isEmpty
                          ? null
                          : takes.redo,
                    ),
                    const SizedBox(width: 6),
                    _ChromeButton(
                      key: const ValueKey("take_export"),
                      label: "Share",
                      icon: Icons.ios_share_rounded,
                      onPressed: onExport,
                    ),
                    const SizedBox(width: 12),
                  ],
                ),
              ),
              if (compact && (status.isNotEmpty || takes.hasLostEdit))
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          status,
                          style: 12.0.chrome(color: ChromeColors.muted),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (takes.hasLostEdit)
                        _ChromeButton(
                          key: const ValueKey("take_repeat"),
                          label: "Make it again",
                          onPressed: takes.repeatLostEdit,
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _IconAction extends StatelessWidget {
  const _IconAction({
    required this.name,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String name;
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    key: ValueKey(name),
    tooltip: label,
    icon: Icon(icon, size: 20),
    color: ChromeColors.text,
    disabledColor: ChromeColors.line,
    onPressed: onPressed,
  );
}

/// The visits of the open take in the order they play, each as long as it
/// lasts, with the outcomes of each below it. A detour sits lower than what
/// it left.
class _TakeTimeline extends StatefulWidget {
  const _TakeTimeline({required this.takes});

  final StudioTakes takes;

  @override
  State<_TakeTimeline> createState() => _TakeTimelineState();
}

class _TakeTimelineState extends State<_TakeTimeline> {
  final _scroll = ScrollController();
  double _zoom = 1;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final takes = widget.takes;
    final resolved = takes.resolved;
    final length = resolved.length;
    return ColoredBox(
      color: const Color(0xFF13161C),
      child: LayoutBuilder(
        builder: (context, size) {
          final width = (size.maxWidth - 32) * _zoom;
          double x(Duration time) => length == Duration.zero
              ? 0
              : width * time.inMicroseconds / length.inMicroseconds;
          Duration timeAt(double x) =>
              length * (x / width).clamp(0, 1).toDouble();
          return Stack(
            children: [
              Positioned.fill(
                child: SingleChildScrollView(
                  controller: _scroll,
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SizedBox(
                    width: width,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 0,
                          height: 34,
                          child: GestureDetector(
                            key: const ValueKey("take_ruler"),
                            behavior: HitTestBehavior.opaque,
                            onTapDown: (at) =>
                                takes.seek(timeAt(at.localPosition.dx)),
                            onHorizontalDragUpdate: (at) =>
                                takes.seek(timeAt(at.localPosition.dx)),
                            child: const Align(
                              alignment: Alignment.bottomCenter,
                              child: Divider(
                                height: 1,
                                color: ChromeColors.line,
                              ),
                            ),
                          ),
                        ),
                        for (final part in resolved.segments)
                          Positioned(
                            left: x(part.start),
                            width: max(2, x(part.end) - x(part.start) - 1),
                            top: part.visit.entry == VisitEntry.back ? 62 : 44,
                            height: 40,
                            child: _VisitBlock(
                              key: ValueKey("take_visit:${part.visit.id}"),
                              part: part,
                              isSelected: takes.selectedVisit == part.visit.id,
                              onTap: () {
                                takes
                                  ..select(visit: part.visit.id)
                                  ..seek(part.start);
                              },
                            ),
                          ),
                        for (final outcome in resolved.visibleOutcomes)
                          if (outcome.output case final at?)
                            Positioned(
                              left:
                                  x(at < Duration.zero ? Duration.zero : at) -
                                  9,
                              top: 112,
                              child: _OutcomeMark(
                                key: ValueKey("take_outcome:${outcome.id}"),
                                outcome: outcome,
                                label: outcome.record.label(takes.deck),
                                isSelected: takes.selectedOutcome == outcome.id,
                                onTap: () {
                                  takes
                                    ..select(outcome: outcome.id)
                                    ..seek(at);
                                },
                              ),
                            ),
                        Positioned(
                          key: const ValueKey("take_playhead"),
                          left: x(takes.playhead) - 1,
                          top: 0,
                          bottom: 0,
                          width: 2,
                          child: const IgnorePointer(
                            child: ColoredBox(color: Color(0xFFE8ECF2)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 8,
                bottom: 2,
                child: Row(
                  children: [
                    _IconAction(
                      name: "take_zoom_out",
                      label: "Zoom out",
                      icon: Icons.zoom_out_rounded,
                      onPressed: _zoom <= 1
                          ? null
                          : () => setState(() => _zoom /= 2),
                    ),
                    _IconAction(
                      name: "take_zoom_in",
                      label: "Zoom in",
                      icon: Icons.zoom_in_rounded,
                      onPressed: _zoom >= 64
                          ? null
                          : () => setState(() => _zoom *= 2),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _VisitBlock extends StatelessWidget {
  const _VisitBlock({
    required this.part,
    required this.isSelected,
    required this.onTap,
    super.key,
  });

  final TakeSegment part;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDetour = part.visit.entry == VisitEntry.back;
    final ink = isDetour ? _detourInk : _takeInk;
    return Tooltip(
      message: "${part.visit.key}, ${part.visit.entry.label}",
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          clipBehavior: Clip.hardEdge,
          decoration: BoxDecoration(
            color: ink.withValues(alpha: isSelected ? .55 : .22),
            border: Border.all(color: isSelected ? ink : Colors.transparent),
            borderRadius: BorderRadius.circular(5),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          alignment: Alignment.centerLeft,
          child: Text(
            part.visit.key,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.clip,
            style: 12.0.chrome(weight: 600),
          ),
        ),
      ),
    );
  }
}

class _OutcomeMark extends StatelessWidget {
  const _OutcomeMark({
    required this.outcome,
    required this.label,
    required this.isSelected,
    required this.onTap,
    super.key,
  });

  final ResolvedOutcome outcome;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: GestureDetector(
      onTap: onTap,
      child: Icon(
        outcome.corrects == null ? Icons.circle : Icons.undo_rounded,
        size: 18,
        color: isSelected ? ChromeColors.text : _outcomeInk,
      ),
    ),
  );
}

extension on VisitEntry {
  String get label => switch (this) {
    VisitEntry.start => "where the take started",
    VisitEntry.next => "reached with next",
    VisitEntry.back => "looked at again",
    VisitEntry.resume => "gone on with",
    VisitEntry.restart => "started anew",
    VisitEntry.jump => "jumped to",
    VisitEntry.reload => "shown again after the talk changed",
  };
}

class _TakeInspector extends StatelessWidget {
  const _TakeInspector({required this.takes});

  final StudioTakes takes;

  @override
  Widget build(BuildContext context) {
    final resolved = takes.resolved;
    final outcome = takes.opened!.take.outcomes[takes.selectedOutcome];
    final part = resolved.segments
        .where((part) => part.visit.id == takes.selectedVisit)
        .firstOrNull;
    return ColoredBox(
      color: const Color(0xFF15181F),
      child: ListView(
        key: ValueKey((takes.selectedVisit, takes.selectedOutcome)),
        padding: const EdgeInsets.all(16),
        children: [
          for (final conflict in resolved.conflicts)
            _ConflictCard(takes: takes, conflict: conflict),
          if (outcome != null)
            ..._outcomeRows(context, outcome)
          else if (part != null)
            ..._visitRows(part)
          else
            ..._takeRows(),
        ],
      ),
    );
  }

  List<Widget> _takeRows() => [
    _TakeHeading(takes.opened!.take.manifest.title),
    _Compared(
      label: "Length",
      before: studioTime(takes.original.length),
      after: studioTime(takes.resolved.length),
    ),
    _Compared(
      label: "Visits",
      before: "${takes.original.segments.length}",
      after: "${takes.resolved.segments.length}",
    ),
    _Compared(
      label: "Outcomes",
      before: "${takes.original.visibleOutcomes.length}",
      after: "${takes.resolved.visibleOutcomes.length}",
    ),
    const SizedBox(height: 12),
    _TakeButtons([
      _ChromeButton(
        key: const ValueKey("take_trim_start"),
        label: "Start here",
        onPressed: () => takes.trimToPlayhead(start: true),
      ),
      _ChromeButton(
        key: const ValueKey("take_trim_end"),
        label: "End here",
        onPressed: () => takes.trimToPlayhead(start: false),
      ),
    ]),
    Text(
      takes.isSaved ? "Every edit is saved" : "Saving",
      style: 12.0.chrome(color: ChromeColors.muted),
    ),
    if (takes.warnings.isNotEmpty) const SizedBox(height: 18),
    for (final warning in takes.warnings)
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(warning, style: 13.0.chrome(color: _detourInk)),
      ),
  ];

  List<Widget> _visitRows(TakeSegment part) {
    final visit = part.visit;
    final take = takes.opened!.take;
    final recorded = take.endOf(visit) - visit.at;
    final retimed = takes.branch.edits
        .whereType<RetimeVisit>()
        .where((edit) => edit.visit == visit.id)
        .lastOrNull;
    final cut = [
      for (final record in take.records)
        if (record case TakeCue(
          reached: false,
          visit: final id,
          :final key,
        ) when id == visit.id)
          key,
    ];
    return [
      _TakeHeading(visit.key),
      Text(visit.entry.label, style: 13.0.chrome(color: ChromeColors.muted)),
      const SizedBox(height: 12),
      _Compared(
        label: "Starts",
        before: studioTime(visit.at),
        after: studioTime(part.start),
      ),
      _TimeField(
        key: const ValueKey("take_visit_length"),
        label: "Lasts",
        value: retimed?.length ?? recorded,
        from: null,
        onSet: (length) => takes.retime(visit.id, length),
        onReset: retimed == null
            ? null
            : () => takes.retime(visit.id, recorded),
      ),
      const SizedBox(height: 12),
      _TakeButtons([
        _ChromeButton(
          key: const ValueKey("take_cut_visit"),
          label: "Cut this visit",
          onPressed: takes.removeSelected,
        ),
      ]),
      if (cut.isNotEmpty) ...[
        Text("Skipped", style: 13.0.chrome(weight: 600)),
        for (final key in cut)
          Text(key, style: 12.0.chrome(color: ChromeColors.muted)),
      ],
    ];
  }

  List<Widget> _outcomeRows(BuildContext context, TakeOutcome outcome) {
    final resolved = takes.resolved.outcomes
        .where((each) => each.id == outcome.id)
        .firstOrNull;
    final output = resolved?.output;
    final current = resolved?.record ?? outcome;
    final fields = current.fields(takes.deck);
    return [
      _TakeHeading(current.label(takes.deck)),
      Text(
        "By ${outcome.origin.name}"
        "${outcome.corrects == null ? "" : ", takes back an earlier one"}",
        style: 13.0.chrome(color: ChromeColors.muted),
      ),
      const SizedBox(height: 12),
      for (final field in fields)
        _Compared(
          label: field.label,
          before: _display(field, outcome.result[field.name]),
          after: _display(field, current.result[field.name]),
        ),
      for (final MapEntry(:key, :value) in current.result.entries)
        if (!fields.any((p) => p.name == key))
          Text(
            "$key: $value",
            style: 13.0.chrome(),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
      const SizedBox(height: 12),
      _Compared(
        label: "At",
        before: studioTime(outcome.at),
        after: output == null ? "left out" : studioTime(output),
      ),
      const SizedBox(height: 12),
      _TakeButtons([
        if (fields.isNotEmpty && resolved != null && output != null)
          _ChromeButton(
            key: const ValueKey("take_edit_outcome"),
            label: "Edit outcome",
            icon: Icons.edit_outlined,
            on: true,
            onPressed: () {
              if (takes.playing) takes.togglePlay();
              takes.seek(output);
              unawaited(
                showDialog<void>(
                  context: context,
                  builder: (_) => _OutcomeDialog(
                    takes: takes,
                    outcome: resolved,
                    fields: fields,
                  ),
                ),
              );
            },
          ),
        _ChromeButton(
          key: const ValueKey("take_move_outcome"),
          label: "Move to the playhead",
          onPressed: takes.moveSelectedOutcome,
        ),
        _ChromeButton(
          key: const ValueKey("take_drop_outcome"),
          label: "Leave out",
          onPressed: resolved == null ? null : takes.removeSelected,
        ),
      ]),
    ];
  }
}

class _TakeHeading extends StatelessWidget {
  const _TakeHeading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(text, style: 16.0.chrome(weight: 650)),
  );
}

class _TakeButtons extends StatelessWidget {
  const _TakeButtons(this.buttons);

  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Wrap(spacing: 8, runSpacing: 8, children: buttons),
  );
}

/// A value as it was performed and, when the edits change it, as it is now.
class _Compared extends StatelessWidget {
  const _Compared({
    required this.label,
    required this.before,
    required this.after,
  });

  final String label;
  final String before;
  final String after;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        SizedBox(
          width: 74,
          child: Text(label, style: 13.0.chrome(color: ChromeColors.muted)),
        ),
        Flexible(child: Text(before, style: 13.0.chrome(weight: 600))),
        if (after != before) ...[
          const Icon(
            Icons.arrow_right_alt_rounded,
            size: 18,
            color: ChromeColors.muted,
          ),
          Flexible(
            child: Text(
              after,
              style: 13.0.chrome(weight: 600, color: _takeInk),
            ),
          ),
        ],
      ],
    ),
  );
}

class _ConflictCard extends StatelessWidget {
  const _ConflictCard({required this.takes, required this.conflict});

  final StudioTakes takes;
  final TakeConflict conflict;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: _problemInk.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(conflict.message, style: 13.0.chrome()),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (:label, :edits) in conflict.resolutions)
              _ChromeButton(label: label, onPressed: () => takes.edit(edits)),
            if (conflict.resolutions.isEmpty)
              _ChromeButton(label: "Undo", onPressed: takes.undo),
          ],
        ),
      ],
    ),
  );
}

class _TakeDialog extends StatelessWidget {
  const _TakeDialog({
    required this.title,
    required this.text,
    required this.actions,
    this.child,
  });

  final String title;
  final String text;
  final List<Widget> actions;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: Colors.transparent,
    child: ChromeSurface(
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Material(
          type: MaterialType.transparency,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: 17.0.chrome(weight: 650)),
                const SizedBox(height: 10),
                Text(text, style: 14.0.chrome(color: ChromeColors.muted)),
                ?child,
                const SizedBox(height: 18),
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(spacing: 8, children: actions),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Asks what of the take may be shared: nothing by name until the editor
/// says so.
class _TakeExportDialog extends StatefulWidget {
  const _TakeExportDialog({required this.takes});

  final StudioTakes takes;

  @override
  State<_TakeExportDialog> createState() => _TakeExportDialogState();
}

class _TakeExportDialogState extends State<_TakeExportDialog> {
  final _title = TextEditingController();
  final _approved = <(String, String)>{};

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  TakeDisclosure get _disclosure {
    final title = _title.text.trim();
    final fields = <String, Set<String>>{};
    for (final (operation, field) in _approved) {
      (fields[operation] ??= {}).add(field);
    }
    return TakeDisclosure(title: title.isEmpty ? null : title, fields: fields);
  }

  Future<void> _save() async {
    final saved = await widget.takes.export(_disclosure);
    if (saved && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final blockers = widget.takes.blockersOf(_disclosure);
    return _TakeDialog(
      title: "Share this take",
      text:
          "The file holds the numbers of the slides and stages and the "
          "edited times. Names, the title and results stay out unless you add "
          "them here.",
      actions: [
        _ChromeButton(
          label: "Cancel",
          onPressed: () => Navigator.of(context).pop(),
        ),
        _ChromeButton(
          key: const ValueKey("take_export_save"),
          label: "Save",
          on: true,
          onPressed: blockers.isEmpty ? () => unawaited(_save()) : null,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 14),
          TextField(
            key: const ValueKey("take_export_title"),
            controller: _title,
            style: 14.0.chrome(),
            decoration: InputDecoration(
              hintText: "A title to share, or nothing",
              hintStyle: 14.0.chrome(color: ChromeColors.muted),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          for (final MapEntry(key: operation, value: fields)
              in widget.takes.fields.entries)
            for (final field in fields)
              CheckboxListTile(
                key: ValueKey("take_share:$operation/$field"),
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text("$field of $operation", style: 13.0.chrome()),
                value: _approved.contains((operation, field)),
                onChanged: (approved) => setState(() {
                  (approved ?? false)
                      ? _approved.add((operation, field))
                      : _approved.remove((operation, field));
                }),
              ),
          for (final blocker in blockers)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(blocker, style: 13.0.chrome(color: _problemInk)),
            ),
        ],
      ),
    );
  }
}

class _TakeKeyHints extends StatelessWidget {
  const _TakeKeyHints();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: ChromeColors.line)),
    ),
    child: const SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Wrap(
        spacing: 18,
        children: [
          ChromeKeyHint(keys: ["Space"], label: "play / stop"),
          ChromeKeyHint(keys: ["Shift", "Left"], label: "visit before"),
          ChromeKeyHint(keys: ["Shift", "Right"], label: "next visit"),
          ChromeKeyHint(keys: ["I", "O"], label: "start / end here"),
          ChromeKeyHint(keys: ["Delete"], label: "leave out"),
          ChromeKeyHint(keys: ["Z"], label: "undo"),
          ChromeKeyHint(keys: ["Esc"], label: "back to the talk"),
        ],
      ),
    ),
  );
}
