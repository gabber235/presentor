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

/// The state of the launcher's studio for one talk: its timeline, the one
/// a film follows and `presentor studio show` prints
/// ([StudioTimeline.filmed]), the playhead and what plays, what is
/// selected, the edits that undo and redo, and what another process
/// changed last ([toast]).
///
/// Every edit writes the studio file through [StudioSession.file] at once,
/// as one change ([StudioChange]); the timeline follows the file, so a
/// change by an agent's CLI command shows within a frame, named in
/// [toast]. What the file gives arrives with the version it was read at
/// ([StudioSnapshot]): a read no newer than the studio's own last write,
/// such as the late echo of an edit while a nudge key repeats, is left
/// alone. Undo and redo write a cell or clip back only where the file
/// still holds what the edit wrote, and say what they skipped.
///
/// It owns its [session]: [end] closes the studio, keeping a take being
/// recorded, and only then disposes the session.
class StudioController extends ChangeNotifier {
  /// The studio of [deck], the talk without its studio layer, whose file
  /// gives [live] its layer, written with [session], its playhead at the
  /// press of [start].
  StudioController({
    required this.deck,
    required this.live,
    required this.session,
    PresentationPosition start = PresentationPosition.start,
  }) : _layer = live.value.layer,
       _version = live.value.version {
    _build();
    _playhead = timeline.stageOf(start.slide, start.stage)?.start ?? .zero;
    live.addListener(_followFile);
  }

  /// The talk, without its studio layer.
  final Deck deck;

  /// The talk's studio layer as its file holds it, live, with the version
  /// of the file it was read at.
  final ValueListenable<StudioSnapshot> live;

  /// The talk's studio file, audio and recorder, which the studio disposes
  /// once it ended ([end]).
  final StudioSession session;

  /// How long a toast stays.
  static final toastTime = 4.seconds;

  /// How far comma and period nudge a time.
  static final nudgeStep = 10.ms;

