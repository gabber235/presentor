part of "studio_screen.dart";

extension _OutcomeList on ResolvedTake {
  Iterable<ResolvedOutcome> get visibleOutcomes => outcomes.where(
    (o) => o.output != null && !o.record.operation.startsWith("audio."),
  );
}

extension _OutcomeEditor on TakeOutcome {
  String label(Deck deck) {
    if (editor(deck)?.describeOutcome(this) case final label?) return label;
    if (operation == "state.sample@1") return "Interaction";
    return [
      operation,
      for (final control in controls(deck))
        for (final knob in control.knobs) knob.describe(result[knob.name]),
    ].join(" · ");
  }
}

class _OutcomeDialog extends StatefulWidget {
  const _OutcomeDialog({
    required this.studio,
    required this.takes,
    required this.outcome,
    required this.controls,
  });

  final StudioController studio;
  final StudioTakes takes;
  final ResolvedOutcome outcome;
  final List<StudioControl> controls;

  @override
  State<_OutcomeDialog> createState() => _OutcomeDialogState();
}

class _OutcomeDialogState extends State<_OutcomeDialog> with TypedDialog {
  late final TakeBranch _branch;
  late final _record = widget.outcome.record;
  late final _original = widget.takes.opened!.take.outcomes[_record.id]!.result;
  late final _result = {..._record.result};

  /// The result before the change that goes on, or null between changes.
  Map<String, Object?>? _before;

  /// What is typed in the fields and does not read.
  final _unread = <String, UnreadText>{};

  @override
  StudioController get typedFor => widget.studio;

  @override
  String get typedLabel => _record.label(widget.takes.deck);

  /// What is changed here waits for an answer before Studio is left.
  @override
  void keepTyped(String text) {
    if (!_isChanged && _unread.isEmpty) return;
    setState(() => _isAsked = true);
    throw FormatException(_open);
  }

  bool _isAsked = false;

  /// What Studio waits for before it can be left.
  String get _open => [
    "This outcome has unsaved changes.",
    if (!_isValid || _unread.isNotEmpty)
      "Fix the marked fields or choose Cancel to discard them."
    else if (_review?.problem != null)
      "Fix the problem below or choose Cancel to discard them."
    else
      "Choose Apply to keep them or Cancel to discard them.",
  ].join(" ");

  bool get _isValid =>
      _knobs.every((knob) => knob.problemOf(_result[knob.name]) == null);

  TakeEdit get _edit => ReplaceOutcome(_record.id, Map.unmodifiable(_result));

  ResolvedTake get _preview {
    final takes = widget.takes;
    if (!_isValid || !_isChanged) return takes.resolved;
    return ResolvedTake(takes.opened!.take, [..._branch.edits, _edit]);
  }

  /// What the changed result does to the rest of the performance.
  OutcomeReview? get _review {
    if (!_isValid || !_isChanged) return null;
    final takes = widget.takes;
    return _record
        .editor(takes.deck)
        ?.reviewOutcome(takes.deck, widget.outcome, takes.resolved, _preview);
  }

  bool get _isChanged =>
      !const DeepCollectionEquality().equals(_record.result, _result);

  late final _knobs = {for (final control in widget.controls) ...control.knobs};

  KnobValues _valuesOf(StudioControl control, Map<String, Object?> result) =>
      KnobValues.saved(control.knobs, (knob) => result[knob.name]);

  KnobEdit<KnobValues> _editOf(StudioControl control) => KnobEdit(
    label: control.label,
    unread: _unread,
    back: "Back to the recording",
    value: () => _valuesOf(control, _result),
    original: () => _valuesOf(control, _original),
    onChange: (values) => setState(() {
      _before ??= {..._result};
      final now = _valuesOf(control, _result);
      for (final knob in control.knobs) {
        final saved = values.savedOf(knob);
        const same = DeepCollectionEquality();
        if (same.equals(saved, now.savedOf(knob))) continue;
        _result[knob.name] = saved;
      }
    }),
    onDone: () => _before = null,
    onCancel: () {
      if (!mounted) return;
      setState(() {
        _result.addAll(_before ?? const {});
        _before = null;
      });
    },
  );

