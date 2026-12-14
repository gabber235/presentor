import "dart:async";

import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";

/// What is selected on the studio's timeline.
sealed class StudioItem {
  const StudioItem();
}

/// The stage of [key] is selected.
final class SelectedStage extends StudioItem {
  /// Selects the stage of [key].
  const SelectedStage(this.key);

  /// The stage's key.
  final String key;

  @override
  bool operator ==(Object other) => other is SelectedStage && other.key == key;

  @override
  int get hashCode => key.hashCode;
}

/// The beat of [key] is selected.
final class SelectedBeat extends StudioItem {
  /// Selects the beat of [key].
  const SelectedBeat(this.key);

  /// The beat's key, with its rounds.
  final String key;

  @override
  bool operator ==(Object other) => other is SelectedBeat && other.key == key;

  @override
  int get hashCode => key.hashCode;
}

/// The clip of [id] is selected.
final class SelectedClip extends StudioItem {
  /// Selects the clip of [id].
  const SelectedClip(this.id);

  /// The clip's id.
  final String id;

  @override
  bool operator ==(Object other) => other is SelectedClip && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// The state of the launcher's studio for one talk: its timeline, built by
/// [StudioTimeline] from the same play the film films (paced as the deck's
/// [Autoplay] presses next, as a film does), the playhead and
/// what plays, what is selected, the edits that undo and redo, and what
/// another process changed last ([toast]).
///
/// Every edit writes the studio file through [StudioSession.file] at once;
/// the timeline follows the file, so a change by an agent's CLI command
/// shows within a frame, named in [toast].
class StudioController extends ChangeNotifier {
  /// The studio of [deck], the talk without its studio layer, with
  /// [session], its playhead at the press of [start].
  StudioController({
    required this.deck,
    required this.session,
    PresentationPosition start = PresentationPosition.start,
  }) : _layer = session.layer.value {
    _build();
    _playhead = timeline.stageOf(start.slide, start.stage)?.start ?? .zero;
    session.layer.addListener(_followFile);
  }

  /// The talk, without its studio layer.
  final Deck deck;

  /// The talk's studio file, audio and recorder.
  final StudioSession session;

  /// How long a toast stays.
  static const toastTime = Duration(seconds: 4);

  /// How far comma and period nudge a time.
  static const nudgeStep = Duration(milliseconds: 10);

  StudioLayer _layer;
  StudioLayer? _written;
  late Playthrough _play;
  late StudioTimeline _timeline;
  Duration _playhead = Duration.zero;
  bool _playing = false;
  bool _recording = false;
  StudioItem? _selected;
  String? _toast;
  String? _error;
  Timer? _toastTimer;
  final _undo = <(StudioChange, StudioChange)>[];
  final _redo = <(StudioChange, StudioChange)>[];

  /// The studio layer the timeline shows.
  StudioLayer get layer => _layer;

  /// The play of the talk with its studio layer, which the slide shows.
  Playthrough get play => _play;

  /// The timeline of the play.
  StudioTimeline get timeline => _timeline;

  /// Where the playhead is on the talk's clock.
  Duration get playhead => _playhead;

  /// Whether the studio plays from the playhead.
  bool get playing => _playing;

  /// Whether a voice take is being recorded.
  bool get recording => _recording;

  /// What is selected, or null.
  StudioItem? get selected => _selected;

  /// What another process changed last, for a few seconds, or null.
  String? get toast => _toast;

  /// Why the last edit could not be written, or null.
  String? get error => _error;

  /// Whether an edit can be undone.
  bool get canUndo => _undo.isNotEmpty;

  /// Whether an undone edit can be done again.
  bool get canRedo => _redo.isNotEmpty;

  /// The stage the playhead is in and how far into it.
  ({TimelineStage stage, Duration within})? get shown =>
      _timeline.at(_playhead);

  /// The selected stage, or null.
  TimelineStage? get selectedStage => switch (_selected) {
    SelectedStage(:final key) =>
      _timeline.stages.where((stage) => stage.key == key).firstOrNull,
    _ => null,
  };

  /// The selected beat, or null.
  TimelineBeat? get selectedBeat => switch (_selected) {
    SelectedBeat(:final key) =>
      _timeline.stages
          .expand((stage) => stage.beats)
          .where((beat) => beat.key == key)
          .firstOrNull,
    _ => null,
  };

  /// The selected clip, or null.
  StudioClip? get selectedClip => switch (_selected) {
    SelectedClip(:final id) =>
      _layer.clips.where((clip) => clip.id == id).firstOrNull,
    _ => null,
  };

