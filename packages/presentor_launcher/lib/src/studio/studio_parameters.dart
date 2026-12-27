part of "studio_screen.dart";

class _BehaviorDialog extends StatefulWidget {
  const _BehaviorDialog({required this.studio});

  final StudioController studio;

  @override
  State<_BehaviorDialog> createState() => _BehaviorDialogState();
}

class _BehaviorDialogState extends State<_BehaviorDialog> {
  late final _settings = widget.studio.layer.settings;
  final _changes = <StudioParameter<Object>, Object?>{};

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.studio,
    builder: (context, _) {
      final studio = widget.studio;
      final parameters = studio.deck.presenter.parameters;
      final stale = parameters.any(
        (parameter) =>
            studio.layer.settings.valueOf(StudioSetting.knob, parameter.name) !=
            _settings.valueOf(StudioSetting.knob, parameter.name),
      );
      final valid = _changes.entries.every(
        (e) => e.value == null || e.key.problem(e.value) == null,
      );
      final duplicate =
          parameters.map((p) => p.name).toSet().length != parameters.length;
      return _TakeDialog(
        title: "Talk behavior",
        text:
            "These settings apply when you present this talk. Recorded performances keep their recorded settings.",
        actions: [
          _ChromeButton(
            label: "Cancel",
            onPressed: () => Navigator.pop(context),
          ),
          _ChromeButton(
            key: const ValueKey("behavior_apply"),
            label: "Apply",
            on: true,
            onPressed: stale || duplicate || !valid || _changes.isEmpty
                ? null
                : () {
                    studio.setParameters(_changes);
                    Navigator.pop(context);
                  },
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (duplicate)
              Text(
                "Two controls have the same name. Give each a unique name in the talk.",
                style: 13.0.chrome(color: _problemInk),
              )
            else
              for (final parameter in parameters)
                _field(parameter, studio.deck.overrides),
            if (stale)
              Text(
                "Settings changed elsewhere. Reopen Behavior to see the latest values.",
                style: 13.0.chrome(color: _problemInk),
              ),
          ],
        ),
      );
    },
  );

  Widget _field(StudioParameter<Object> parameter, Overrides code) {
    final saved = _settings.valueOf(StudioSetting.knob, parameter.name);
    final authored = code.valueOf(StudioSetting.knob, parameter.name);
    final fallback = parameter.problem(authored) == null
        ? authored
        : parameter.fallback;
    final value = _changes.containsKey(parameter) ? _changes[parameter] : saved;
    void update(Object? next) => setState(() {
      if (next == saved || (saved == null && next == fallback)) {
        _changes.remove(parameter);
      } else {
        _changes[parameter] = next;
      }
    });
    return _ParameterField(
      parameter: parameter,
      value: value ?? fallback,
      before: saved ?? fallback,
      onChanged: update,
      onReset: value == null ? null : () => update(null),
      resetLabel: "Use deck default (${_display(parameter, fallback)})",
    );
  }
}

String _display(StudioParameter<Object> parameter, Object? value) =>
    switch (parameter) {
      StudioChoice(:final choices) => choices[value] ?? "$value",
      StudioInteger() => "$value",
    };

class _ParameterField extends StatefulWidget {
  const _ParameterField({
    required this.parameter,
    required this.value,
    required this.before,
    required this.onChanged,
    required this.onReset,
    required this.resetLabel,
  });

  final StudioParameter<Object> parameter;
  final Object? value;
  final Object? before;
  final ValueChanged<Object?> onChanged;
  final VoidCallback? onReset;
  final String resetLabel;

  @override
  State<_ParameterField> createState() => _ParameterFieldState();
}

class _ParameterFieldState extends State<_ParameterField> {
  late final _text = TextEditingController(text: "${widget.value}");

  @override
  void didUpdateWidget(_ParameterField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value &&
        widget.value != int.tryParse(_text.text, radix: 10) &&
        "${widget.value}" != _text.text) {
      _text.text = "${widget.value}";
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final parameter = widget.parameter;
    final error = parameter.problem(widget.value);
    final key = ValueKey("parameter:${parameter.name}");
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(parameter.label, style: 14.0.chrome(weight: 600)),
              ),
              if (widget.value != widget.before)
                Flexible(
                  child: Text(
                    "Was ${_display(parameter, widget.before)}",
                    style: 12.0.chrome(color: _takeInk),
                  ),
                ),
              IconButton(
                key: ValueKey("parameter_reset:${parameter.name}"),
                tooltip: widget.resetLabel,
                icon: const Icon(Icons.restore_rounded, size: 18),
                visualDensity: VisualDensity.compact,
                color: ChromeColors.muted,
                onPressed: widget.onReset,
              ),
            ],
          ),
          switch (parameter) {
            StudioChoice(:final choices) => DropdownButton<String>(
              key: key,
              value: error == null ? widget.value as String? : null,
              isExpanded: true,
              dropdownColor: const Color(0xFF252832),
              style: 14.0.chrome(),
              items: [
                for (final MapEntry(key: id, value: label) in choices.entries)
                  DropdownMenuItem(
                    value: id,
                    child: Text(label, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: widget.onChanged,
            ),
            StudioInteger(:final min, :final max) => TextField(
              key: key,
              controller: _text,
              keyboardType: TextInputType.numberWithOptions(signed: min < 0),
              style: 14.0.chrome(),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: const Color(0xFF15181F),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                suffixText: max == null ? "At least $min" : "$min to $max",
                suffixStyle: 12.0.chrome(color: ChromeColors.muted),
              ),
              onChanged: (text) =>
                  widget.onChanged(int.tryParse(text, radix: 10) ?? text),
            ),
          },
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(error, style: 13.0.chrome(color: _problemInk)),
            ),
        ],
      ),
    );
  }
}
