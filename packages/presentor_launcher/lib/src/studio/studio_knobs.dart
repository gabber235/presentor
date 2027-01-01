part of "studio_controller.dart";

/// A change of a few knobs that goes on: from the first move of a control or
/// a handle until it is let go, given up on, or goes away. The studio has one
/// at a time and is the only one to begin and end it.
class _KnobChange {
  _KnobChange(
    this.host,
    this.control,
    this.start,
    this.seen,
    this.rules,
    this.unread,
  ) : _unreadBefore = {...unread};

  /// The control or handle that makes it.
  final Object host;
  final StudioControl control;
  final KnobValues start;
  late KnobValues now = start;

  /// The talk as it was when the change began.
  final SeenTalk seen;

  /// How the parts of each knob that has any meet those of someone else, as it
  /// was for the slide on which the change began.
  final Map<Knob<Object>, PartsRule> rules;

  /// The texts of the control that do not read.
  final Map<String, UnreadText> unread;
  final Map<String, UnreadText> _unreadBefore;

  /// Whether what was typed last in this change does not read, so there is
  /// nothing to keep.
  bool get isUnread => unread.entries.any(
    (text) => !identical(_unreadBefore[text.key], text.value),
  );

  /// The knobs that are changed: what another process writes to the others
  /// in the meantime stays.
  Iterable<Knob<Object>> get changed => control.knobs.where(
    (knob) => !StudioKnobs._same(now.savedOf(knob), start.savedOf(knob)),
  );
}

/// What the talk lets the presenter change ([StudioControl]), changed from
/// the inspector and from the handles on the slide.
extension StudioKnobs on StudioController {
  /// Whether the talk has anything to change.
  bool get hasControls =>
      _talkControls.isNotEmpty ||
      _slideControls.any((controls) => controls.isNotEmpty);

  /// The slide shown, or null while the timeline is empty.
  int? get shownSlide => shown?.stage.position.slide;

  /// What can be changed of the slide at [slide].
  List<StudioControl> controlsOf(int slide) => _slideControls[slide];

  /// What can be changed of the talk as a whole and is not listed by the
  /// slide shown itself.
  List<StudioControl> get controlsOfTalk {
    final here = shownSlide;
    return [
      for (final control in _talkControls)
        if (here == null || !controlsOf(here).contains(control)) control,
    ];
  }

  /// The names two different knobs have, which would change together.
  Set<String> get sharedKnobNames {
    final seen = <String, Knob<Object>>{};
    return {
      for (final knob in _knobs)
        if (!identical(seen.putIfAbsent(knob.name, () => knob), knob))
          knob.name,
    };
  }

  /// The names the studio file holds a value for and no control offers, such
  /// as of a knob that was renamed, with that value.
  Map<String, Object> get unofferedKnobs {
    final offered = {for (final knob in _knobs) knob.name};
    return {
      for (final MapEntry(key: cell, :value) in _layer.settings.cells.entries)
        if (cell.setting == StudioSetting.knob && !offered.contains(cell.key))
          cell.key: value,
    };
  }

  /// Forgets the value the studio file holds for the knob called [name].
  void forgetKnob(String name) => unset(StudioSetting.knob.on(name));

  /// Whether [control] changes the talk from what its code says, or holds a
  /// value it does not take.
  bool isChanged(StudioControl control) {
    final edit = editOf(control);
    return edit.isChanged || edit.problem != null;
  }

  /// The edit of the knobs of [control], for its line in the inspector or for
  /// another [host], such as its handle. A change shows on the slide at once,
  /// and is written as one step to undo once it is done: only the knobs it
  /// changed, and without the values the code gives itself.
  ///
  /// The slide and the timeline stay as they are while a change goes on, so
  /// what is held stays under the pointer also when the slide gets shorter.
  /// Whoever makes the change keeps the values it began with, and what someone
  /// else saves meanwhile shows on the slide.
  KnobEdit<KnobValues> editOf(StudioControl control, {Object? host}) {
    final by = host ?? control;
    return KnobEdit(
      label: control.label,
      value: () => switch (_knobChange) {
        final change? when change.host == by => change.now,
        _ => _valuesIn(_knobsNow, control.knobs),
      },
      original: () => _valuesIn(deck.overrides, control.knobs),
      problem: () => _problemsOf(control),
      unread: unreadIn(control),
      onStart: () => _startKnobs(by, control),
      onChange: (values) => _changeKnobs(by, control, values),
      onDone: () => _endKnobs(by),
      onCancel: () => _endKnobs(by, keep: false),
    );
  }

