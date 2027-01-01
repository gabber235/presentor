part of "studio_controller.dart";

/// A control with what it has on the timeline, and from when to when each
/// block of it goes on, by its place in the track.
typedef ControlTrack = ({
  TimelineControl control,
  KnobTrack track,
  Map<int, KnobSpan> spans,
});

/// The blocks that the controls of the talk have on the timeline
/// ([TimelineControl.trackOf]).
extension StudioControlTracks on StudioController {
  /// The slide that is shown with its signals, for the controls that follow
  /// it, or null before the first one.
  PresentationData? get slideData => _slideData;

  /// Takes [data] as the slide that is shown.
  void showsSlide(PresentationData data) {
    final before = _slideData;
    if (_closed ||
        identical(before?.signals, data.signals) &&
            identical(before?.presentor, data.presentor)) {
      return;
    }
    _slideData = data;
    _notify();
  }

  /// What the controls of the slide shown and of the whole talk have on the
  /// timeline, from the signals that [read] gives. A control that fails is
  /// left out, and told of once.
  List<ControlTrack> controlTracks(SignalReader read) {
    final here = shownSlide;
    if (here == null) return const [];
    return [
      for (final control in [
        ...controlsOf(here),
        ...controlsOfTalk,
      ].whereType<TimelineControl>())
        if (_trackOf(control, read) case final track?
            when track.spans.isNotEmpty)
          track,
    ];
  }

  ControlTrack? _trackOf(TimelineControl control, SignalReader read) {
    try {
      final track = control.trackOf(
        read,
        editOf(control, host: (control, "track")),
      );
      if (track == null) return null;
      return (
        control: control,
        track: track,
        spans: {
          for (final (index, edit) in track.spans.indexed)
            if (edit.value case final span
                when span.start.isFinite && span.end.isFinite)
              index: span,
        },
      );
    } on Object catch (error, stack) {
      _reportTrack(
        control,
        error,
        stack,
        'while making the track of the control "${control.label}"',
      );
      return null;
    }
  }

  /// Tells of what went wrong with the track or the clock [about], once.
  void _reportTrack(
    Object about,
    Object error,
    StackTrace stack,
    String during,
  ) {
    if (!_failedTracks.add(about)) return;
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stack,
        library: "presentor",
        context: ErrorDescription(during),
      ),
    );
  }

  /// The second at which there is most to see of the block at [index] of [of],
  /// or null where the talk does not say or fails to.
  double? looksAt(ControlTrack of, int index) {
    try {
      final at = of.track.looksAt?.call(index);
      return at != null && at.isFinite ? at : null;
    } on Object catch (error, stack) {
      _reportTrack(
        of.control,
        error,
        stack,
        'while asking where to look at "${of.control.label}"',
      );
      return null;
    }
  }

  /// When the slide shown lasts, or null without one.
  ({Duration start, Duration end})? get timeOfSlide {
    final stages = _timeline.stages.where(
      (stage) => stage.position.slide == shownSlide,
    );
    if (stages.isEmpty) return null;
    return (start: stages.first.start, end: stages.last.end);
  }

  /// What [clock] shows along the talk, or null while it is still read for
  /// the first time. After a change it is the one of before until the new one
  /// was read, and stays that where the clock fails.
  ClockReading? clockOf(Signal<double> clock) {
    final known = _clocks[clock];
    if (!identical(known?.play, _play) &&
        !identical(_failedClocks[clock], _play) &&
        !_reads.containsKey(clock)) {
      final next = ClockReading(_play, clock);
      _reads[clock] = (next, next.reading(before: known).iterator);
      _readClocks();
    }
    return known;
  }

  void _readClocks() {
    _clockFrame ??= SchedulerBinding.instance.scheduleFrameCallback((_) {
      _clockFrame = null;
      if (_closed) return;
      final spent = Stopwatch()..start();
      for (final MapEntry(key: clock, value: (next, reading))
          in _reads.entries.toList()) {
        try {
          while (reading.moveNext()) {
            if (spent.elapsed > StudioController.slice) return _readClocks();
          }
          _clocks[clock] = next;
        } on Object catch (error, stack) {
          _failedClocks[clock] = next.play;
          _reportTrack(
            clock,
            error,
            stack,
            "while reading the clock of a track along the talk",
          );
        }
        _reads.remove(clock);
      }
      _notify();
    });
  }

  void _dropClocks() {
    if (_clockFrame case final id?) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(id);
    }
    _clockFrame = null;
    _reads.clear();
  }

  /// Whether a control or a handle is changing something now.
  bool get changesKnobs => _knobChange != null;
}