  void _build() {
    _play = Playthrough(
      deck.slides,
      overrides: deck.withStudio(_layer).playedOverrides,
      pacing: (deck.autoplay ?? const Autoplay()).pacing,
    );
    _timeline = StudioTimeline.of(_play, studio: _layer);
  }

  void _followFile() {
    final next = session.layer.value;
    if (next == _layer) return;
    final own = next == _written;
    final said = own ? null : describeChange(_layer, next);
    _show(next);
    if (said != null) _say(said);
  }

  void _show(StudioLayer next) {
    _layer = next;
    _build();
    if (_playhead > _timeline.length) _playhead = _timeline.length;
    if (_playing) unawaited(_startAudio());
    notifyListeners();
  }

  void _say(String text) {
    _toast = text;
    _toastTimer?.cancel();
    _toastTimer = Timer(toastTime, () {
      _toast = null;
      notifyListeners();
    });
  }

  /// Moves the playhead to [time], the slide with it, and plays the sound
  /// under it for a moment when [sound] is set and the studio is not
  /// playing.
  void seek(Duration time, {bool sound = true}) {
    final length = _timeline.length;
    _playhead = time.isNegative
        ? Duration.zero
        : (time > length ? length : time);
    if (_playing) {
      unawaited(_startAudio());
    } else if (sound) {
      unawaited(session.audio.play(_timeline.clips.scrubAt(_playhead)));
    }
    notifyListeners();
  }

  /// Plays from the playhead, or stops playing.
  void togglePlay() {
    _playing = !_playing;
    unawaited(_playing ? _startAudio() : session.audio.stop());
    notifyListeners();
  }

  Future<void> _startAudio() =>
      session.audio.play(_timeline.clips.playsFrom(_playhead));

  /// Moves the playhead on by [elapsed] while playing, and stops at the
  /// end of the talk.
  void advance(Duration elapsed) {
    if (!_playing) return;
    _playhead += elapsed;
    if (_playhead >= _timeline.length) {
      _playhead = _timeline.length;
      _playing = false;
      unawaited(session.audio.stop());
    }
    notifyListeners();
  }

  /// Selects [item], or nothing.
  void select(StudioItem? item) {
    if (item == _selected) return;
    _selected = item;
    notifyListeners();
  }

  /// Sets the hold of the stage of [key] to [hold].
  void setHold(String key, Duration hold) => _cell(
    StudioSetting.hold.on(key),
    _rounded(hold < Duration.zero ? Duration.zero : hold),
  );

  /// Sets the length of the beat of [key], and of every round of its loop,
  /// to [length].
  void setLength(String key, Duration length) => _cell(
    StudioSetting.length.on(ScriptKey.withoutRounds(key)),
    _rounded(length < 1.ms ? 1.ms : length),
  );

  /// Puts back the value the code gives for [cell].
  void unset(StudioCell cell) => _cell(cell, null);

  /// Writes [clip] in place of the clip of its id.
  void setClip(StudioClip clip) {
    final before = _clip(clip.id);
    if (before == clip) return;
    _edit(
      StudioChange(clips: {clip.id: clip}),
      StudioChange(clips: {clip.id: before}),
    );
  }

  /// Moves the selected stage's end, beat's end or clip by [steps] times
  /// [nudgeStep].
  void nudge(int steps) {
    final by = nudgeStep * steps;
    if (selectedStage case final stage?) {
      return setHold(stage.key, (stage.hold ?? stage.length) + by);
    }
    if (selectedBeat case final beat?) {
      return setLength(beat.key, beat.length + by);
    }
    if (selectedClip case final clip?) {
      return setClip(clip.copyWith(offset: clip.offset + by));
    }
  }

  /// Undoes the last edit.
  void undo() {
    if (_undo.isEmpty) return;
    final edit = _undo.removeLast();
    if (_write(edit.$2)) _redo.add(edit);
  }

  /// Does the last undone edit again.
  void redo() {
    if (_redo.isEmpty) return;
    final edit = _redo.removeLast();
    if (_write(edit.$1)) _undo.add(edit);
  }

  /// The voice clip of the stage of [key], or null.
  StudioClip? voiceOf(String key) => _layer.clips
      .where((clip) => clip.track == ClipTrack.voice && clip.key == key)
      .firstOrNull;

  String? _take;

