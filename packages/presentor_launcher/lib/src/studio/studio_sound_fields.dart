part of "studio_screen.dart";

/// How loud a clip plays, as it is heard: the level Presentor gives it with
/// the presenter's change on top. What it sets is that change, so the clip
/// keeps following the voice.
class _Gain extends StatefulWidget {
  const _Gain({
    required this.value,
    required this.level,
    required this.onSet,
    this.told = true,
    super.key,
  });

  /// The change on top of [level], in decibels.
  final double value;

  /// What Presentor plays it at by itself, or null for a voice, which plays
  /// as recorded.
  final double? level;
  final ValueChanged<double> onSet;

  /// Whether a line below the slider tells how it compares to [level].
  final bool told;

  @override
  State<_Gain> createState() => _GainState();
}

class _GainState extends State<_Gain> {
  static const _least = -40.0;
  static const _most = 6.0;

  double? _drag;

  double get _level => widget.level ?? 0;

  String _decibels(double value) {
    final shown = value.toStringAsFixed(1);
    return "${shown == "-0.0" ? "0.0" : shown.replaceFirst("-", "−")} dB";
  }

  String _compared(double change) {
    final to = widget.level == null ? "recorded" : "automatic";
    if (change.abs() < .05) {
      return widget.level == null
          ? "As recorded"
          : "Automatic, set against your voice";
    }
    final by = _decibels(change.abs());
    return "$by ${change > 0 ? "louder" : "softer"} than $to";
  }

  String get _back =>
      widget.level == null ? "Back to as recorded" : "Back to automatic";

  double _changeTo(double volume) {
    final change = volume - _level;
    return change.abs() < .6 ? 0 : (change * 10).roundToDouble() / 10;
  }

  @override
  Widget build(BuildContext context) {
    final change = _drag ?? widget.value;
    final volume = _level + change;
    final row = _Dial(
      sliderKey: const ValueKey("inspector_gain"),
      label: "Volume",
      value: volume,
      least: _least,
      most: _most,
      mark: _level,
      show: _decibels,
      typed: volume.toStringAsFixed(1),
      unit: " dB",
      range: "−96 to +12 dB",
      accepts: (value) => value >= -96 && value <= 12,
      tooltip: "${_compared(change)}. Click to type a volume",
      back: _back,
      onDrag: (value) => setState(() => _drag = _changeTo(value)),
      onDragEnd: (value) {
        setState(() => _drag = null);
        widget.onSet(_changeTo(value));
      },
      onType: (value) {
        final change = value - _level;
        widget.onSet(change.abs() < .05 ? 0 : (change * 100).round() / 100);
      },
      onReset: change == 0 ? null : () => widget.onSet(0),
    );
    if (!widget.told) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        row,
        Padding(
          padding: const EdgeInsets.only(left: 66, bottom: 4),
          child: Text(
            _compared(change),
            style: 12.0.chrome(color: ChromeColors.muted),
          ),
        ),
      ],
    );
  }
}

/// How fast something plays, as a share of how it was made. What it sets
/// shows on the timeline while the slider is dragged.
class _Speed<T> extends StatefulWidget {
  const _Speed({
    required this.studio,
    required this.of,
    required this.speed,
    required this.slowest,
    required this.fastest,
    required this.back,
    required this.edits,
    super.key,
  });

  final StudioController studio;

  /// What plays, as it stands now.
  final T of;
  final double speed;
  final double slowest;
  final double fastest;
  final String back;

  /// The edits that play what a drag started from at another speed.
  final List<RowEdit> Function(T from, double speed) edits;

  @override
  State<_Speed<T>> createState() => _SpeedState<T>();
}

/// The speed of the sound of [placed], at its own pitch.
_Speed<PlacedClip> _soundSpeed(StudioController studio, PlacedClip placed) =>
    _Speed(
      key: ValueKey("speed:${placed.clip.id}"),
      studio: studio,
      of: placed,
      speed: placed.stretch,
      slowest: PlacedClip.stretches.slowest,
      fastest: PlacedClip.stretches.fastest,
      back: "Back to as recorded",
      edits: (from, speed) => [?studio.speedEdit(from, speed)],
    );

class _SpeedState<T> extends State<_Speed<T>> {
  T? _from;

