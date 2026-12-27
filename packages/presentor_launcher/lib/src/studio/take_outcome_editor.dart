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
      for (final field
          in deck.presenter.outcomeFields[operation] ??
              const <StudioParameter<Object>>[])
        if (result.containsKey(field.name)) _display(field, result[field.name]),
    ].join(" · ");
  }
}

class _OutcomeDialog extends StatefulWidget {
  const _OutcomeDialog({
    required this.takes,
    required this.outcome,
    required this.fields,
  });

  final StudioTakes takes;
  final ResolvedOutcome outcome;
  final List<StudioParameter<Object>> fields;

  @override
  State<_OutcomeDialog> createState() => _OutcomeDialogState();
}

class _OutcomeDialogState extends State<_OutcomeDialog> {
  late final TakeBranch _branch;
  late final _record = widget.outcome.record;
  late final _original = widget.takes.opened!.take.outcomes[_record.id]!.result;
  late final _result = {..._record.result};

  @override
  void initState() {
    super.initState();
    _branch = widget.takes.branch;
  }

  @override
  Widget build(BuildContext context) {
    final takes = widget.takes;
    final changed = widget.fields.any(
      (p) => _record.result[p.name] != _result[p.name],
    );
    final valid = widget.fields.every(
      (p) => p.problem(_result[p.name]) == null,
    );
    final edit = ReplaceOutcome(_record.id, Map.unmodifiable(_result));
    final preview = valid && changed
        ? ResolvedTake(takes.opened!.take, [..._branch.edits, edit])
        : takes.resolved;
    final review = valid && changed
        ? _record
              .editor(takes.deck)
              ?.reviewOutcome(
                takes.deck,
                widget.outcome,
                takes.resolved,
                preview,
              )
        : null;
    return _TakeDialog(
      title: _record.label(takes.deck),
      text:
          "Preview at ${studioTime(takes.playhead)}. Only this performance changes.",
      actions: [
        _ChromeButton(
          key: const ValueKey("outcome_cancel"),
          label: "Cancel",
          onPressed: () => Navigator.pop(context),
        ),
        _ChromeButton(
          key: const ValueKey("outcome_apply"),
          label: "Apply",
          on: true,
          onPressed: !valid || !changed || review?.problem != null
              ? null
              : () {
                  if (takes.branch == _branch) {
                    takes.edit([edit]);
                  } else {
                    takes.tell(
                      "The performance changed. Reopen this outcome to edit it.",
                    );
                  }
                  Navigator.pop(context);
                },
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final field in widget.fields)
            _ParameterField(
              parameter: field,
              value: _result[field.name],
              before: _record.result[field.name],
              onChanged: (value) => setState(() => _result[field.name] = value),
              onReset: _result[field.name] == _original[field.name]
                  ? null
                  : () => setState(
                      () => _result[field.name] = _original[field.name],
                    ),
              resetLabel:
                  "Restore recording (${_display(field, _original[field.name])})",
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
              child: _TakeSlideView(takes: takes, preview: preview),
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
