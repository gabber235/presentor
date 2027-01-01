part of "presenter_view.dart";

/// The notes of every step of the slide: past steps dim, the current one
/// large and framed, and the ones to come smaller, with buttons for the
/// size of the text. Give it a bounded height.
class PresenterNotes extends HookWidget {
  /// Creates the notes.
  const PresenterNotes({super.key});

  static const _smallest = 0.7;
  static const _largest = 1.9;
  static const _scaleStep = 0.15;

  @override
  Widget build(BuildContext context) {
    final PresenterScene(:presentor, :steps, :stage, :slide) =
        PresenterScene.of(context);
    final textScale = useState(1.0);
    final scale = textScale.value;
    void onScale(double scale) => textScale.value = scale;
    final currentKey = useMemoized(GlobalKey.new);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    useEffect(() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final current = currentKey.currentContext;
        if (current == null || !current.mounted) return;
        Scrollable.ensureVisible(
          current,
          alignment: 0.2,
          duration: reduceMotion ? Duration.zero : 300.ms,
          curve: Curves.easeOutCubic,
        );
      });
      return null;
    }, [slide, stage, scale]);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: ChromeColors.raised,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 14, 14, 4),
            child: Row(
              children: [
                Text(
                  "Step ${stage + 1} of ${steps.length}",
                  style: 15.0.chrome(color: ChromeColors.muted, weight: 400),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _StepClock(
                    clock: presentor.talkClock,
                    planned: steps[stage].planned,
                    usually: () => Presentation.maybeTalkTimingOf(
                      context,
                    )?.usually(presentor.playthrough.stageKey(slide, stage)),
                  ),
                ),
                _SizeButton(
                  label: "A−",
                  tooltip: "Smaller text",
                  onPressed: scale > _smallest
                      ? () => onScale(max(_smallest, scale - _scaleStep))
                      : null,
                ),
                const SizedBox(width: 4),
                _SizeButton(
                  label: "A+",
                  tooltip: "Larger text",
                  onPressed: scale < _largest
                      ? () => onScale(min(_largest, scale + _scaleStep))
                      : null,
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, step) in steps.indexed)
                    _Step(
                      key: index == stage ? currentKey : null,
                      presentor: presentor,
                      number: index + 1,
                      notes: step.notes,
                      when: index.compareTo(stage),
                      scale: scale,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The notes of step [number]. [when] is negative for a step that has been
/// shown, zero for the current one and positive for one to come. A secret
/// note is covered in a step to come and while the secrets are hidden.
///
/// Every step has the same padding and frame width, so the text of all
/// steps starts at the same place; only the current one shows its frame.
class _Step extends StatelessWidget {
  const _Step({
    required this.presentor,
    required this.number,
    required this.notes,
    required this.when,
    required this.scale,
    super.key,
  });

  final Presentor presentor;
  final int number;
  final List<ScriptNote> notes;
  final int when;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final current = when == 0;
    final covered = when > 0 || SecretMode.hiddenOf(context);
    final notes = [
      for (final note in this.notes)
        if (covered) note.covered else note,
    ];
    final size =
        switch (when) {
          < 0 => 20.0,
          0 => 32.0,
          _ => 22.0,
        } *
        scale;
    final color = switch (when) {
      < 0 => ChromeColors.muted,
      0 => ChromeColors.text,
      _ => const Color(0xFFC9D1DD),
    };
    final style = size.chrome(
      color: color,
      weight: current ? 500 : 400,
      height: 1.35,
    );

    return AnimatedContainer(
      duration: 200.ms,
      margin: const EdgeInsets.symmetric(vertical: 3),
      padding: const EdgeInsets.fromLTRB(16, 12, 18, 12),
      decoration: BoxDecoration(
        color: current ? ChromeColors.navy : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: current ? ChromeColors.accent : Colors.transparent,
          width: 2,
        ),
      ),
      child: Opacity(
        opacity: when < 0 ? 0.6 : 1,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            SizedBox(
              width: 40 * scale,
              child: Text(
                "$number",
                style: (size * 0.7).chrome(
                  color: current
                      ? ChromeColors.accentLight
                      : ChromeColors.muted,
                  weight: 600,
                  height: 1.35,
                ),
              ),
            ),
            Expanded(
              child: notes.isEmpty
                  ? Text(
                      current ? "No notes for this step" : "No notes",
                      style: style.copyWith(color: ChromeColors.muted),
                    )
                  : current
                  ? _TimedNotes(
                      presentor: presentor,
                      notes: notes,
                      style: style,
                      scale: scale,
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (index, note) in notes.indexed)
                          _NoteLine(
                            lineHeight: style.fontSize! * style.height!,
                            first: index == 0,
                            marked: notes.length > 1,
                            scale: scale,
                            marker: _Dot(size: 7 * scale, color: color),
                            child: Text(note.text, style: style),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The color of the notes of the current step that are not due yet, and of
/// those long done: clearly darker than the note being said, yet readable.
const _dimNote = Color(0xFF6E7A8E);

/// How long a note fades after the next one is due: slowly, so a note the
/// presenter is still finishing stays readable while the eye moves on.
const _noteFade = Duration(seconds: 6);

/// How long a note glows once it is due, to draw the eye to it.
const _noteArrival = Duration(milliseconds: 1200);

/// The notes of the current step, following the animation.
///
/// The note the step has reached last is bright with a filled dot, and
/// glows for a moment when it is due. Notes before it fade slowly. The next
/// note has a ring before it that fills up, with the seconds left, until it
/// is due; later notes are dim.
class _TimedNotes extends HookWidget {
  const _TimedNotes({
    required this.presentor,
    required this.notes,
    required this.style,
    required this.scale,
  });

  final Presentor presentor;
  final List<ScriptNote> notes;
  final TextStyle style;
  final double scale;

  @override
  Widget build(BuildContext context) {
    Duration played() => presentor.hasEnded
        ? notes.last.at + _noteArrival + _noteFade
        : presentor.stageTime;

    final now = useState(played());
    useTicker((_) => now.value = played());
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final time = now.value;
    final reached = notes.lastIndexWhere((note) => note.at <= time);

    double since(Duration moment, Duration span) =>
        ((time - moment).inMicroseconds / span.inMicroseconds).clamp(0, 1);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, note) in notes.indexed)
          if (index < reached)
            _NoteLine(
              lineHeight: style.fontSize! * style.height!,
              first: index == 0,
              marked: notes.length > 1,
              scale: scale,
              marker: _Dot(size: 8 * scale, color: _dimNote),
              child: Text(
                note.text,
                style: style.copyWith(
                  color: Color.lerp(
                    ChromeColors.text,
                    _dimNote,
                    since(notes[index + 1].at, _noteFade),
                  ),
                ),
              ),
            )
          else if (index == reached)
            _NoteLine(
              lineHeight: style.fontSize! * style.height!,
              first: index == 0,
              marked: notes.length > 1,
              scale: scale,
              glow: reduceMotion || notes.length < 2
                  ? 0
                  : 1 - since(note.at, _noteArrival),
              marker: _Dot(size: 12 * scale, color: ChromeColors.accentLight),
              child: Text(note.text, style: style),
            )
          else if (index == reached + 1)
            _NoteLine(
              lineHeight: style.fontSize! * style.height!,
              first: index == 0,
              marked: true,
              scale: scale,
              marker: _Countdown(
                size: 34 * scale,
                left: note.at - time,
                filled: since(
                  reached < 0 ? Duration.zero : notes[reached].at,
                  note.at - (reached < 0 ? Duration.zero : notes[reached].at),
                ),
              ),
              child: Text(note.text, style: style.copyWith(color: _dimNote)),
            )
          else
            _NoteLine(
              lineHeight: style.fontSize! * style.height!,
              first: index == 0,
              marked: true,
              scale: scale,
              marker: _Dot(
                size: 8 * scale,
                color: ChromeColors.line,
                hollow: true,
              ),
              child: Text(note.text, style: style.copyWith(color: _dimNote)),
            ),
      ],
    );
  }
}

/// One note with its [marker] before it, in a column of the same width for
/// every note, so their text lines up. Without [marked] the column stays
/// empty, as for a step with a single note. [glow] lights up the note, from
/// 0 to 1.
class _NoteLine extends StatelessWidget {
  const _NoteLine({
    required this.lineHeight,
    required this.first,
    required this.marked,
    required this.scale,
    required this.marker,
    required this.child,
    this.glow = 0,
  });

  /// The height of the note's first line, which the marker is centered on.
  final double lineHeight;
  final bool first;
  final bool marked;
  final double scale;
  final Widget marker;
  final Widget child;
  final double glow;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: first ? 0 : 10 * scale),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: ChromeColors.accent.withValues(alpha: 0.35 * glow),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 50 * scale,
              height: lineHeight,
              child: marked ? Center(child: marker) : null,
            ),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.size, required this.color, this.hollow = false});

  final double size;
  final Color color;
  final bool hollow;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: hollow ? null : color,
        border: hollow ? Border.all(color: color, width: 1.5) : null,
      ),
    );
  }
}

