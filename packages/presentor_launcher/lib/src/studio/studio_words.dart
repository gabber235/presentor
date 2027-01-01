part of "studio_controller.dart";

/// How Studio says what a studio file holds, on a card and in a message: a
/// sound, a stage and a setting by the name on screen, never by the id, the
/// hash or the key the file stores.
extension StudioWords on StudioController {
  /// The name of the sound of [hash], of the talk or of the library.
  String? nameOfSound(String hash) =>
      (_shown.sounds[hash] ?? _layer.library.sounds[hash])?.name;

  /// The name of the clip [id], from its sound: that of the row the file
  /// holds, or else of one of [rows].
  String nameOfClip(String id, {Iterable<Object?> rows = const []}) {
    final names = [
      for (final row in [
        _kept.under(StudioTable.clips, [id]).firstOrNull,
        ...rows,
      ])
        if (row case {"sound": final String hash}) ?nameOfSound(hash),
    ];
    if (names.firstOrNull case final name?) return name;
    return id.contains("/") || _starts.containsKey(id)
        ? studioName(id)
        : "a removed clip";
  }

  /// The name of the stage, beat, mark or clip that [key] of a placement is.
  String nameOfKey(String key) {
    if (key == StudioClip.fixed) return "Fixed time";
    const attached = "/clip/";
    return key.startsWith(attached)
        ? nameOfClip(key.substring(attached.length))
        : studioName(key);
  }

  /// What the inspector calls [item], such as `Stage "start"`, with what it is
  /// part of where another one is called the same. Null for what has no name
  /// there.
  String? nameOfItem(StudioItem? item) => switch (item) {
    SelectedStage(:final key) => _nameOfStage(key),
    SelectedBeat(:final key) => _nameOfBeat(key),
    SelectedClip(:final id) => _nameOfPlaced(id),
    _ => null,
  };

  String _nameOfStage(String key) {
    final name = studioName(key);
    final named = timeline.stages.where((one) => studioName(one.key) == name);
    final stage = named.firstWhereOrNull((one) => one.key == key);
    return stage == null || named.length == 1
        ? 'Stage "$name"'
        : 'Slide "${nameOfSlide(stage.slide)}", stage "$name"';
  }

  String _nameOfBeat(String key) {
    final name = studioName(key);
    final stages = {
      for (final stage in timeline.stages)
        for (final beat in stage.beats)
          if (studioName(beat.key) == name) beat.key: stage.key,
    };
    return switch (stages[key]) {
      final stage? when stages.length > 1 =>
        '${_nameOfStage(stage)}, beat "$name"',
      _ => 'Beat "$name"',
    };
  }

  String _nameOfPlaced(String id) {
    final placed = _placedOf(id);
    final name = audioTitle(placed?.sound.name ?? nameOfClip(id));
    final others = timeline.clips.where(
      (one) => one.clip.id != id && audioTitle(one.sound.name) == name,
    );
    return others.isEmpty || placed == null
        ? 'Clip "$name"'
        : 'Clip "$name" at ${studioTime(placed.start)}';
  }

  /// What the [column] of [row] of [table] holds.
  String sayCell(StudioTable table, String column, Map<String, Object?> row) {
    final field = table.column(column);
    final value = field?.kindIn(row)?.load(row[column]) ?? field?.fallback;
    return switch ((field, value)) {
      (_, null) => "Not set",
      (ClipField.sound, final String hash) => _saySound(hash),
      (ClipField.key || ClipField.until || NoteField.key, final String key) =>
        nameOfKey(key),
      (ClipField.track, final String track) => _sayTrack(track),
      (ClipField.fit, final String fit) => _sayFit(fit),
      (NoteField.clip, final String id) => nameOfClip(id),
      (NoteField.before, final String before) => _sayBefore(before),
      (NoteField.sounds, final String hashes) =>
        hashes.split(" ").map(_saySound).join(", "),
      (NoteField.state, final String state) =>
        state == NoteState.check.name ? "To check" : "Open",
      (_, final Duration time) => studioTime(time),
      (_, final double gain) => StudioValue.decibels.show(gain),
      (_, final bool on) => on ? "On" : "Off",
      (_, final value) => "$value",
    };
  }

