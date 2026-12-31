part of "studio_timeline_view.dart";

/// A block of a control on the timeline with where it lies.
typedef _SpanPlace = ({
  ControlTrack of,
  int index,
  ClockRun run,
  Duration start,
  Duration end,
  int row,
});

/// The blocks of the controls of the talk, such as the ways of a camera.
extension _ControlBlocks on _TimelineViewState {
  /// Reads the blocks of all controls and gives each a row in which it lies
  /// over none of the others. While one is dragged all keep their row and the
  /// time the clock comes by them.
  void _placeSpans(SignalReader? read) {
    final tracks = read == null
        ? const <ControlTrack>[]
        : _studio.controlTracks(read);
    final spans =
        <
          ({
            ControlTrack of,
            int index,
            ClockRun run,
            Duration start,
            Duration end,
          })
        >[];
    final held = {
      if (_studio.changesKnobs)
        for (final place in _spans) (place.of.control, place.index): place.run,
    };
    final slide = _studio.timeOfSlide;
    for (final of in tracks) {
      final clock = _studio.clockOf(of.track.clock);
      if (clock == null) continue;
      for (final MapEntry(key: index, value: span) in of.spans.entries) {
        final run =
            held[(of.control, index)] ??
            clock.runOf(span, near: _studio.playhead, slide: slide);
        final (:start, :end) = run.place(span);
        spans.add((of: of, index: index, run: run, start: start, end: end));
      }
    }
    mergeSort(spans, compare: (a, b) => a.start.compareTo(b.start));
    final keeps = _studio.changesKnobs && _spanRows.length == spans.length;
    final ends = <Duration>[];
    final rows = <(StudioControl, int), int>{
      for (final span in spans)
        (span.of.control, span.index): keeps
            ? _spanRows[(span.of.control, span.index)] ?? 0
            : _TimelineViewState._freeRow(ends, span.start, span.end),
    };
    _spanRows = rows;
    _controlTracks = tracks;
    _spans = [
      for (final (:of, :index, :run, :start, :end) in spans)
        (
          of: of,
          index: index,
          run: run,
          start: start,
          end: end,
          row: rows[(of.control, index)]!,
        ),
    ];
  }

  /// The name of the row of the controls: that of the one there is.
  String get _controlsLabel => _controlTracks.length == 1
      ? _controlTracks.first.control.label
      : _Track.controls.label;

  Iterable<Widget> _controlBlocks(
    bool Function(Duration, Duration) seen,
  ) sync* {
    final height = _rowHeight(_Track.controls);
    for (final (:of, :index, :run, :start, :end, :row) in _spans) {
      if (!seen(start, end)) continue;
      final top = row * (height + _TimelineViewState._rowGap);
      yield Positioned(
        key: ValueKey((of.control, "span", index)),
        left: _x(start),
        width: max(6, _wide(end - start)),
        top: top,
        height: height,
        child: _SpanBlock(
          edit: of.track.spans[index],
          isBackwards: run.isBackwards,
          isChosen: index == of.track.chosen,
          hidden: max(0, -_x(start)),
          onHover: (over) => _studio.pointAt(over ? of.control : null),
          onTake: () => _studio.pointAt(of.control, taken: true),
          onTap: () => _studio.seek(switch (_studio.looksAt(of, index)) {
            final second? => run.when(second),
            null => end,
          }, sound: false),
          later: (seconds, dx) => run.at(_snap(run.when(seconds) + _span(dx))),
        ),
      );
    }
  }
}

/// One block of a control: dragged as a whole to another time, or at one of
/// its ends to begin or end at another. A click goes to where there is most
/// to see of it, and the arrow keys move it once it was clicked.
class _SpanBlock extends StatefulWidget {
  const _SpanBlock({
    required this.edit,
    required this.isBackwards,
    required this.isChosen,
    required this.hidden,
    required this.onHover,
    required this.onTake,
    required this.onTap,
    required this.later,
  });

  final KnobEdit<KnobSpan> edit;

  /// Whether the clock goes back in it, so its left side is where it ends.
  final bool isBackwards;

  /// Whether it is the one the slide shows and changes.
  final bool isChosen;

  /// How much of it lies out of sight on the left, which its name leaves free.
  final double hidden;
  final ValueChanged<bool> onHover;

  /// Called when it is clicked or its drag begins, and then [onTap] for a
  /// click.
  final VoidCallback onTake;
  final VoidCallback onTap;

  /// The second of the clock that lies a drag of [dx] after one.
  final double Function(double seconds, double dx) later;

  @override
  State<_SpanBlock> createState() => _SpanBlockState();
}