/// A ring that fills as the next note comes due, [filled] from 0 to 1, with
/// the whole seconds [left] in it.
class _Countdown extends StatelessWidget {
  const _Countdown({
    required this.size,
    required this.left,
    required this.filled,
  });

  final double size;
  final Duration left;
  final double filled;

  @override
  Widget build(BuildContext context) {
    final seconds = (left.inMilliseconds / 1000).ceil();
    final close = left <= const Duration(seconds: 1);
    return Semantics(
      label: "Next note in $seconds seconds",
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _RingPainter(
            filled: filled,
            color: close ? ChromeColors.text : ChromeColors.accentLight,
          ),
          child: Center(
            child: Text(
              "$seconds",
              style: (size * 0.48).chrome(
                color: close ? ChromeColors.text : ChromeColors.accentLight,
                weight: 600,
                height: 1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.filled, required this.color});

  final double filled;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.1;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    canvas
      ..drawArc(
        rect,
        0,
        2 * pi,
        false,
        Paint()
          ..color = ChromeColors.line
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      )
      ..drawArc(
        rect,
        -pi / 2,
        2 * pi * filled,
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = stroke,
      );
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.filled != filled || oldDelegate.color != color;
}

class _SizeButton extends StatelessWidget {
  const _SizeButton({
    required this.label,
    required this.tooltip,
    required this.onPressed,
  });

  final String label;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: ChromeColors.navy,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(8),
          hoverColor: ChromeColors.line,
          child: SizedBox(
            width: 38,
            height: 32,
            child: Center(
              child: Text(
                label,
                style: 14.0.chrome(
                  color: onPressed == null
                      ? ChromeColors.line
                      : ChromeColors.muted,
                  weight: 600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
