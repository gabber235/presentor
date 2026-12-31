part of "studio_controller.dart";

/// Where a [ConflictVersion] comes from. Which side of a merge is the
/// presenter's own differs between a merge and a rebase, so nothing here is
/// called theirs.
enum VersionOrigin {
  /// What the studio file holds now, and so what the talk plays with.
  inUse,

  /// What the file held once the versions met, where that was changed since.
  before,

  /// What was made elsewhere, on another branch or by someone else meanwhile.
  other,
}

/// One of the versions to choose from of what was edited differently
/// ([StudioConflict]).
@immutable
class ConflictVersion {
  const ConflictVersion._(
    this.conflict,
    this.origin,
    this.side, {
    this.number,
    this.isGone = false,
    this.change,
    this.problem,
  });

  /// What it is a version of.
  final StudioConflict conflict;

  /// Where it comes from.
  final VersionOrigin origin;

  /// Which of several others it is, from 1, or null for the only one.
  final int? number;

  /// What tells it from the other versions of its conflict.
  Object get name => number == null ? origin : (origin, number);

  /// The value, or the row by column, as the file stores it; null where this
  /// version has none.
  final Object? side;

  /// Whether what it is a value of was removed since.
  final bool isGone;

  /// What choosing it writes, which settles the conflict, or null when it
  /// cannot be chosen.
  final StudioChange? change;

  /// Why it cannot be chosen, or null.
  final String? problem;

  /// What else there is to choose that choosing it ends, since it removes what
  /// that is on.
  List<StudioConflict> get ends => [
    for (final edit in change?.edits ?? const <RowEdit>[])
      for (final settled in edit.settles)
        if (settled != conflict) settled,
  ];

  @override
  bool operator ==(Object other) =>
      other is ConflictVersion &&
      other.origin == origin &&
      other.conflict == conflict &&
      StudioKnobs._same(other.side, side);

  @override
  int get hashCode => Object.hash(origin, conflict);
}

/// What has more than one version, from a git merge or from two people who
/// edited it at once, to look at and choose from. An edit of such a value keeps every version, until one is chosen here.
extension StudioConflicts on StudioController {
  /// How much there is left to choose.
  int get conflictCount => _kept.conflicts.length;

  /// Everything left to choose, in the order of the talk, after what belongs
  /// to no slide.
  List<StudioConflict> get conflicts => _kept.conflicts.sortedBy<num>(
    (conflict) => slideOfConflict(conflict) ?? -1,
  );

  /// The one that is open to choose, or null without any.
  StudioConflict? get openConflict {
    final all = conflicts;
    return all.contains(_openConflict) ? _openConflict : all.firstOrNull;
  }

  /// Opens [conflict] to choose, and shows where it is in the talk.
  void openToChoose(StudioConflict conflict) {
    _openConflict = conflict;
    look(null);
    if (_momentOf(conflict) case final moment?) seek(moment, sound: false);
    _notify();
  }

  /// The versions of [conflict]: what is in use now first, then those that
  /// differ from it.
  List<ConflictVersion> versionsOf(StudioConflict conflict) =>
      _versionsIn(_kept, conflict);

  static List<ConflictVersion> _versionsIn(
    StudioRows rows,
    StudioConflict conflict,
  ) {
    ConflictVersion taking(VersionOrigin origin, Object? side, {int? number}) {
      StudioChange? change;
      String? problem;
      try {
        change = conflict.taking(side, rows: rows);
      } on FormatException catch (error) {
        problem = error.message;
      }
      return ConflictVersion._(
        conflict,
        origin,
        side,
        number: number,
        change: change,
        problem: problem,
      );
    }

    final held = conflict.heldIn(rows);
    final table = conflict.described;
    final others = conflict.others
        .whereNot((side) => StudioKnobs._same(side, held))
        .toList();
    return [
      ConflictVersion._(
        conflict,
        VersionOrigin.inUse,
        held,
        isGone:
            conflict.column != null &&
            table != null &&
            table.name != StudioTable.settings.name &&
            !rows.holds(table, conflict.key),
        change: conflict.keepingIn(rows),
      ),
      if (!StudioKnobs._same(conflict.ours, held))
        taking(VersionOrigin.before, conflict.ours),
      for (final (index, side) in others.indexed)
        taking(
          VersionOrigin.other,
          side,
          number: others.length == 1 ? null : index + 1,
        ),
    ];
  }

  /// The version the talk shows without saving it, or null while it shows what
  /// the file holds.
  ConflictVersion? get lookedAt => _lookedAt;

  /// Whether the talk shows another version than the file holds. No edit is
  /// made of that: whatever makes one ends the look first.
  bool get looking => switch (_lookedAt) {
    ConflictVersion(:final origin, change: _?) => origin != VersionOrigin.inUse,
    _ => false,
  };