/// What of a span is dragged.
enum _SpanPart { start, whole, end }

class _SpanBlockState extends State<_SpanBlock> with HoldsEdit {
  final _focus = FocusNode(debugLabel: "span");
  bool _isHovered = false;
  ({KnobSpan from, _SpanPart part, double by})? _taken;

  /// How long an arrow key moves it.
  static const _keyStep = .05;
  static const _edge = 9.0;

  @override
  KnobEdit<KnobSpan> get edit => widget.edit;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _take(_SpanPart part) {
    hold();
    _focus.requestFocus();
    widget.onTake();
    setState(() => _taken = (from: edit.value, part: part, by: 0));
  }

  void _drag(DragUpdateDetails details) {
    final (:from, :part, by: before) = _taken!;
    final by = before + details.delta.dx;
    _taken = (from: from, part: part, by: by);
    double later(double seconds) => widget.later(seconds, by);
    edit.change(switch (part) {
      _SpanPart.start => KnobSpan(min(later(from.start), from.end), from.end),
      _SpanPart.end => KnobSpan(from.start, max(later(from.end), from.start)),
      _SpanPart.whole => () {
        final left = widget.isBackwards ? from.end : from.start;
        final by = later(left) - left;
        return KnobSpan(from.start + by, from.end + by);
      }(),
    });
  }

  void _drop() {
    if (_taken == null) return;
    setState(() => _taken = null);
    letGo();
  }

  void _hover(bool over) {
    setState(() => _isHovered = over);
    widget.onHover(over);
  }

  Widget _grab(_SpanPart part, {Widget? child}) => MouseRegion(
    cursor: part == _SpanPart.whole
        ? SystemMouseCursors.grab
        : SystemMouseCursors.resizeLeftRight,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      supportedDevices: _dragDevices,
      dragStartBehavior: DragStartBehavior.down,
      onTap: () {
        _focus.requestFocus();
        widget.onTake();
        widget.onTap();
      },
      onHorizontalDragStart: (_) => _take(part),
      onHorizontalDragUpdate: _drag,
      onHorizontalDragEnd: (_) => _drop(),
      onHorizontalDragCancel: _drop,
      child: child,
    ),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final edge = min(_edge, box.maxWidth / 4);
      final first = widget.isBackwards ? _SpanPart.end : _SpanPart.start;
      return KnobKeys(
        edit,
        focusNode: _focus,
        ring: false,
        move: (span, by) {
          final later = by.dx * (widget.isBackwards ? -_keyStep : _keyStep);
          return KnobSpan(span.start + later, span.end + later);
        },
        child: MouseRegion(
          onEnter: (_) => _hover(true),
          onExit: (_) => _hover(false),
          child: Semantics(
            label: "Move ${edit.spoken} in time",
            child: Stack(
              fit: StackFit.expand,
              children: [
                _grab(
                  _SpanPart.whole,
                  child: _SpanBar(
                    label: edit.label,
                    isChosen: widget.isChosen,
                    hidden: widget.hidden,
                    isStrong: _isHovered || _taken != null,
                    isChanged: edit.isChanged,
                  ),
                ),
                for (final part in [_SpanPart.start, _SpanPart.end])
                  Positioned(
                    key: ValueKey(part),
                    left: part == first ? 0 : null,
                    right: part == first ? null : 0,
                    top: 0,
                    bottom: 0,
                    width: edge,
                    child: _grab(part),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _SpanBar extends StatelessWidget {
  const _SpanBar({
    required this.label,
    required this.isChosen,
    required this.hidden,
    required this.isStrong,
    required this.isChanged,
  });

  final String label;
  final bool isChosen;
  final double hidden;
  final bool isStrong;
  final bool isChanged;

  static const _ink = Color(0xFF3F6478);

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(right: 1),
    padding: EdgeInsets.only(left: 6 + hidden, right: 6),
    decoration: BoxDecoration(
      color: _ink.withValues(alpha: isStrong ? .95 : .7),
      borderRadius: BorderRadius.circular(4),
      border: isChosen ? Border.all(color: ChromeColors.text, width: 2) : null,
    ),
    child: Stack(
      alignment: Alignment.centerLeft,
      children: [
        Padding(
          padding: EdgeInsets.only(left: isChanged ? 11 : 0),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: 11.0.chrome(weight: isChosen ? 650 : 550),
          ),
        ),
        if (isChanged)
          const DecoratedBox(
            decoration: BoxDecoration(
              color: StudioColors.accent,
              shape: BoxShape.circle,
            ),
            child: SizedBox.square(dimension: 6),
          ),
      ],
    ),
  );
}