  String _saySound(String hash) => nameOfSound(hash) ?? "a missing sound";

  static String _sayTrack(String track) =>
      switch (ClipTrack.values.asNameMap()[track]) {
        ClipTrack.voice => "Voice",
        ClipTrack.narration => "Narration",
        ClipTrack.sound => "Sound",
        ClipTrack.pick => "Pick",
        ClipTrack.music => "Music",
        null => track,
      };

  static String _sayFit(String fit) =>
      switch (ClipFit.values.asNameMap()[fit]) {
        ClipFit.whole => "Whole",
        ClipFit.cut => "Cut",
        ClipFit.stretch => "Stretch",
        null => fit,
      };

  String _sayBefore(String before) {
    if (before == StudioNote.nothing) return "No clip";
    final Object? row;
    try {
      row = jsonDecode(before);
    } on FormatException {
      return "A clip that cannot be read";
    }
    if (row is! Map<String, Object?>) return "A clip that cannot be read";
    const table = StudioTable.clips;
    return [
      switch (row[ClipField.sound.columnName]) {
        final String hash => _saySound(hash),
        _ => "the sound of the library",
      },
      for (final field in ClipField.values)
        if (field
            case != ClipField.id &&
                != ClipField.key &&
                != ClipField.track &&
                != ClipField.sound)
          if (sayCell(table, field.columnName, row) case final said
              when said != sayCell(table, field.columnName, const {}))
            "${table.wordFor(field.columnName)} $said",
    ].join(", ");
  }

  String _saySetting(List<Object?> key, Object? stored) {
    if (stored == null) return "talk default";
    final setting = StudioSetting.named("${key.last}");
    if (setting == StudioSetting.knob) {
      final name = "${key.first}";
      final value = setting!.value.load(stored);
      final knob = _knobs.firstWhereOrNull((knob) => knob.name == name);
      return knob == null || value == null || knob.problemOf(value) != null
          ? "${value ?? stored}"
          : knob.describe(value);
    }
    return switch (setting?.value.load(stored)) {
      final Duration time => studioTime(time),
      final double speed when setting == StudioSetting.speed => speedText(
        speed,
      ),
      final value => "${value ?? stored}",
    };
  }

  /// What Studio calls the [column] of the row [key] of [table], or the whole
  /// row, such as `Volume of bell`, and `volume of bell` [inSentence]. A clip
  /// is named from its sound, also in [rows] where the file has it no more.
  String nameOfRow(
    StudioTable table,
    List<Object?> key,
    String? column, {
    Iterable<Object?> rows = const [],
    bool inSentence = false,
  }) {
    final id = "${key.first}";
    if (table.name == StudioTable.settings.name) {
      if (key.lastOrNull == StudioSetting.knob.name) return _nameOfKnob(id);
      return _join(table, "${key.last}", studioName(id), inSentence);
    }
    final of = switch (table) {
      StudioTable.notes => "note $id",
      StudioTable.clips => nameOfClip(id, rows: rows),
      _ => studioName(id),
    };
    if (column != null) return _join(table, column, of, inSentence);
    return !inSentence && table.name == StudioTable.notes.name
        ? "Note $id"
        : of;
  }

  static String _join(
    StudioTable table,
    String column,
    String of,
    bool inSentence,
  ) {
    final label = table.wordFor(column);
    final word = inSentence ? label.toLowerCase() : label;
    return switch (table.column(column)) {
      ClipField.key || ClipField.until => "$of ${label.toLowerCase()}",
      NoteField.before || NoteField.sounds => "$word for $of",
      ClipField.muted => "${inSentence ? "mute" : "Mute"} $of",
      _ when column == StudioSetting.wait.name => "$word $of",
      _ => "$word of $of",
    };
  }