  /// Shows the talk with [version], where it is in the talk, without saving
  /// it, or with null as it is again. An edit ends the look, and so does
  /// another version of the file that has no such version.
  void look(ConflictVersion? version) {
    if (_disposed || version == _lookedAt || recording) return;
    if (version != null) {
      if (previewing) return;
      final slide = slideOfConflict(version.conflict);
      final moment = _momentOf(version.conflict);
      if (slide != shownSlide && moment != null) seek(moment, sound: false);
    }
    _lookedAt = version;
    _show();
  }

  /// [version] as the file has it now, or null where it has it no more.
  ConflictVersion? _asItIs(ConflictVersion version) =>
      _kept.conflicts.contains(version.conflict)
      ? versionsOf(version.conflict).firstWhereOrNull((one) => one == version)
      : null;

  /// Writes [version] as one step to undo, which opens its conflict again,
  /// and opens the next one. Where the file no longer holds what the version
  /// was shown beside, nothing is chosen and it is open again as it is now.
  Future<void> choose(ConflictVersion version) async {
    final change = version.change;
    if (change == null || recording) return;
    _keepKnobs();
    final all = conflicts;
    final after = all.indexOf(version.conflict) + 1;
    final sent = _send(change, _Kind.edit);
    final next = [
      ...all.skip(after),
      ...all.take(after),
    ].firstWhereOrNull(conflicts.contains);
    if (next != null) openToChoose(next);
    if (_isChosen(await sent, version.conflict)) _sayChosen();
  }

  /// Whether [chooseEvery] would settle anything with [origin].
  bool canChooseEvery(VersionOrigin origin) {
    final rows = _kept;
    if (!identical(_everyOf.rows, rows)) _everyOf = (rows: rows, can: {});
    return _everyOf.can[origin] ??= rows.conflicts.any(
      (conflict) => switch (_everyIn(rows, conflict, origin)) {
        [final version] => version.change != null,
        _ => false,
      },
    );
  }

  /// The versions of [conflict] that all at once has to pick from for
  /// [origin]: what is in use where there is no such version any more.
  static List<ConflictVersion> _everyIn(
    StudioRows rows,
    StudioConflict conflict,
    VersionOrigin origin,
  ) {
    final versions = _versionsIn(rows, conflict);
    final found = versions.where((one) => one.origin == origin).toList();
    return found.isEmpty ? [versions.first] : found;
  }

  /// Keeps what is in use for everything left to choose, or takes the other
  /// version of all that has one that fits, as one step to undo. It says how
  /// many stay open and why, and opens the first of those.
  Future<void> chooseEvery(VersionOrigin origin) async {
    if (recording) return;
    _keepKnobs();
    look(null);
    var rows = _kept;
    final edits = <RowEdit>[];
    final several = <StudioConflict>[];
    final unfit = <StudioConflict>[];
    for (final conflict in conflicts) {
      if (!rows.conflicts.contains(conflict)) continue;
      final found = _everyIn(rows, conflict, origin);
      if (found.length > 1) {
        several.add(conflict);
        continue;
      }
      final change = found.single.change;
      if (change == null) {
        unfit.add(conflict);
        continue;
      }
      edits.addAll(change.edits);
      rows = StudioController._apply(rows, change);
    }
    if (edits.isNotEmpty) {
      final sent = _send(StudioChange(edits, whole: true), _Kind.edit);
      if (!_isChosen(await sent)) return;
    }
    final open = conflicts;
    several.retainWhere(open.contains);
    unfit.retainWhere(open.contains);
    final left = {...several, ...unfit};
    final first = open.firstWhereOrNull(left.contains);
    if (first == null) return _sayChosen();
    openToChoose(first);
    _say(_sayLeft(several.length, unfit.length), lasts: 10.seconds);
    _notify();
  }

  static String _sayLeft(int several, int unfit) => switch ((several, unfit)) {
    (1, 0) => "1 choice left. It has 3 or more versions.",
    (_, 0) => "$several choices left. Each has 3 or more versions.",
    (0, 1) => "1 choice left. The other version is unavailable.",
    (0, _) => "$unfit choices left. The other version is unavailable for each.",
    (1, 1) =>
      "2 choices left. One has 3 or more versions. The other has an "
          "unavailable version.",
    _ =>
      "${several + unfit} choices left. $several ha${several == 1 ? "s" : "ve"} "
          "3 or more versions. $unfit ha${unfit == 1 ? "s" : "ve"} an "
          "unavailable version.",
  };