  StudioLayer _layer;
  StudioVersion? _version;
  bool _starting = false;
  bool _closed = false;
  bool _disposed = false;
  final _unplayable = <String>{};
  late Playthrough _play;
  late StudioTimeline _timeline;
  Duration _playhead = Duration.zero;
  bool _playing = false;
  bool _recording = false;
  StudioItem? _selected;
  String? _toast;
  String? _error;
  Timer? _toastTimer;
  final _undo = <StudioChange>[];
  final _redo = <StudioChange>[];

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
    _timeline = StudioTimeline.filmed(deck.withStudio(_layer));
    _play = _timeline.play;
  }

  void _followFile() {
    final next = live.value;
    final version = next.version;
    final newer = version == null
        ? _version == null
        : version.isAfter(_version);
    if (!newer) return;
    _version = version;
    final change = _layer.changeTo(next.layer);
    if (change.isEmpty) return;
    _show(next.layer);
    _say(describeChange(change));
  }

  void _show(StudioLayer next) {
    _layer = next;
    _build();
    if (_playhead > _timeline.length) _playhead = _timeline.length;
    if (_playing) unawaited(_startAudio());
    _notify();
  }

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  void _say(String text) {
    if (_disposed) return;
    _toast = text;
    _toastTimer?.cancel();
    _toastTimer = Timer(toastTime, () {
      _toast = null;
      _notify();
    });
  }

  /// Plays [mix], and says once which sound could not be loaded, until it
  /// plays again.
  Future<void> _sound(List<ClipMix> mix) async {
    final List<StudioSound> missing;
    try {
      missing = await session.audio.play(mix);
    } on Object catch (error) {
      _error = "The studio cannot play: $error";
      _notify();
      return;
    }
    final silent = {for (final sound in missing) sound.hash};
    _unplayable.removeWhere(
      (hash) =>
          !silent.contains(hash) &&
          mix.any((play) => play.placed.clip.sound.hash == hash),
    );
    final fresh = [
      for (final sound in missing)
        if (_unplayable.add(sound.hash)) sound,
    ];
    if (fresh.isEmpty) return;
    final names = fresh.map((sound) => sound.name).join(", ");
    _say(
      "Cannot play $names: ${fresh.first.file} is missing or not pulled; "
      "the other clips play",
    );
    _notify();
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
      unawaited(_sound(_timeline.clips.scrubAt(_playhead)));
    }
    notifyListeners();
  }

  /// Plays from the playhead, or stops playing.
  void togglePlay() {
    _playing = !_playing;
    unawaited(_playing ? _startAudio() : session.audio.stop());
    notifyListeners();
  }

  Future<void> _startAudio() => _sound(_timeline.clips.mixFrom(_playhead));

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
    _edit(StudioChange(clips: {clip.id: clip}));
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

  /// Undoes the last edit where the file still holds what it wrote, and
  /// says what another process changed since and so stays. An undo that
  /// cannot be written keeps its place, so the next one tries it again.
  void undo() {
    if (_undo.isEmpty) return;
    final applied = _write(_undo.last, doing: "Undo");
    if (applied == null) return;
    _undo.removeLast();
    if (!applied.undo.isEmpty) _redo.add(applied.undo);
  }

  /// Does the last undone edit again where the file still holds what the
  /// undo wrote. A redo that cannot be written keeps its place.
  void redo() {
    if (_redo.isEmpty) return;
    final applied = _write(_redo.last, doing: "Redo");
    if (applied == null) return;
    _redo.removeLast();
    if (!applied.undo.isEmpty) _undo.add(applied.undo);
  }

  /// The voice clip of the stage of [key], or null.
  StudioClip? voiceOf(String key) => _layer.clips
      .where((clip) => clip.track == ClipTrack.voice && clip.key == key)
      .firstOrNull;

  String? _take;
  String? _takePath;

  /// Starts recording a voice take for the stage of [key]; false when the
  /// microphone may not be used or does not start, which [error] says, and
  /// while a recording starts or runs. Stops playing first.
  Future<bool> startRecording(String key) async {
    if (_recording || _starting || _closed) return false;
    if (_playing) togglePlay();
    _starting = true;
    final path = session.file.takePath();
    final bool started;
    try {
      started = await session.recorder.start(path);
    } on Object catch (error) {
      _starting = false;
      session.file.discardTake(path);
      _error = "The microphone did not start: $error";
      _notify();
      return false;
    }
    _starting = false;
    if (_closed) {
      if (started) await session.recorder.stop();
      session.file.discardTake(path);
      return false;
    }
    if (!started) {
      session.file.discardTake(path);
      _error =
          "The microphone may not be used; allow it in the system's "
          "privacy settings";
      _notify();
      return false;
    }
    _take = key;
    _takePath = path;
    _recording = true;
    _error = null;
    _notify();
    return true;
  }

  /// Stops recording, adds the take as a sound by content and places it as
  /// the voice of the stage it was recorded for, in place of its voice;
  /// returns that clip, or null when nothing was recorded or it could not
  /// be written. A take that could not be written stays where it was
  /// recorded, in the talk's `build/studio_takes`, and [error] says where
  /// and how to add it.
  Future<StudioClip?> stopRecording() async {
    if (!_recording) return null;
    _recording = false;
    final key = _take!;
    final take = _takePath!;
    _take = null;
    _takePath = null;
    final String? path;
    try {
      path = await session.recorder.stop();
    } on Object catch (error) {
      session.file.discardTake(take);
      _error = "The take could not be stopped: $error";
      _notify();
      return null;
    }
    _notify();
    if (path == null) {
      session.file.discardTake(take);
      return null;
    }
    final StudioClip clip;
    try {
      final sound = session.file.measure(
        path,
        name: "${key.split("/").last} take",
      );
      clip = StudioClip(track: ClipTrack.voice, key: key, sound: sound);
    } on FormatException catch (error) {
      session.file.discardTake(path);
      _error = "The take could not be read: ${error.message}";
      _notify();
      return null;
    } on Object catch (error) {
      _keptTake(key, path, error);
      return null;
    }
    final applied = _edit(
      StudioChange(clips: {clip.id: clip}, audio: {clip.sound.hash: path}),
    );
    if (applied == null) {
      _keptTake(key, path, _error);
      return null;
    }
    session.file.discardTake(path);
    return clip;
  }

  /// Says that the take at [path] for the stage of [key] could not be
  /// written, for [why], and that it stays there to add by hand.
  void _keptTake(String key, String path, Object? why) {
    _error =
        "The take could not be written ($why). It is kept at $path; add "
        "it with presentor studio clip add <talk> $key $path";
    _notify();
  }

  /// Ends the studio: stops playing, keeps a take being recorded as the
  /// voice of its stage, and stops a recording that is still starting, so
  /// the microphone is off once it completes.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _playing = false;
    try {
      await session.audio.stop();
    } on Object catch (error) {
      debugPrint("studio: cannot stop playing: $error");
    }
    if (_recording) await stopRecording();
  }

  StudioClip? _clip(String id) =>
      _layer.clips.where((clip) => clip.id == id).firstOrNull;

  void _cell(StudioCell cell, Object? value) {
    final before = _layer.settings.cells[cell];
    if (before == value) return;
    _edit(StudioChange(cells: {cell: value}));
  }

  AppliedChange? _edit(StudioChange change) {
    final applied = _write(change);
    if (applied == null) return null;
    if (!applied.undo.isEmpty) _undo.add(applied.undo);
    _redo.clear();
    return applied;
  }

  AppliedChange? _write(StudioChange change, {String? doing}) {
    final AppliedChange applied;
    try {
      applied = session.file.apply(change);
    } on Object catch (error) {
      _error = "$error";
      _notify();
      return null;
    }
    _version = applied.version;
    _error = null;
    final outside = _layer.changeTo(applied.layer).outside(change);
    _show(applied.layer);
    if (!outside.isEmpty) _say(describeChange(outside));
    if (doing != null && !applied.skipped.isEmpty) {
      _say(
        "$doing skipped ${describeChange(applied.skipped)}: "
        "another process changed it since",
      );
      _notify();
    }
    return applied;
  }

  static Duration _rounded(Duration time) =>
      (time.inMicroseconds / 1000).round().ms;

  Future<void>? _ended;

  /// Ends the studio: [close]s it, keeping a take being recorded, lets go
  /// of the controller, and then disposes its [session], so the recorder
  /// is never let go of before the take is kept.
  Future<void> end() => _ended ??= _end();

  Future<void> _end() async {
    await close();
    dispose();
    await session.dispose();
  }

  /// Lets go of the studio and [end]s it: a studio disposed while it
  /// records keeps the take, and disposes its session after that.
  @override
  void dispose() {
    if (_disposed) return;
    live.removeListener(_followFile);
    _toastTimer?.cancel();
    _disposed = true;
    super.dispose();
    unawaited(end());
  }
}

/// What [change] writes, said in a line for a toast, such as
/// `hold of Launch/intro 2.29s → 3.79s` where it says what a cell or clip
/// was ([StudioChange.cellsWere], [StudioChange.clipsWere]), or
/// `hold of Launch/orbit` where it does not: what another process changed
/// ([StudioLayerDiff.changeTo]), and what an undo skipped.
String describeChange(StudioChange change) {
  final lines = [
    for (final MapEntry(key: cell, value: now) in change.cells.entries)
      if (change.cellsWere.containsKey(cell))
        "${cell.setting.name} of ${cell.key} "
            "${_value(change.cellsWere[cell])} → ${_value(now)}"
      else
        "${cell.setting.name} of ${cell.key}",
    for (final MapEntry(key: id, value: now) in change.clips.entries)
      if (!change.clipsWere.containsKey(id))
        "clip $id"
      else
        switch ((change.clipsWere[id], now)) {
          (null, final now?) => "${now.track.name} clip $id added",
          (final _?, null) => "clip $id removed",
          (final was?, final now?) => _clipChange(id, was, now),
          _ => "clip $id",
        },
  ];
  if (lines.isEmpty) return "nothing";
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