  @override
  void initState() {
    super.initState();
    _branch = widget.takes.branch;
  }

  @override
  Widget build(BuildContext context) {
    final takes = widget.takes;
    final changed = _isChanged;
    final valid = _isValid;
    final review = _review;
    return _TakeDialog(
      title: _record.label(takes.deck),
      text:
          "Preview at ${studioTime(takes.playhead)}. Only this performance changes.",
      actions: [
        _ChromeButton(
          key: const ValueKey("outcome_cancel"),
          label: "Cancel",
          onPressed: typed.drop,
        ),
        _ChromeButton(
          key: const ValueKey("outcome_apply"),
          label: "Apply",
          on: true,
          onPressed:
              !valid ||
                  !changed ||
                  _unread.isNotEmpty ||
                  review?.problem != null
              ? null
              : () {
                  if (takes.branch == _branch) {
                    takes.edit([_edit]);
                  } else {
                    takes.tell(
                      "The performance changed. Reopen this outcome to edit it.",
                    );
                  }
                  typed.drop();
                },
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final control in widget.controls)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: ControlGuard(
                label: control.label,
                builder: (context) => control.build(context, _editOf(control)),
              ),
            ),
          if (_isAsked)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(_open, style: 13.0.chrome(color: _problemInk)),
            ),
          if (review?.problem case final problem?)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(problem, style: 13.0.chrome(color: _problemInk)),
            )
          else if (valid) ...[
            SizedBox(
              key: const ValueKey("outcome_preview"),
              height: 190,
              child: _TakeSlideView(takes: takes, preview: _preview),
            ),
            for (final change in review?.changes ?? const <String>[])
              Text(change, style: 14.0.chrome(weight: 600, color: _outcomeInk)),
          ],
        ],
      ),
    );
  }
}

class _OutcomeBrowser extends StatefulWidget {
  const _OutcomeBrowser(this.takes);

  final StudioTakes takes;

  @override
  State<_OutcomeBrowser> createState() => _OutcomeBrowserState();
}

class _OutcomeBrowserState extends State<_OutcomeBrowser> {
  String _query = "";

  @override
  Widget build(BuildContext context) {
    final takes = widget.takes;
    final results = [
      for (final outcome in takes.resolved.visibleOutcomes)
        if (outcome.record.label(takes.deck) case final label
            when label.toLowerCase().contains(_query))
          (outcome, label),
    ];
    return _TakeDialog(
      title: "Outcomes",
      text: "Choose an outcome to see it in the performance and edit it.",
      actions: [
        _ChromeButton(label: "Close", onPressed: () => Navigator.pop(context)),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey("outcome_search"),
            autofocus: true,
            style: 14.0.chrome(),
            decoration: InputDecoration(
              hintText: "Find a recipient, question or operation",
              hintStyle: 14.0.chrome(color: ChromeColors.muted),
            ),
            onChanged: (text) =>
                setState(() => _query = text.trim().toLowerCase()),
          ),
          const SizedBox(height: 10),
          if (results.isEmpty)
            Text("No matching outcomes", style: 14.0.chrome())
          else
            SizedBox(
              height: min(320, results.length * 52),
              child: ListView.builder(
                itemCount: results.length,
                itemBuilder: (context, index) {
                  final (outcome, label) = results[index];
                  final at = outcome.output!;
                  return ListTile(
                    key: ValueKey("outcome_open:${outcome.id}"),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Text(
                      at.isNegative ? "At start" : studioTime(at),
                      style: 12.0.chrome(color: ChromeColors.muted),
                    ),
                    title: Text(label, style: 13.0.chrome(weight: 600)),
                    trailing: const Icon(Icons.chevron_right, color: _takeInk),
                    onTap: () {
                      takes
                        ..select(outcome: outcome.id)
                        ..seek(at);
                      Navigator.pop(context);
                    },
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