  /// Starts recording a voice take for the stage of [key]; false when the
  /// microphone may not be used. Stops playing first.
  Future<bool> startRecording(String key) async {
    if (_recording) return false;
    if (_playing) togglePlay();
    final path = session.file.takePath();
    if (!await session.recorder.start(path)) {
      _error =
          "The microphone may not be used; allow it in the system's "
          "privacy settings";
      notifyListeners();
      return false;
    }
    _take = key;
    _recording = true;
    _error = null;
    notifyListeners();
    return true;
  }

  /// Stops recording, adds the take as a sound by content and places it as
  /// the voice of the stage it was recorded for, in place of its voice;
  /// returns that clip, or null when nothing was recorded.
  Future<StudioClip?> stopRecording() async {
    if (!_recording) return null;
    _recording = false;
    final key = _take!;
    _take = null;
    final path = await session.recorder.stop();
    notifyListeners();
    if (path == null) return null;
    final StudioClip clip;
    try {
      final sound = session.file.measure(
        path,
        name: "${key.split("/").last} take",
      );
      clip = StudioClip(track: ClipTrack.voice, key: key, sound: sound);
    } on FormatException catch (error) {
      _error = "The take could not be read: ${error.message}";
      notifyListeners();
      return null;
    }
    final before = _clip(clip.id);
    _edit(
      StudioChange(clips: {clip.id: clip}, audio: {clip.sound.hash: path}),
      StudioChange(clips: {clip.id: before}),
    );
    return clip;
  }

  StudioClip? _clip(String id) =>
      _layer.clips.where((clip) => clip.id == id).firstOrNull;

  void _cell(StudioCell cell, Object? value) {
    final before = _layer.settings.cells[cell];
    if (before == value) return;
    _edit(
      StudioChange(cells: {cell: value}),
      StudioChange(cells: {cell: before}),
    );
  }

  void _edit(StudioChange change, StudioChange back) {
    if (!_write(change)) return;
    _undo.add((change, back));
    _redo.clear();
  }

  bool _write(StudioChange change) {
    try {
      final after = session.file.apply(change);
      _written = after;
      _error = null;
      _show(after);
      return true;
    } on Object catch (error) {
      _error = "$error";
      notifyListeners();
      return false;
    }
  }

  static Duration _rounded(Duration time) =>
      (time.inMicroseconds / 1000).round().ms;

  @override
  void dispose() {
    session.layer.removeListener(_followFile);
    _toastTimer?.cancel();
    unawaited(session.audio.stop());
    if (_recording) unawaited(session.recorder.stop());
    super.dispose();
  }
}

/// What changed from [before] to [after], said in a line for the toast,
/// such as `hold of Launch/intro 2.29s → 3.79s`, or null when nothing a
/// deck plays changed.
String? describeChange(StudioLayer before, StudioLayer after) {
  final lines = <String>[];
  final cells = {...before.settings.cells.keys, ...after.settings.cells.keys};
  for (final cell in cells) {
    final was = before.settings.cells[cell];
    final now = after.settings.cells[cell];
    if (was == now) continue;
    lines.add(
      "${cell.setting.name} of ${cell.key} ${_value(was)} → ${_value(now)}",
    );
  }
  final clipsBefore = {for (final clip in before.clips) clip.id: clip};
  final clipsAfter = {for (final clip in after.clips) clip.id: clip};
  for (final id in {...clipsBefore.keys, ...clipsAfter.keys}) {
    final was = clipsBefore[id];
    final now = clipsAfter[id];
    if (was == now) continue;
    lines.add(switch ((was, now)) {
      (null, final now?) => "${now.track.name} clip $id added",
      (final _?, null) => "clip $id removed",
      (final was?, final now?) => _clipChange(id, was, now),
      _ => "clip $id",
    });
  }
  if (lines.isEmpty) return null;
  final more = lines.length - 1;
  return "${lines.first}${more == 0 ? "" : " and $more more"}";
}

String _clipChange(String id, StudioClip was, StudioClip now) {
  if (was.gain != now.gain) return "gain of $id ${was.gain}dB → ${now.gain}dB";
  if (was.offset != now.offset) {
    return "offset of $id ${was.offset.inMilliseconds}ms → "
        "${now.offset.inMilliseconds}ms";
  }
  if (was.sound != now.sound) return "clip $id plays ${now.sound.name}";
  return "clip $id changed";
}

String _value(Object? value) => switch (value) {
  null => "code",
  final Duration time => "${(time.inMilliseconds / 1000).toStringAsFixed(2)}s",
  _ => "$value",
};