  static double _speedAt(double doublings) =>
      doublings.abs() < .07 ? 1 : (pow(2, doublings) * 100).round() / 100;

  void _set(double speed) {
    widget.studio
      ..previewAll(widget.edits(widget.of, speed))
      ..commitPreview();
  }

  @override
  Widget build(BuildContext context) {
    final _Speed(:studio, :speed, :slowest, :fastest) = widget;
    return _Dial(
      sliderKey: const ValueKey("inspector_speed"),
      label: "Speed",
      value: log(speed) / ln2,
      least: log(slowest) / ln2,
      most: log(fastest) / ln2,
      mark: 0,
      show: (doublings) => speedText(pow(2, doublings).toDouble()),
      typed: speed.toStringAsFixed(2),
      unit: "×",
      range: "$slowest to ${fastest.round()}×",
      accepts: (value) => value >= slowest && value <= fastest,
      tooltip: "Click to type a speed",
      back: widget.back,
      onDrag: (value) =>
          studio.previewAll(widget.edits(_from ??= widget.of, _speedAt(value))),
      onDragEnd: (_) {
        _from = null;
        studio.commitPreview();
      },
      onType: _set,
      onReset: speed == 1 ? null : () => _set(1),
    );
  }
}

/// A value on a slider, with a box that shows it and takes a typed one, and
/// a button back to the value it has by itself, which [mark] shows.
class _Dial extends StatefulWidget {
  const _Dial({
    required this.sliderKey,
    required this.label,
    required this.value,
    required this.least,
    required this.most,
    required this.mark,
    required this.show,
    required this.typed,
    required this.unit,
    required this.range,
    required this.accepts,
    required this.tooltip,
    required this.back,
    required this.onDrag,
    required this.onDragEnd,
    required this.onType,
    required this.onReset,
  });

  final Key sliderKey;
  final String label;
  final double value;
  final double least;
  final double most;
  final double mark;
  final String Function(double value) show;

  /// What the box holds when typing starts, without its [unit].
  final String typed;
  final String unit;

  /// What the box says it takes, where it does not [accepts] a value.
  final String range;
  final bool Function(double value) accepts;
  final String tooltip;
  final String back;
  final ValueChanged<double> onDrag;
  final ValueChanged<double> onDragEnd;
  final ValueChanged<double> onType;
  final VoidCallback? onReset;

  @override
  State<_Dial> createState() => _DialState();
}

class _DialState extends State<_Dial> {
  bool _typing = false;
  String? _problem;
  SeenTalk? _seen;
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _begin() => _seen = _seenIn(context);

  void _edit(VoidCallback make) => _seen == null ? make() : _seen!.edit(make);

  void _type() {
    _begin();
    setState(() => _typing = true);
  }

  void _finish() {
    setState(() {
      _typing = false;
      _problem = null;
    });
    Focus.maybeOf(context, createDependency: false)?.requestFocus();
  }

  void _submit(String text) {
    final bare = text.trim().replaceFirst("−", "-").replaceFirst(",", ".");
    final value = double.tryParse(bare);
    if (value == null || !value.isFinite || !widget.accepts(value)) {
      setState(() => _problem = widget.range);
      _focus.requestFocus();
      return;
    }
    _edit(() => widget.onType(value));
    _finish();
  }