  /// Whether a choice that did [applied] was written. Where the file held
  /// something else by then it says so, and opens [conflict] as it is now.
  bool _isChosen(AppliedChange? applied, [StudioConflict? conflict]) {
    if (applied == null || _closed) return false;
    if (applied.skipped.isEmpty) return true;
    final now = conflict == null
        ? null
        : conflicts.firstWhereOrNull(conflict.isWith);
    if (now != null) openToChoose(now);
    _say(switch ((conflict, now)) {
      (null, _) => "The talk changed. Make your choices again.",
      (_, null) =>
        "Your choice wasn't saved. There's nothing left to choose here.",
      _ => "The talk changed. Choose again.",
    }, lasts: 10.seconds);
    _notify();
    return false;
  }

  void _sayChosen() {
    if (conflictCount > 0) return;
    _say("All choices saved. Use Undo to choose again.");
    _notify();
  }

  /// Plays the sound of [version], a version of a clip, on its own, or stops
  /// it when it is the one that sounds.
  void listenToVersion(ConflictVersion version) {
    look(version);
    if (_heard != version) stopPreview();
    _heard = version;
    final id = "${version.conflict.key.first}";
    final placed = _timeline.clips.where((p) => p.clip.id == id).firstOrNull;
    if (placed != null) listen(placed);
  }

  /// The knob [conflict] is on, or null where it is on something else or the
  /// talk offers the knob no more.
  Knob<Object>? knobOfConflict(StudioConflict conflict) =>
      _knobNameOf(conflict) == null
      ? null
      : _knobs.where((knob) => knob.name == _knobNameOf(conflict)).firstOrNull;

  static String? _knobNameOf(StudioConflict conflict) =>
      conflict.table == StudioTable.settings.name &&
          conflict.key.lastOrNull == StudioSetting.knob.name
      ? "${conflict.key.first}"
      : null;

  /// The slide [conflict] belongs to, or null for the whole talk and for what
  /// the talk does not reach any more.
  int? slideOfConflict(StudioConflict conflict) {
    if (_knobNameOf(conflict) == null) {
      final moment = _momentOf(conflict);
      return moment == null ? null : _timeline.at(moment)?.stage.position.slide;
    }
    final knob = knobOfConflict(conflict);
    bool offers(int slide) =>
        controlsOf(slide).any((control) => control.knobs.contains(knob));
    final here = shownSlide;
    if (here != null && offers(here)) return here;
    return [
      for (var slide = 0; slide < deck.slides.length; slide++)
        if (offers(slide)) slide,
    ].firstOrNull;
  }

  /// When the talk plays what [conflict] is on, or null where it does not.
  Duration? _momentOf(StudioConflict conflict) {
    if (_knobNameOf(conflict) != null) {
      final slide = slideOfConflict(conflict);
      return slide == null || slide == shownSlide ? null : _endOf(slide);
    }
    final id = "${conflict.key.first}";
    if (conflict.table == StudioTable.settings.name) return _startOf(id);
    if (conflict.table == StudioTable.clips.name) {
      final placed = _timeline.clips.where((p) => p.clip.id == id).firstOrNull;
      if (placed != null) return placed.start;
    }
    final table = conflict.described;
    if (table == null) return null;
    final rows = [
      _kept.under(table, conflict.key).firstOrNull,
      if (conflict.column == null) ...conflict.versions,
    ];
    return [
      for (final row in rows)
        if (row case {"key": final String key}) ?_startOf(key),
    ].firstOrNull;
  }

  Duration? _startOf(String key) =>
      _starts[key] ??
      _starts.entries
          .where((start) => ScriptKey.withoutRounds(start.key) == key)
          .firstOrNull
          ?.value;

  /// What [conflict] is on and where that is, for the presenter.
  ({String what, String where}) describe(StudioConflict conflict) {
    final slide = slideOfConflict(conflict);
    final what = nameOfRow(
      conflict.described ?? StudioTable.settings,
      conflict.key,
      conflict.column,
      rows: conflict.column == null
          ? [...conflict.others, conflict.ours, conflict.base]
          : const [],
    );
    if (_knobNameOf(conflict) != null) {
      return (
        what: what,
        where: switch (slide) {
          _ when knobOfConflict(conflict) == null =>
            "This setting isn't in the talk",
          null => "Whole talk",
          final slide => "Slide ${nameOfSlide(slide)}",
        },
      );
    }
    final moment = _momentOf(conflict);
    final stage = moment == null ? null : _timeline.at(moment)?.stage;
    return (
      what: what,
      where: slide == null || stage == null
          ? "No matching point on the timeline"
          : "Slide ${nameOfSlide(slide)}, stage ${studioName(stage.key)}",
    );
  }
}
