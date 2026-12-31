part of "studio_controller.dart";

/// A control with what it has on the timeline.
typedef ControlTrack = ({StudioControl control, KnobTrack track});

/// The blocks that the controls of the talk have on the timeline
/// ([StudioControl.trackOf]).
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
      for (final control in [...controlsOf(here), ...controlsOfTalk])
        if (_trackOf(control, read) case final track?
            when track.spans.isNotEmpty)
          (control: control, track: track),
    ];
  }

  KnobTrack? _trackOf(StudioControl control, SignalReader read) {
    try {
      return control.trackOf(read, editOf(control, host: (control, "track")));
    } on Object catch (error, stack) {
      if (_failedTracks.add(control)) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: "presentor",
            context: ErrorDescription(
              'while making the track of the control "${control.label}"',
            ),
          ),
        );
      }
      return null;
    }
  }

  /// What [clock] shows along the talk, or null while it is still read for
  /// the first time. After a change it is the one of before until the new one
  /// was read.
  ClockReading? clockOf(Signal<double> clock) {
    final known = _clocks[clock];
    if (!identical(known?.play, _play) && !_reads.containsKey(clock)) {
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
        while (reading.moveNext()) {
          if (spent.elapsed > StudioController.slice) return _readClocks();
        }
        _reads.remove(clock);
        _clocks[clock] = next;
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