  String? _problemsOf(StudioControl control) {
    final values = _valuesIn(_knobsNow, control.knobs);
    final problems = [
      for (final knob in control.knobs)
        if (values.warningOf(knob) case final problem?)
          [if (control != knob) knob.label, problem].join(": "),
    ];
    return problems.isEmpty ? null : problems.join("\n");
  }

  /// Whether the slide in the preview read [knob]. Where it is not known, it
  /// did.
  bool isRead(Knob<Object> knob) =>
      slideData?.signals.knobSettings.any((one) => one.name == knob.name) ??
      true;

  static KnobValues _valuesIn(Overrides overrides, List<Knob<Object>> knobs) =>
      KnobValues.saved(
        knobs,
        (knob) => overrides.valueOf(StudioSetting.knob, knob.name),
      );

  /// A change that corrects a text that did not read goes on from the talk that
  /// text was typed in.
  void _startKnobs(Object host, StudioControl control) {
    if (recording || _closed || _givenUp == host) return;
    if (_knobChange?.host == host) return;
    _keepKnobs();
    look(null);
    final unread = unreadIn(control);
    final since = unread.isEmpty ? null : _unreadSince[control];
    final before = since == null ? _saved : _playedWith(since._rows);
    _knobChange = _KnobChange(
      host,
      control,
      _valuesIn(before, control.knobs),
      since ?? seen,
      {
        for (final knob in control.knobs)
          if (knob.kind case final PartsKind<Object> kind)
            knob: kind.ruleIn(slideData?.signals.read),
      },
      unread,
    );
    cancelGesture = () {
      _endKnobs(host, keep: false);
      _givenUp = host;
    };
  }

  void _changeKnobs(Object host, StudioControl control, KnobValues values) {
    _startKnobs(host, control);
    final change = _knobChange;
    if (change == null || change.host != host) return;
    if (identical(change.now, change.start)) {
      if (_playing) togglePlay();
      _pinPlayhead();
    }
    change.now = values;
    _tryKnobs();
    _notify();
  }

  /// Ends the change [host] makes, if it does. One that was given up on is
  /// over as well, so the next one counts again.
  void _endKnobs(Object host, {bool keep = true}) {
    if (_givenUp == host) _givenUp = null;
    final change = _knobChange;
    if (change == null || change.host != host) return;
    if (keep && !change.isUnread) return _keepKnobs();
    if (change.isUnread) _unreadSince[change.control] = change.seen;
    _knobChange = cancelGesture = null;
    _tryKnobs();
    if (_ahead == null) _pin = null;
    _notify();
  }

  /// Writes the change that goes on, if any, and ends it. One whose text does
  /// not read is given up, and the text stays.
  void _keepKnobs() {
    final change = _knobChange;
    if (change == null) return;
    if (change.isUnread) return _endKnobs(change.host);
    _knobChange = cancelGesture = null;
    final code = _valuesIn(deck.overrides, change.control.knobs);
    final edits = [
      for (final knob in change.changed)
        RowEdit.cell(
          StudioSetting.knob.on(knob.name),
          _same(change.now.savedOf(knob), code.savedOf(knob))
              ? null
              : change.now.savedOf(knob),
          parts: switch ((change.rules[knob], code.savedOf(knob))) {
            (final rule?, final Map<String, Object?> parts) => SettingParts(
              parts,
              rule: rule,
            ),
            _ => null,
          },
        ),
    ];
    _tryKnobs();
    if (edits.isNotEmpty) {
      return change.seen.edit(() => unawaited(_edit(StudioChange(edits))));
    }
    if (_ahead == null) _pin = null;
    _notify();
  }

  /// What [change] and whoever saved another value of [knob] meanwhile make
  /// of it, as long as it goes on.
  Object _metOf(_KnobChange change, Knob<Object> knob) {
    final mine = change.now.savedOf(knob);
    final was = change.start.savedOf(knob);
    final theirs = _valuesIn(_saved, [knob]).savedOf(knob);
    return switch ((change.rules[knob], was, mine, theirs)) {
      (
        final rule?,
        final Map<String, Object?> was,
        final Map<String, Object?> ours,
        final Map<String, Object?> theirs,
      ) =>
        rule.meet(was, ours, theirs).ours,
      _ => mine,
    };
  }

