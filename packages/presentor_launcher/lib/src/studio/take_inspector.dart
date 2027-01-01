part of "studio_screen.dart";

class _TakeInspector extends StatelessWidget {
  const _TakeInspector({required this.studio, required this.takes});

  final StudioController studio;
  final StudioTakes takes;

  @override
  Widget build(BuildContext context) {
    final resolved = takes.resolved;
    final outcome = resolved.outcomes
        .where((outcome) => outcome.id == takes.selectedOutcome)
        .firstOrNull;
    final part = resolved.segments
        .where((part) => part.visit.id == takes.selectedVisit)
        .firstOrNull;
    return ColoredBox(
      color: const Color(0xFF15181F),
      child: ListView(
        key: ValueKey((takes.selectedVisit, takes.selectedOutcome)),
        padding: const EdgeInsets.all(16),
        children: [
          if (studio.asksAboutText > 0) const _UnreadCards(),
          if (takes.lost case final lost?)
            _LostEditsCard(takes: takes, lost: lost)
          else if (takes.saveProblem case final problem?)
            _ProblemCard(
              text: "Your last edits are not saved: $problem",
              actions: [
                _ChromeButton(
                  key: const ValueKey("take_save_again"),
                  label: "Try again",
                  onPressed: takes.retrySave,
                ),
                _ChromeButton(
                  key: const ValueKey("take_discard"),
                  label: "Discard them",
                  onPressed: takes.discardEdits,
                ),
              ],
            ),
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
      takes.isSaved
          ? "Every edit is saved"
          : takes.saveProblem == null
          ? "Saving"
          : "Not saved",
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

  List<Widget> _outcomeRows(BuildContext context, ResolvedOutcome resolved) {
    final outcome = takes.opened!.take.outcomes[resolved.id]!;
    final output = resolved.output;
    final current = resolved.record;
    final controls = current.controls(takes.deck);
    final knobs = {for (final control in controls) ...control.knobs};
    return [
      _TakeHeading(current.label(takes.deck)),
      Text(
        "By ${outcome.origin.name}"
        "${outcome.corrects == null ? "" : ", takes back an earlier one"}",
        style: 13.0.chrome(color: ChromeColors.muted),
      ),
      const SizedBox(height: 12),
      for (final knob in knobs)
        _Compared(
          label: knob.label,
          before: knob.describe(outcome.result[knob.name]),
          after: knob.describe(current.result[knob.name]),
        ),
      for (final MapEntry(:key, :value) in current.result.entries)
        if (!knobs.any((knob) => knob.name == key))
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
        if (controls.isNotEmpty && output != null)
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
                    studio: studio,
                    takes: takes,
                    outcome: resolved,
                    controls: controls,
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
          onPressed: takes.removeSelected,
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
  Widget build(BuildContext context) => _ProblemCard(
    text: conflict.message,
    actions: [
      for (final (:label, :edits) in conflict.resolutions)
        _ChromeButton(label: label, onPressed: () => takes.edit(edits)),
      if (conflict.resolutions.isEmpty)
        _ChromeButton(label: "Undo", onPressed: takes.undo),
    ],
  );
}

/// The edits that gave way to those of someone else beside theirs, to choose
/// from.
class _LostEditsCard extends StatelessWidget {
  const _LostEditsCard({required this.takes, required this.lost});

  final StudioTakes takes;
  final LostTakeEdits lost;

  List<String> _lines(TakeBranchChange change) => [
    for (final step in change.undone)
      for (final edit in step) "Undone: ${edit.label(takes)}",
    for (final step in change.added)
      for (final edit in step) edit.label(takes),
  ];

  @override
  Widget build(BuildContext context) => _ProblemCard(
    text:
        "Someone else edited this performance first. Their version is shown and "
        "yours was not saved.",
    detail: [
      for (final (who, change) in [
        ("Yours", lost.mine),
        ("Theirs", lost.theirs),
      ])
        if (_lines(change) case final lines when lines.isNotEmpty) ...[
          Text(who, style: 13.0.chrome(weight: 650)),
          for (final line in lines) Text(line, style: 13.0.chrome()),
          const SizedBox(height: 8),
        ],
    ],
    actions: [
      if (lost.replay != null)
        _ChromeButton(
          key: const ValueKey("take_repeat"),
          label: lost.overwrites ? "Use mine instead" : "Add mine to theirs",
          onPressed: takes.repeatLostEdit,
        ),
      _ChromeButton(
        key: const ValueKey("take_discard"),
        label: "Keep theirs",
        onPressed: takes.discardEdits,
      ),
    ],
  );
}

extension on TakeEdit {
  /// What it does to the open take of [takes], in a line.
  String label(StudioTakes takes) {
    final take = takes.opened!.take;
    String visit(String id) =>
        take.visits.where((visit) => visit.id == id).firstOrNull?.key ?? id;
    String outcome(String id) => take.outcomes[id]?.label(takes.deck) ?? id;
    return switch (this) {
      TrimTake(:final from, :final to) =>
        "Plays from ${studioTime(from)} to ${studioTime(to)}",
      CutVisit(visit: final id) => "${visit(id)} is cut",
      RetimeVisit(visit: final id, :final length) =>
        "${visit(id)} lasts ${studioTime(length)}",
      MoveOutcome(outcome: final id, :final to) =>
        "${outcome(id)} moves to ${studioTime(to)}",
      DropOutcome(outcome: final id) => "${outcome(id)} is left out",
      ReplaceOutcome(outcome: final id, :final result) =>
        "${outcome(id)} becomes ${take.outcomes[id]?.withResult(result).label(takes.deck) ?? result}",
      KeepOutcome(outcome: final id) => "${outcome(id)} stays",
      RetargetCorrection(outcome: final id, :final target) =>
        "${outcome(id)} takes back ${outcome(target)}",
    };
  }
}

/// Something that is wrong with a take, and what can be done about it.
class _ProblemCard extends StatelessWidget {
  const _ProblemCard({
    required this.text,
    required this.actions,
    this.title,
    this.detail = const [],
  });

  /// What it is about, above the [text].
  final String? title;
  final String text;
  final List<Widget> detail;
  final List<Widget> actions;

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
        if (title case final title?) ...[
          Text(title, style: 13.0.chrome(weight: 650)),
          const SizedBox(height: 2),
        ],
        Text(text, style: 13.0.chrome()),
        const SizedBox(height: 10),
        ...detail,
        Wrap(spacing: 8, runSpacing: 8, children: actions),
      ],
    ),
  );
}