  String _nameOfKnob(String name) {
    final control = [
      ..._slideControls.flattened,
      ..._talkControls,
    ].firstWhereOrNull((one) => one.knobs.any((knob) => knob.name == name));
    if (control == null) return name;
    final knob = control.knobs.firstWhere((knob) => knob.name == name);
    return control == knob ? control.label : "${control.label}, ${knob.label}";
  }

  /// What [change] writes, said in a line for a toast, such as `hold of intro
  /// 00:02.290 → 00:03.790` or `volume of bell -3dB → -9dB` where it says what
  /// was held ([RowEdit.were]), or `hold of orbit` where it does not: what
  /// another process changed ([StudioLayerDiff.changeTo]), and what an undo
  /// skipped. A patch of some columns of a row says the first that differs.
  String describeChange(StudioChange change) {
    final lines = [for (final edit in change.edits) _describe(edit)];
    if (lines.isEmpty) return "nothing";
    final more = lines.length - 1;
    return "${lines.first}${more == 0 ? "" : " and $more more"}";
  }

  String _describe(RowEdit edit) {
    final RowEdit(:table, :key, :row, :were) = edit;
    final was = were?.row;
    if (table.name == StudioTable.conflicts.name) {
      return "the choice for ${_nameOfChoice(key, row ?? was)}";
    }
    if (table.name == StudioTable.settings.name) {
      if (!edit.isRow) return "every setting of ${studioName("${key.first}")}";
      final name = nameOfRow(table, key, null, inSentence: true);
      if (were == null) return name;
      final value = SettingField.value.columnName;
      return "$name ${_saySetting(key, was?[value])} → "
          "${_saySetting(key, row?[value])}";
    }
    final named = nameOfRow(
      table,
      key,
      null,
      rows: [was, row],
      inSentence: true,
    );
    if (were == null) return named;
    if (row == null) return was == null ? named : "$named removed";
    if (was == null) return edit.patch ? named : "$named added";
    for (final column in table.columns) {
      final name = column.columnName;
      if (column.isKey || !row.containsKey(name) || !was.containsKey(name)) {
        continue;
      }
      if (RowEdit.same({name: was[name]}, {name: row[name]})) continue;
      final said = nameOfRow(
        table,
        key,
        name,
        rows: [was, row],
        inSentence: true,
      );
      return "$said ${sayCell(table, name, was)} → ${sayCell(table, name, row)}";
    }
    return "$named changed";
  }

  String _nameOfChoice(List<Object?> key, Map<String, Object?>? row) {
    final names = StudioTable.conflicts.keys.map((column) => column.columnName);
    final conflict = StudioConflict.ofRow({
      ...Map.fromIterables(names, key),
      ...?row,
    });
    return describe(conflict).what;
  }
}

/// What Studio calls the columns of a studio file.
extension StudioTableWords on StudioTable {
  /// What Studio calls [column], or the setting of that name.
  String wordFor(String column) => switch (this.column(column)) {
    ClipField.key => "Plays at",
    ClipField.track => "Track",
    ClipField.sound => "Sound",
    ClipField.offset => "Offset",
    ClipField.gain => "Volume",
    ClipField.cutIn => "Cut start",
    ClipField.cutOut => "Cut end",
    ClipField.fadeIn => "Fade in",
    ClipField.fadeOut => "Fade out",
    ClipField.fit => "Fit",
    ClipField.length => "Length",
    ClipField.loop => "Loop",
    ClipField.until => "Plays until",
    ClipField.handover => "Fade over",
    ClipField.muted => "Muted",
    NoteField.key => "Position",
    NoteField.offset => "Offset",
    NoteField.length => "Length",
    NoteField.clip => "Clip",
    NoteField.text => "Text",
    NoteField.state => "State",
    NoteField.reply => "Answer",
    NoteField.before => "Original clip",
    NoteField.sounds => "Sounds offered",
    _ => switch (StudioSetting.named(column)) {
      StudioSetting.hold => "Hold",
      StudioSetting.speed => "Speed",
      StudioSetting.length => "Length",
      StudioSetting.wait => "Wait before",
      StudioSetting.at => "Moment",
      StudioSetting.knob || null => column,
    },
  };
}