  @override
  Widget build(BuildContext context) {
    final _Dial(:least, :most) = widget;
    return Row(
      children: [
        SizedBox(
          width: 59,
          child: Text(
            widget.label,
            style: 12.0.chrome(color: ChromeColors.muted),
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              trackShape: _MarkedTrack(
                ((widget.mark - least) / (most - least)).clamp(0.0, 1.0),
              ),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            ),
            child: Slider(
              key: widget.sliderKey,
              padding: const EdgeInsets.only(left: 7, right: 12),
              value: widget.value.clamp(least, most),
              min: least,
              max: most,
              semanticFormatterCallback: widget.show,
              activeColor: StudioColors.accent,
              inactiveColor: ChromeColors.line,
              onChangeStart: (_) => _begin(),
              onChanged: (value) => _edit(() => widget.onDrag(value)),
              onChangeEnd: (value) => _edit(() => widget.onDragEnd(value)),
            ),
          ),
        ),
        if (_typing)
          SizedBox(
            width: 80,
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.escape): _finish,
              },
              child: TextFormField(
                autofocus: true,
                focusNode: _focus,
                initialValue: widget.typed,
                style: 13.0.chrome(),
                decoration: InputDecoration(
                  isDense: true,
                  errorText: _problem,
                  errorMaxLines: 4,
                  errorStyle: 11.0.chrome(color: StudioColors.problem),
                  suffixText: widget.unit,
                  suffixStyle: 12.0.chrome(color: ChromeColors.muted),
                ),
                onTapOutside: (_) => _finish(),
                onFieldSubmitted: _submit,
              ),
            ),
          )
        else
          Tooltip(
            message: widget.tooltip,
            child: InkWell(
              onTap: _type,
              borderRadius: BorderRadius.circular(6),
              child: Container(
                alignment: Alignment.center,
                width: 70,
                height: 30,
                decoration: BoxDecoration(
                  color: StudioColors.field,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  widget.show(widget.value),
                  style: 13.0.chrome().copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: widget.back,
          icon: const Icon(Icons.restart_alt_rounded, size: 17),
          color: StudioColors.accent,
          disabledColor: ChromeColors.line,
          onPressed: widget.onReset,
        ),
      ],
    );
  }
}

/// A slider's track with a tick at [mark] of its width: the value a clip has
/// by itself.
class _MarkedTrack extends RoundedRectSliderTrackShape {
  const _MarkedTrack(this.mark);

  final double mark;

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 2,
  }) {
    super.paint(
      context,
      offset,
      parentBox: parentBox,
      sliderTheme: sliderTheme,
      enableAnimation: enableAnimation,
      textDirection: textDirection,
      thumbCenter: thumbCenter,
      secondaryOffset: secondaryOffset,
      isDiscrete: isDiscrete,
      isEnabled: isEnabled,
      additionalActiveTrackHeight: additionalActiveTrackHeight,
    );
    final track = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    context.canvas.drawRect(
      Rect.fromCenter(
        center: Offset(track.left + track.width * mark, track.center.dy),
        width: 2,
        height: 13,
      ),
      Paint()..color = ChromeColors.text,
    );
  }
}

/// How long a clip plays: all of its sound, cut off where the movement it
/// plays with ends, or slower or faster to end with it, and the time itself.
class _Length extends StatelessWidget {
  const _Length({required this.studio, required this.placed});

  final StudioController studio;
  final PlacedClip placed;

  static String _told(ClipFit fit, {required bool beat}) => switch (fit) {
    ClipFit.whole => "Plays all of the sound",
    ClipFit.cut => "Stops when the movement ends",
    ClipFit.stretch when beat => "Slower or faster, to end with the movement",
    ClipFit.stretch => "Drag a side to play it slower or faster",
  };

  @override
  Widget build(BuildContext context) {
    final beat = placed.beatEnd != null;
    final trimmed = placed.fit == ClipFit.whole && placed.clip.cutOut != null;
    final fits = [ClipFit.whole, if (beat) ClipFit.cut, ClipFit.stretch];
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text("Length", style: 12.0.chrome(color: ChromeColors.muted)),
          const SizedBox(height: 5),
          _Segments(
            children: [
              for (final fit in fits)
                _Segment(
                  key: ValueKey("inspector_fit_${fit.name}"),
                  label: switch (fit) {
                    ClipFit.whole => "Whole",
                    ClipFit.cut => "Cut",
                    ClipFit.stretch => "Stretch",
                  },
                  message: _told(fit, beat: beat),
                  on: placed.fit == fit && !trimmed,
                  onTap: () => studio.setFit(placed, fit),
                ),
            ],
          ),
          const SizedBox(height: 4),
          _TextEntry(
            key: const ValueKey("inspector_plays"),
            label: "Plays",
            text:
                "${(placed.played.inMilliseconds / 1000).toStringAsFixed(2)} s",
            onSubmit: (text) => studio.setPlayed(placed, _seconds(text)),
          ),
        ],
      ),
    );
  }
}

/// A time typed as seconds, or with its unit.
Duration _seconds(String text) {
  final bare = double.tryParse(text) == null ? text : "${text}s";
  return StudioValue.duration.parse(bare.replaceAll(" ", "")) as Duration;
}

