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
    final eases = stage.speed > 1 && !StudioController._isHeld(stage);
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
    final held = stage.hold != null && StudioController._isHeld(stage);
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
}
