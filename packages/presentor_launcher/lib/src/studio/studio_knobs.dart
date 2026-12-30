part of "studio_controller.dart";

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
    return edit.isChanged ||
        control.knobs.any((knob) => edit.value.problemOf(knob) != null);
  }

  /// The edit of the knobs of [control]: a change shows on the slide at once,
  /// and is written as one step to undo once it is done. A value the code
  /// gives itself is not kept in the file.
  KnobEdit<KnobValues> editOf(StudioControl control) => KnobEdit(
    label: control.label,
    value: () => _valuesIn(_overrides, control.knobs),
    original: () => _valuesIn(deck.overrides, control.knobs),
    onChange: (values) => _changeKnobs(control.knobs, values),
    onDone: () {
      cancelGesture = null;
      _ignoresKnobs = false;
      commitPreview();
    },
    onCancel: _dropKnobs,
  );

  static KnobValues _valuesIn(Overrides overrides, List<Knob<Object>> knobs) =>
      KnobValues.saved(
        knobs,
        (knob) => overrides.valueOf(StudioSetting.knob, knob.name),
      );

  void _changeKnobs(List<Knob<Object>> knobs, KnobValues values) {
    if (_ignoresKnobs || recording) return;
    cancelGesture = () {
      _dropKnobs();
      _ignoresKnobs = true;
    };
    final kept = _pending.fold(_file, StudioController._written).layer;
    final code = _valuesIn(deck.overrides, knobs);
    final edits = <RowEdit>[];
    for (final knob in knobs) {
      if (values.problemOf(knob) != null) continue;
      final cell = StudioSetting.knob.on(knob.name);
      final value = knob.kind.save(values.read(knob));
      final saved = _same(value, knob.kind.save(code.read(knob)))
          ? null
          : value;
      if (_same(saved, kept.settings.cells[cell])) continue;
      edits.add(RowEdit.cell(cell, saved));
    }
    previewAll(edits);
  }

  void _dropKnobs() {
    cancelGesture = null;
    preview(null);
  }

  static bool _same(Object? a, Object? b) =>
      const DeepCollectionEquality().equals(a, b);

  /// The control whose handle or line is pointed at or taken, or null.
  StudioControl? get activeControl => _activeControl;

  /// Whether the handle of [activeControl] is held, so its line is to be
  /// seen.
  bool get takesControl => _takesControl;

  /// Has [control] stand out on the slide and in the inspector. One whose
  /// handle is [taken] shows its line, in place of what is selected.
  void pointAt(StudioControl? control, {bool taken = false}) {
    if (control == _activeControl && taken == _takesControl) return;
    _activeControl = control;
    _takesControl = taken;
    if (taken) _selected = null;
    _notify();
  }

  /// Whether the handles of the controls show on the slide.
  bool get showsHandles => _showsHandles;

  set showsHandles(bool shows) {
    _showsHandles = shows;
    _notify();
  }

  /// The controls that can have a handle on the slide now, with their
  /// edits: none while the talk plays.
  Map<StudioControl, KnobEdit<KnobValues>> get handled {
    final here = shownSlide;
    if (!_showsHandles || _playing || recording || here == null) {
      return const {};
    }
    return {
      for (final control in [...controlsOf(here), ...controlsOfTalk])
        control: editOf(control),
    };
  }

  /// Shows the slide at [slide] as it ends.
  void goToSlide(int slide) {
    final last = timeline.stages
        .where((stage) => stage.position.slide == slide)
        .lastOrNull;
    if (last == null) return;
    final end = last.end - 1.frames;
    seek(end > last.start ? end : last.start, sound: false);
  }

  /// The play the slide shows: [play], and while a changed knob has the talk
  /// played again, that slide tried with it, so it follows at once.
  Playthrough get picture {
    final ahead = _ahead;
    final slide = shownSlide;
    if (ahead == null || slide == null || !_knobsDiffer(ahead)) return _play;
    if (_trial case (
      of: final of,
      slide: final tried,
      :final play,
    ) when identical(of, ahead) && tried == slide) {
      return play;
    }
    final play = _play.trying(ahead.overrides, chapter: slide);
    _trial = (of: ahead, slide: slide, play: play);
    return play;
  }

  bool _knobsDiffer(Playthrough ahead) {
    Map<StudioCell, Object> knobsOf(Playthrough play) => {
      for (final MapEntry(key: cell, :value) in play.overrides.cells.entries)
        if (cell.setting == StudioSetting.knob) cell: value,
    };
    return !_same(knobsOf(ahead), knobsOf(_play));
  }
}