class _Segments extends StatelessWidget {
  const _Segments({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xFF101318),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Padding(
      padding: const EdgeInsets.all(3),
      child: Row(
        children: [for (final child in children) Expanded(child: child)],
      ),
    ),
  );
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.message,
    required this.on,
    required this.onTap,
    super.key,
  });

  final String label;
  final String message;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: on,
    child: Tooltip(
      message: message,
      child: Material(
        color: on ? const Color(0xFF423F5C) : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: onTap,
          child: SizedBox(
            height: 28,
            child: Center(
              child: Text(
                label,
                style: 13.0.chrome(
                  weight: on ? 650 : 500,
                  color: on ? const Color(0xFFDCD5FF) : ChromeColors.muted,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// How a piece of music goes on: whether it starts over, where it stops and
/// how long it takes to make room for the next piece.
class _Music extends StatelessWidget {
  const _Music({required this.studio, required this.placed});

  final StudioController studio;
  final PlacedClip placed;

  static const _free = StudioTarget(
    StudioClip.fixed,
    Duration.zero,
    "The next piece",
  );

  List<StudioTarget> get _targets => [
    _free,
    for (final target in studio.targets(placed.clip))
      if (target.key != StudioClip.fixed &&
          target.audio == null &&
          target.at > placed.start)
        target,
  ];

  Future<void> _choose(BuildContext context, List<StudioTarget> targets) async {
    final clip = placed.clip;
    final seen = studio.seen;
    final target = await showDialog<StudioTarget>(
      context: context,
      builder: (_) => _TargetPicker(
        targets: targets,
        current: _currentOf(targets),
        at: studio.playhead,
        note: "The music fades out where this starts.",
      ),
    );
    final now = studio.placement?.clip;
    if (target == null || now == null || now.id != clip.id) return;
    seen.edit(
      () => studio.setClip(
        now.copyWith(until: () => target == _free ? null : target.key),
      ),
    );
  }

  StudioTarget _currentOf(List<StudioTarget> targets) =>
      targets.where((t) => t.key == placed.clip.until).firstOrNull ?? _free;

  @override
  Widget build(BuildContext context) {
    final clip = placed.clip;
    final targets = _targets;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StudioSwitch(
            key: const ValueKey("inspector_loop"),
            label: "Loop",
            on: clip.loop,
            onChanged: (on) => studio.setClip(clip.copyWith(loop: on)),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              SizedBox(
                width: 66,
                child: Text(
                  "Until",
                  style: 12.0.chrome(color: ChromeColors.muted),
                ),
              ),
              Expanded(
                child: Material(
                  color: StudioColors.field,
                  borderRadius: BorderRadius.circular(6),
                  child: InkWell(
                    key: const ValueKey("inspector_until"),
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => unawaited(_choose(context, targets)),
                    child: Padding(
                      padding: const EdgeInsets.all(7),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _currentOf(targets).label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: 13.0.chrome(),
                            ),
                          ),
                          const Icon(
                            Icons.expand_more,
                            size: 16,
                            color: ChromeColors.muted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          _TextEntry(
            key: const ValueKey("inspector_handover"),
            label: "Fade over",
            text:
                "${(clip.handover.inMilliseconds / 1000).toStringAsFixed(1)} s",
            onSubmit: (text) =>
                studio.setClip(clip.copyWith(handover: _seconds(text))),
          ),
        ],
      ),
    );
  }
}

/// The seconds a clip fades at one of its sides.
class _FadeField extends StatelessWidget {
  const _FadeField({
    required this.studio,
    required this.placed,
    required this.edge,
  });

  final StudioController studio;
  final PlacedClip placed;
  final ClipField edge;

  @override
  Widget build(BuildContext context) {
    final rises = edge == ClipField.fadeIn;
    final fade = rises ? placed.fadeIn : placed.fadeOut;
    return _TextEntry(
      key: ValueKey(rises ? "inspector_fade_in" : "inspector_fade_out"),
      label: rises ? "Fade in" : "Fade out",
      text: "${(fade.inMilliseconds / 1000).toStringAsFixed(1)} s",
      onSubmit: (text) {
        studio
          ..preview(studio.fadeEdit(placed, edge, _seconds(text)))
          ..commitPreview();
      },
    );
  }
}
