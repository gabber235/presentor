part of "studio_controller.dart";

/// The edits of how long stages last and beats wait.
extension StudioTimingEdits on StudioController {
  /// Has the stage of [key] last [hold], playing its motion faster where
  /// that is shorter than it takes ([endEdit]).
  void setHold(String key, Duration hold) {
    look(null);
    final stage = timeline.stages.where((s) => s.key == key).firstOrNull;
    if (stage == null) return _cell(StudioSetting.hold.on(key), _hold(hold));
    previewAll(endEdit(stage, hold));
    commitPreview();
  }

  /// The edits that have [stage] last [length].
  ///
  /// Longer than its motion, it is held at rest. Shorter, the motion plays
  /// that much faster ([StudioSetting.speed]), so it still comes to rest
  /// before the next stage. A stage that was made faster and is not held
  /// slows down again before it is held.
  List<RowEdit> endEdit(TimelineStage stage, Duration length) {
    final hold = _hold(length);
    final edit = holdEdit(stage.key, hold);
    final eases = stage.speed > 1 && !_isHeld(stage);
    if (stage.rests == Duration.zero) return [edit];
    if (hold >= stage.rests && !eases) return [edit];
    final fits =
        stage.rests.inMicroseconds * stage.speed / max(1, hold.inMicroseconds);
    return [edit, ?_paceEdit(stage, eases ? max(1, fits) : fits)];
  }

  /// The edits that play the motion of [stage] at [speed] times as written.
  /// A stage that is not held past its motion keeps ending with it.
  List<RowEdit> stageSpeedEdit(TimelineStage stage, double speed) {
    final edit = _paceEdit(stage, speed);
    if (edit == null) return const [];
    final held = stage.hold != null && _isHeld(stage);
    if (held || stage.holdFrom != StudioSource.studio) return [edit];
    final to = speed.clamp(StudioValue.slowest, StudioValue.fastest);
    return [edit, holdEdit(stage.key, stage.rests * (stage.speed / to))];
  }

  /// Plays the motion of [stage] at [speed] times as written.
  void setStageSpeed(TimelineStage stage, double speed) {
    previewAll(stageSpeedEdit(stage, speed));
    commitPreview();
  }

  RowEdit? _paceEdit(TimelineStage stage, double speed) {
    final bounded = speed.clamp(StudioValue.slowest, StudioValue.fastest);
    final to = (bounded * 1000).round() / 1000;
    if (to == stage.speed) return null;
    return RowEdit.cell(StudioSetting.speed.on(stage.key), to == 1 ? null : to);
  }

  /// [time] of the talk within the beat of [key], at the pace its script is
  /// written in ([TimelineBeat.speed]).
  Duration _atScriptPace(String key, Duration time) {
    final beat = timeline.stages
        .expand((stage) => stage.beats)
        .where((beat) => beat.key == key)
        .firstOrNull;
    return beat == null || beat.speed == 1 ? time : time * beat.speed;
  }

  Duration _hold(Duration hold) =>
      StudioController._rounded(hold.isNegative ? Duration.zero : hold);

  /// The same hold for a drag preview and a saved edit.
  RowEdit holdEdit(String key, Duration hold) =>
      RowEdit.cell(StudioSetting.hold.on(key), _hold(hold));

  Duration _length(Duration length) =>
      StudioController._rounded(length < 1.ms ? 1.ms : length);

  Duration _wait(Duration wait) =>
      StudioController._rounded(wait.isNegative ? Duration.zero : wait);

  /// The edits that have [stage] last [length] and [next], the stage after
  /// it, make up for it, so everything after [next] stays where it is.
  ///
  /// [next] gives what it is held at rest first and then plays its motion
  /// faster, and is held longer where [stage] gets shorter, as [endEdit] has
  /// it. The border stops where either would have to play faster than a
  /// stage can.
  List<RowEdit> borderEdit(
    TimelineStage stage,
    TimelineStage next,
    Duration length,
  ) {
    final both = next.end - stage.start;
    final least = _shortestOf(stage);
    final most = both - _shortestOf(next);
    if (most < least) return const [];
    final bounded = length < least
        ? least
        : length > most
        ? most
        : length;
    final lasts = _hold(bounded).onFrame;
    return [...endEdit(stage, lasts), ...endEdit(next, both - lasts)];
  }

  static Duration _shortestOf(TimelineStage stage) =>
      stage.rests * (stage.speed / StudioValue.fastest) + 2.frames;

  static bool _isHeld(TimelineStage stage) =>
      stage.length - stage.rests > 2.frames;

  /// Sets the length of the beat of [key], and of every round of its loop.
  void setLength(String key, Duration length) => _cell(
    StudioSetting.length.on(ScriptKey.withoutRounds(key)),
    _length(_atScriptPace(key, length)),
  );

  /// The same length for a drag preview and a saved edit.
  RowEdit lengthEdit(String key, Duration length) => RowEdit.cell(
    StudioSetting.length.on(ScriptKey.withoutRounds(key)),
    _length(_atScriptPace(key, length)),
  );

  /// Sets how long the beat of [key] waits before it starts, in every round
  /// of its loop.
  void setWait(String key, Duration wait) => _cell(
    StudioSetting.wait.on(ScriptKey.withoutRounds(key)),
    _wait(_atScriptPace(key, wait)),
  );

  /// The same wait for a drag preview and a saved edit.
  RowEdit waitEdit(String key, Duration wait) => RowEdit.cell(
    StudioSetting.wait.on(ScriptKey.withoutRounds(key)),
    _wait(_atScriptPace(key, wait)),
  );
}