  /// Works out what the talk plays with now, with the change that goes on.
  void _tryKnobs() {
    final change = _knobChange;
    _knobsNow = change == null
        ? _saved
        : Overrides({
            ..._saved.cells,
            for (final knob in change.changed)
              StudioSetting.knob.on(knob.name): _metOf(change, knob),
          });
  }

  static bool _same(Object? a, Object? b) =>
      const DeepCollectionEquality().equals(a, b);

  static bool _sameKnobs(Overrides one, Overrides other) {
    Map<StudioCell, Object> knobsOf(Overrides overrides) => {
      for (final MapEntry(key: cell, :value) in overrides.cells.entries)
        if (cell.setting == StudioSetting.knob) cell: value,
    };
    return identical(one, other) || _same(knobsOf(one), knobsOf(other));
  }

  /// Keeps the playhead at the same moment of the same stage from here on,
  /// while a knob makes the stages longer or shorter, until the talk has been
  /// played again or the playhead is moved.
  void _pinPlayhead() {
    if (_pin?.at == _playhead || _returnTime != null) return;
    final here = _timeline.at(_playhead);
    _pin = here == null
        ? null
        : (key: here.stage.key, within: here.within, at: _playhead);
  }

  /// Follows the stage the playhead is pinned to on the timeline as it is now.
  void _followPin() {
    final pin = _pin;
    if (pin == null) return;
    final stage = _timeline.stages.firstWhereOrNull(
      (stage) => stage.key == pin.key,
    );
    if (pin.at != _playhead || stage == null) {
      _pin = null;
      return;
    }
    final last = stage.length - 1.frames;
    _playhead = stage.start + (pin.within < last ? pin.within : last);
    _pin = _ahead == null && _knobChange == null
        ? null
        : (key: pin.key, within: pin.within, at: _playhead);
  }

  /// The control whose handle or line is pointed at or taken, or null.
  StudioControl? get activeControl => _activeControl;

  /// Whether the handle of [activeControl] is held, so its line is to be
  /// seen.
  bool get takesControl => _takesControl;

  /// Has [control] stand out on the slide and in the inspector. One whose
  /// handle is [taken] shows its line in place of what is selected, except of
  /// a clip whose waveform is open, which would move the playhead.
  void pointAt(StudioControl? control, {bool taken = false}) {
    if (control == _activeControl && taken == _takesControl) return;
    _activeControl = control;
    _takesControl = taken;
    if (taken && waveform == null) _selected = null;
    _notify();
  }

  /// Whether the handles of the controls show on the slide.
  bool get showsHandles => _showsHandles;

  set showsHandles(bool shows) {
    _showsHandles = shows;
    _notify();
  }

  /// The controls that can have a handle on the slide now, with their
  /// edits: none while the talk plays, or shows a version that is not saved.
  Map<StudioControl, KnobEdit<KnobValues>> get handled {
    final here = shownSlide;
    if (!_showsHandles || _playing || recording || looking || here == null) {
      return const {};
    }
    return {
      for (final control in [...controlsOf(here), ...controlsOfTalk])
        control: editOf(control, host: (control, "handle")),
    };
  }

  /// What Studio calls the slide at [slide].
  String nameOfSlide(int slide) {
    final found = deck.slides[slide];
    return found.label ?? studioName(found.id);
  }

  /// What the code gives for [knob], as it is saved.
  Object codedValueOf(Knob<Object> knob) =>
      _valuesIn(deck.overrides, [knob]).savedOf(knob);

  /// Shows the slide at [slide] as it ends.
  void goToSlide(int slide) {
    if (_endOf(slide) case final end?) seek(end, sound: false);
  }

  /// The last moment of the slide at [slide], or null where none plays.
  Duration? _endOf(int slide) {
    final last = timeline.stages
        .where((stage) => stage.position.slide == slide)
        .lastOrNull;
    if (last == null) return null;
    final end = last.end - 1.frames;
    return end > last.start ? end : last.start;
  }

  /// The play the slide shows: [play], and while a knob is changed or a
  /// changed one has the talk played again, that slide tried with it, so it
  /// follows at once.
  Playthrough get picture {
    final slide = shownSlide;
    final knobs = looking ? _overrides : _knobsNow;
    if (slide == null || _sameKnobs(knobs, _play.overrides)) return _play;
    final trial = _trial;
    if (trial != null &&
        identical(trial.of, _play) &&
        identical(trial.knobs, knobs) &&
        trial.slide == slide) {
      return trial.play;
    }
    final play = _play.trying(knobs, chapter: slide);
    _trial = (of: _play, knobs: knobs, slide: slide, play: play);
    return play;
  }
}
