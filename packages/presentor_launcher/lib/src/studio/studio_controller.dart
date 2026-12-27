import "dart:async";
import "dart:collection";
import "dart:math";

import "package:flutter/foundation.dart";
import "package:flutter/scheduler.dart";
import "package:flutter/services.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/code_sound.dart";
import "package:presentor_launcher/src/studio/live_sound_output.dart";
import "package:presentor_launcher/src/studio/sound_search.dart";
import "package:presentor_launcher/src/studio/studio_audio_lane.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio/studio_time.dart";
import "package:presentor_launcher/src/studio/studio_voice_recorder.dart";
import "package:presentor_launcher/src/studio/take_controller.dart";
import "package:presentor_launcher/src/studio/take_preview_io.dart"
    if (dart.library.js_interop) "package:presentor_launcher/src/studio/take_preview_none.dart";
import "package:presentor_launcher/src/studio/talk_code.dart";

part "studio_editing.dart";
part "studio_notes.dart";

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

/// Several clips are selected, to move, note, mute or remove together.
final class SelectedClips extends StudioItem {
  /// Selects the clips of [rounds].
  const SelectedClips(this.rounds);

  /// The key each clip was chosen at, by its id, since a clip on a loop plays
  /// in every round.
  final Map<String, String> rounds;

  @override
  bool operator ==(Object other) =>
      other is SelectedClips && mapEquals(other.rounds, rounds);

  @override
  int get hashCode => Object.hashAllUnordered(rounds.keys);
}

/// A sound the code of the talk plays is selected.
final class SelectedCodeSound extends StudioItem {
  /// Selects the sound of [lane] that comes at [index].
  const SelectedCodeSound(this.lane, this.index);

  /// The lane that plays it.
  final SoundLane lane;

  /// Which of the sounds of its lane it is ([CodeSound.index]).
  final int index;

  @override
  bool operator ==(Object other) =>
      other is SelectedCodeSound && other.lane == lane && other.index == index;

  @override
  int get hashCode => Object.hash(lane, index);
}

/// The note of [id] is selected.
final class SelectedNote extends StudioItem {
  /// Selects the note of [id].
  const SelectedNote(this.id);

  /// The note's id.
  final String id;

  @override
  bool operator ==(Object other) => other is SelectedNote && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// The state of the launcher's studio for one talk: its timeline, the one
/// a film follows and `presentor studio show` prints
/// ([StudioTimeline.filmed]), the playhead and what plays, what is
/// selected, the edits that undo and redo, and what another process
/// changed last ([toast]).
///
/// Every edit is sent to the studio file through [StudioSession.file] at
/// once, as one change ([StudioChange]), and shows at once; the file's
/// owner writes it away from the UI thread. What happens to the file comes
/// back in one order ([StudioFile.events]): what another process wrote,
/// such as an agent's CLI command, shows within a frame, named in
/// [toast], and each own edit comes back with what it did, so an own edit
/// is never taken for an outside change. Undo and redo write a cell or
/// clip back only where the file still holds what the edit wrote, and say
/// what they skipped.
///
/// It owns its [session]: [end] closes the studio, keeping a take being
/// recorded and waiting for its edits to be written, and only then
/// disposes the session.
class StudioController extends ChangeNotifier {
  /// The studio of [deck], the talk without its studio layer, whose file
  /// holds [live] as it opens, written with [session], its playhead at the
  /// press of [start].
  StudioController({
    required this.deck,
    required this.session,
    PresentationPosition start = PresentationPosition.start,
  }) : _file = session.file.rows,
       _layer = session.file.rows.layer.withLibrary(session.file.library) {
    _build();
    _playhead = timeline.stageOf(start.slide, start.stage)?.start ?? .zero;
    _events = session.file.events.listen(_onFile);
  }

  /// The CLI talk identifier when running from source.
  String? get talkId => session.talkId;

  /// The talks folder containing this session.
  String? get workspacePath => session.workspacePath;

  /// The recorded performances of the talk, or null where none are kept.
  late final StudioTakes? takes = switch (session.takes) {
    null => null,
    final store => StudioTakes(
      deck: deck,
      store: store,
      audio: session.audio,
      timeline: () => _timeline,
      library: () => session.file.library,
      previews: (stored) => takePreviewRendererOf(
        store,
        stored,
        talkId: talkId,
        workspacePath: workspacePath,
      ),
    ),
  };

  /// The search over the talk's sounds and the library's.
  late final sounds = SoundSearch(this);

  /// Waits for the edits the film will read from disk, also those of a voice
  /// that is still being saved.
  Future<void> flush() async {
    if (recording || importing || previewing) {
      throw StateError("Finish the current edit before exporting.");
    }
    _finishPlay();
    final failures = _writeFailures;
    await _voice.idle;
    while (_pending.isNotEmpty) {
      await _pending.last.done.future;
    }
    if (failures != _writeFailures) {
      throw StateError(_saveError ?? "A Studio edit could not be saved.");
    }
  }

  /// The talk, without its studio layer.
  final Deck deck;

  /// The talk's studio file, audio and recorder, which the studio disposes
  /// once it ended ([end]).
  final StudioSession session;
  final _sourceRanges = <String, ({Duration start, Duration end})>{};
  final _peaks = <String, Future<List<double>?>>{};

  /// The waveform of the source recording, read once; one that cannot be read yet, such
  /// as audio not pulled, is read again on a later build, as playback
  /// loads it again, so it shows once its file is there.
  Future<List<double>?> waveformPeaks(PlacedClip placed) =>
      _peaks[placed.sound.hash] ??= session.audio
          .peaks(
            placed,
            (placed.sound.length.inMilliseconds ~/ 10).clamp(400, 120000),
          )
          .then((peaks) {
            if (peaks == null) _peaks.remove(placed.sound.hash);
            return peaks;
          });

  /// How long a toast stays.
  static final toastTime = 4.seconds;

  /// How far comma and period nudge a time.
  static final nudgeStep = 10.ms;

  StudioRows _file;
  late StudioRows _shown = _file;
  StudioRows? _notesRows;
  StudioTimeline? _notesTimeline;
  List<PlacedNote> _notes = const [];
  StudioSound? _audition;
  ({Duration start, Duration end, int turn})? _auditioned;
  String? _previewId;

  /// Whether a source or a clip is playing on its own.
  bool get listening => _audition != null;

  /// True for the clip whose headphone button started this preview.
  bool listeningTo(StudioClip clip) => _previewId == clip.id;
  Timer? _auditionTimer;

  void _clearAudition() {
    _auditionTimer?.cancel();
    _audition = null;
    _previewId = null;
  }

  Completer<void>? _importDone;
  String? _importStatus;
  String? _importFile;
  int _serial = 0;
  int _writeFailures = 0;
  String? _saveError;
  StudioLayer _layer;
  late final StreamSubscription<StudioFileEvent> _events;
  final _pending = Queue<_Pending>();
  late StudioFileBroken? _broken = session.file.broken;
  bool _repairing = false;
  bool _closed = false;

  /// Whether the studio is closed or closing, after which nothing may be
  /// asked of it.
  bool get closed => _closed;
  bool _disposed = false;
  final _unplayable = <String>{};

  /// The play the slide shows: the last one played to its end.
  late Playthrough _play = StudioTimeline.filmed(deck.withStudio(_layer)).play;

  /// The play of the times as they are now, while it is still being played.
  Playthrough? _ahead;
  int? _aheadFrame;
  late StudioTimeline _timeline;
  Duration _playhead = Duration.zero;
  bool _playing = false;
  int _playRequest = 0;
  bool _tries = false;
  String? _choosing;

  /// What is left of the talk around a sound that is tried, and where the playhead goes back
  /// to after it.
  ({Duration left, Duration back})? _try;
  bool _preparingAudio = false;

  /// Whether the transport is waiting for its current mix to start.
  bool get preparingAudio => _playing && _preparingAudio;
  ({Duration start, Duration end})? _range;
  bool _looping = false;
  StudioChange? _preview;

  final _mutedLanes = <StudioAudioLane>{};
  StudioAudioLane? _soloLane;

  /// A temporary solo overrides the monitor mix until released.
  StudioAudioLane? get soloLane => _soloLane;

  /// Whether this lane plays in the current Studio session.
  bool monitors(StudioAudioLane lane) =>
      _soloLane == null ? !_mutedLanes.contains(lane) : _soloLane == lane;

  /// The lanes currently heard, independent of the saved clip mutes.
  Set<StudioAudioLane> get monitorMix =>
      StudioAudioLane.values.where(monitors).toSet();

  /// Changes only what the presenter hears while editing.
  void toggleMonitor(StudioAudioLane lane, {bool solo = false}) {
    if (solo || lane == _soloLane) {
      _soloLane = _soloLane == lane ? null : lane;
    } else {
      if (_soloLane != null) {
        _mutedLanes
          ..clear()
          ..addAll(StudioAudioLane.values.where((item) => item != _soloLane));
        _soloLane = null;
      }
      if (!_mutedLanes.remove(lane)) _mutedLanes.add(lane);
    }
    _refreshMonitor();
  }

  /// Restores every lane without changing any clip.
  void resetMonitor() {
    _mutedLanes.clear();
    _soloLane = null;
    _refreshMonitor();
  }

  void _refreshMonitor() {
    if (playing && waveform == null) unawaited(_startAudio());
    _notify();
  }

  Iterable<PlacedClip> get _monitored => _timeline.clips.where(
    (p) =>
        monitors(StudioAudioLane.of(p.clip.track)) &&
        !(trying && p.kind != null && p.key == _choosing),
  );

  ({StudioTimeline timeline, Playthrough play, bool voices, TalkBeds beds})?
  _placedBeds;
  final _unfound = <String>{};

  /// The beds of the last play that was played to its end, placed again when
  /// the talk or what is heard of its voice changes, or while a file lacks.
  TalkBeds get _beds {
    final voices = monitors(StudioAudioLane.voice);
    if (_placedBeds
        case (:final timeline, :final play, voices: final heard, :final beds)
        when identical(timeline, _timeline) &&
            identical(play, _play) &&
            heard == voices &&
            beds.missing.isEmpty) {
      return beds;
    }
    final beds = TalkBeds(
      _play.laneMoments,
      SoundBook(_layer),
      playable: _canPlay,
      voices: voices ? _timeline.clips : const [],
    );
    _placedBeds = (
      timeline: _timeline,
      play: _play,
      voices: voices,
      beds: beds,
    );
    return beds;
  }

  bool _canPlay(BedSource source) => switch (session.audio) {
    final LiveSoundOutput output => output.has(source.placedAt(Duration.zero)),
    _ => true,
  };

  /// The sounds the code of the talk plays, by lane and in the order they
  /// come, such as its music and its ambience.
  List<CodeSound> get codeSounds {
    if (_placedCode case (
      :final timeline,
      :final play,
      :final sounds,
    ) when identical(timeline, _timeline) && identical(play, _play)) {
      return sounds;
    }
    final book = SoundBook(_layer);
    final sounds = _play.laneMoments.soundsUntil(
      _timeline.length,
      find: (bed, lane) => book.find(bed, playable: _canPlay, part: lane.part),
    );
    _placedCode = (timeline: _timeline, play: _play, sounds: sounds);
    return sounds;
  }

  ({StudioTimeline timeline, Playthrough play, List<CodeSound> sounds})?
  _placedCode;

  /// The selected sound of the talk's code, or null.
  CodeSound? get selectedCodeSound => switch (_selected) {
    SelectedCodeSound(:final lane, :final index) =>
      codeSounds
          .where((sound) => sound.lane == lane && sound.index == index)
          .firstOrNull,
    _ => null,
  };

  /// Opens the file of [line], or copies where it is when no app opens it.
  Future<void> openCode(CodeLine line) async {
    if (await session.code?.open(line) ?? false) return;
    await Clipboard.setData(ClipboardData(text: "$line"));
    _say("No app here opens that file. Copied $line");
    _notify();
  }

  Set<LiveSoundPart> get _monitoredParts => {
    if (monitors(StudioAudioLane.voice)) LiveSoundPart.voice,
    if (monitors(StudioAudioLane.sounds)) LiveSoundPart.effects,
    if (monitors(StudioAudioLane.music)) LiveSoundPart.music,
  };

  /// What is heard of the talk from [from] until [until] or its end: its
  /// clips, its beds and [tried], a sound that is tried with them.
  List<ClipMix> _mixFrom(Duration from, {Duration? until, PlacedClip? tried}) {
    final beds = _beds;
    return [
      ...[...beds.beside(_monitored), ?tried].mixFrom(from, until: until),
      ...beds.mixFrom(
        from,
        until: until ?? _timeline.length,
        parts: _monitoredParts,
      ),
    ];
  }

  List<ClipMix> _scrubAt(Duration at) {
    final beds = _beds;
    return [
      ...beds.beside(_monitored).scrubAt(at),
      for (final mix in beds.mixFrom(
        at,
        until: at + ClipMix.scrubLength,
        parts: _monitoredParts,
      ))
        if (mix.delay == Duration.zero) mix,
    ];
  }

  void _sayUnfound() {
    final names = {for (final track in _beds.missing) track.name};
    _unfound.retainAll(names);
    final fresh = names.where(_unfound.add).toList();
    if (fresh.isEmpty) return;
    _say(
      "Cannot play ${fresh.join(", ")}. The talk or its sound library needs "
      "one sound called so, with its file.",
    );
  }

  /// The selected interval on the talk clock, with an exclusive end.
  ({Duration start, Duration end})? get range => _range;

  /// Whether playback wraps at the selected end.
  bool get looping => _looping;

  /// Marks the part of the talk between [a] and [b], in either order. The
  /// playhead stays where it is. With [glances] the slide shows [b], the side
  /// a drag moves, until [endGlance].
  void selectRange(Duration a, Duration b, {bool glances = false}) {
    if (trying) endTry();
    if (_playing) togglePlay();
    final start = _bounded(a < b ? a : b);
    final end = _bounded(a < b ? b : a);
    _looping = false;
    _range = end - start >= 1.frames ? (start: start, end: end) : null;
    _rangeIsNew = _range != null;
    if (glances) _glance = _bounded(b);
    notifyListeners();
  }

  /// Where the slide looks while a side of the range is dragged, or null
  /// where it shows the playhead.
  Duration? _glance;

  /// Whether the range was marked after the playhead last moved.
  bool _rangeIsNew = false;

  /// Has the slide show the playhead again.
  void endGlance() {
    if (_glance == null) return;
    _glance = null;
    notifyListeners();
  }

  /// Sets a boundary at the playhead without interrupting playback.
  void markRange({required bool start}) {
    if (waveform != null || recording) return;
    final at = _bounded(playhead);
    final frame = 1.frames;
    final old = _range;
    final left = start
        ? at
        : old != null && at - old.start >= frame
        ? old.start
        : Duration.zero;
    final right = !start
        ? at
        : old != null && old.end - at >= frame
        ? old.end
        : timeline.length;
    if (right - left < frame) return;
    _range = (start: left, end: right);
    turnToRange();
    final loop = _looping;
    _looping = false;
    if (loop && playing) unawaited(_startAudio());
    _notify();
  }

  /// Lets go of the selected sounds when none of them plays in the marked
  /// range: the presenter is with the range now.
  void turnToRange() {
    final sounds = placements;
    final range = _range;
    if (sounds.isEmpty || range == null || sounds.any(range.holds)) return;
    select(null);
  }

  /// Restores the selection and transport after an abandoned ruler drag.
  void restoreRange(
    ({Duration start, Duration end})? range,
    Duration time, {
    required bool loop,
    required bool play,
  }) {
    _glance = null;
    _range = range;
    _playhead = _bounded(time);
    _looping = loop && range != null;
    _playing = play;
    if (play) unawaited(_startAudio());
    _notify();
  }

  /// Releases the range without interrupting playback.
  void clearRange() {
    _range = null;
    _looping = false;
    if (_playing) unawaited(_startAudio());
    notifyListeners();
  }

  /// Starts a loop at its left edge or lets the current pass play on.
  void toggleLoop() {
    final range = _range;
    if (range == null) return;
    _looping = !_looping;
    if (_looping) {
      _playhead = range.start;
      _playing = true;
    }
    if (_playing) unawaited(_startAudio());
    notifyListeners();
  }

  /// Pauses and moves by whole frames on the animation clock.
  void stepFrame(int count) {
    if (_playing) togglePlay();
    seek((_playhead.inFrames + count).frames, sound: false);
  }

  /// Jumps to the adjacent stage, keeping one clock across slides.
  void jumpStage({required bool forward}) {
    final stages = timeline.stages;
    final currentStart = shown?.stage.start ?? _playhead;
    final target = forward
        ? stages.where((s) => s.start > _playhead).firstOrNull?.start ??
              timeline.length
        : stages.where((s) => s.start < currentStart).lastOrNull?.start ??
              Duration.zero;
    seek(target, sound: false);
  }

  Duration _bounded(Duration time) => time.isNegative
      ? Duration.zero
      : time > timeline.length
      ? timeline.length
      : time;

  /// Whether a drag is being previewed before its write.
  bool get previewing => _preview != null;

  /// Restores an in progress gesture without committing on pointer release.
  VoidCallback? cancelGesture;

  /// Shows the latest drag against the file and pending writes without saving.
  void preview(RowEdit? edit) => previewAll([?edit]);

  /// Shows the latest drag that makes several [edits] at once, or none of
  /// them once it is back where it started, as [preview] does.
  void previewAll(List<RowEdit> edits) {
    if (_disposed || (edits.isEmpty && _preview == null)) return;
    if (_playing) togglePlay();
    _preview = edits.isEmpty
        ? null
        : StudioChange([
            for (final edit in edits) ..._withFollowers(edit).edits,
          ]);
    _show();
  }

  StudioChange _withFollowers(RowEdit edit) {
    final row = edit.row;
    if (edit.table != StudioTable.clips ||
        !edit.patch ||
        row == null ||
        row.containsKey(ClipField.track.columnName) ||
        !row.containsKey(ClipField.cutIn.columnName) ||
        !row.containsKey(ClipField.offset.columnName)) {
      return StudioChange([edit]);
    }
    final clips = _pending.fold(_file, _written).layer.clips;
    final original = clips
        .where((clip) => clip.id == edit.key.single)
        .firstOrNull;
    if (original == null) return StudioChange([edit]);
    final delta =
        (row[ClipField.offset.columnName]! as int).ms - original.offset;
    return StudioChange([
      edit,
      for (final child in clips)
        if (child.parentId == original.id)
          RowEdit.clipFields(child.copyWith(offset: child.offset - delta), {
            ClipField.offset,
          }),
    ]);
  }

  /// Saves only the last position as one undoable edit.
  void commitPreview() {
    final change = _preview;
    if (change == null) return;
    _preview = null;
    unawaited(_edit(change));
  }

  /// Only the offset changes, including when a pick needs its first row.
  RowEdit movedClip(StudioClip clip, Duration offset) =>
      _fieldEdit(clip.copyWith(offset: _rounded(offset)), ClipField.offset);

  /// The edits that move [clips] by [by] and keep the time between them. None
  /// goes before the start of the talk, and one that follows another of them
  /// moves along with that one.
  List<RowEdit> movedTogether(List<PlacedClip> clips, Duration by) {
    if (clips.isEmpty) return const [];
    final moved = {for (final p in clips) p.clip.id: p.clip};
    final rows = {for (final clip in _layer.clips) clip.id: clip};
    bool follows(StudioClip clip) {
      final passed = {clip.id};
      var parent = clip.parentId;
      while (parent != null && passed.add(parent)) {
        if (moved.containsKey(parent)) return true;
        parent = rows[parent]?.parentId;
      }
      return false;
    }

    final first = clips
        .map((p) => p.lands)
        .reduce((first, lands) => lands < first ? lands : first);
    final bounded = (first + by).isNegative ? -first : by;
    return [
      for (final clip in moved.values)
        if (!follows(clip)) movedClip(clip, clip.offset + bounded),
    ];
  }

  /// Mutes the selected clips, or lets them be heard again.
  void mutePlacements({required bool muted}) {
    final edits = [
      for (final clip in {for (final p in placements) p.clip.id: p.clip}.values)
        if (clip.muted != muted)
          _fieldEdit(clip.copyWith(muted: muted), ClipField.muted),
    ];
    if (edits.isEmpty) return;
    unawaited(_edit(StudioChange(edits)));
  }

  /// Only the fade at [edge], [ClipField.fadeIn] or [ClipField.fadeOut],
  /// changes, to [length] or what the other fade leaves of the clip.
  RowEdit fadeEdit(PlacedClip placed, ClipField edge, Duration length) {
    final other = edge == ClipField.fadeIn ? placed.fadeOut : placed.fadeIn;
    final room = placed.played - other;
    final fits = length.isNegative
        ? Duration.zero
        : length > room
        ? room
        : length;
    return _fieldEdit(placed.clip.withValues({edge: _rounded(fits)}), edge);
  }

  RowEdit _fieldEdit(StudioClip clip, ClipField field) =>
      _fieldsEdit(clip, {field});

  RowEdit _fieldsEdit(StudioClip clip, Set<ClipField> fields) =>
      _pending.fold(_file, _written).layer.clips.any((row) => row.id == clip.id)
      ? RowEdit.clipFields(clip, fields)
      : RowEdit.clip(clip.id, clip);

  bool _snapping = true;
  Duration? _returnTime;
  String? _occurrence;

  /// Whether a drag can catch nearby cues and audio edges.
  bool get snapping => _snapping;

  /// Toggles magnetic placement for this session.
  void toggleSnap() {
    _snapping = !_snapping;
    notifyListeners();
  }

  /// The instance being edited, including a particular round of a loop.
  PlacedClip? get placement {
    if (_selected case SelectedClip(:final id)) {
      final matches = timeline.clips.where((p) => p.clip.id == id);
      return matches.where((p) => p.key == _occurrence).firstOrNull ??
          matches.firstOrNull;
    }
    return null;
  }

  /// Selects the visible occurrence before a move or a source edit.
  void selectPlacement(PlacedClip placed) {
    _occurrence = placed.key;
    _selected = SelectedClip(placed.clip.id);
    notifyListeners();
  }

  /// Every selected clip, in the order they play: one, several or none.
  List<PlacedClip> get placements => switch (_selected) {
    SelectedClip() => [?placement],
    SelectedClips(:final rounds) => [
      for (final p in timeline.clips)
        if (rounds[p.clip.id] == p.key) p,
    ]..sort((a, b) => a.start.compareTo(b.start)),
    _ => const [],
  };

  /// Whether [item] is selected, on its own or with others.
  bool isSelected(StudioItem item) => switch ((_selected, item)) {
    (SelectedClips(:final rounds), SelectedClip(:final id)) =>
      rounds.containsKey(id),
    (final selected, _) => selected == item,
  };

  /// Selects [placed] along with the clips that are, or lets go of it.
  void togglePlacement(PlacedClip placed) {
    final others = placements.where((p) => p.clip.id != placed.clip.id);
    selectPlacements([
      ...others,
      if (!isSelected(SelectedClip(placed.clip.id))) placed,
    ]);
  }

  /// Selects all of [clips], or nothing where there are none.
  void selectPlacements(Iterable<PlacedClip> clips) {
    final rounds = {for (final p in clips) p.clip.id: p.key};
    if (rounds.length > 1) return select(SelectedClips(rounds));
    final only = clips.firstOrNull;
    only == null ? select(null) : selectPlacement(only);
  }

  /// Selects every clip that starts in the marked range, or all of them
  /// without one.
  void selectEveryClip() {
    if (waveform != null) return;
    final range = _range;
    selectPlacements(
      timeline.clips.where(
        (p) => range == null || p.start >= range.start && p.start < range.end,
      ),
    );
  }

  /// The clip filling the timeline panel.
  PlacedClip? get waveform => _returnTime == null ? null : placement;

  /// Edits the source in place without moving the talk viewport.
  void openWaveform({Duration? at}) {
    final p = placement;
    if (p == null || _returnTime != null) return;
    if (_playing) togglePlay();
    _returnTime = _playhead;
    _playhead = at == null || at < p.start || at > p.end ? p.start : at;
    notifyListeners();
  }

  /// Restores the talk position without discarding edits.
  void closeWaveform() {
    if (_returnTime case final saved?) {
      if (_playing) togglePlay();
      _returnTime = null;
      _playhead = _bounded(saved);
      notifyListeners();
    }
  }

  PlacedClip _solo(PlacedClip p) =>
      p.clip.muted ? p.withClip(p.clip.copyWith(muted: false)) : p;

  /// Previews the selected clip at the playhead or, outside it, at its start.
  void listen() {
    final p = placement;
    if (p == null || recording) return;
    if (listeningTo(p.clip)) {
      stopPreview();
      return;
    }
    if (_playing) togglePlay();
    final at = playhead >= p.start && playhead < p.end ? playhead : p.start;
    unawaited(
      _sound(
        [_solo(p)].mixFrom(at, until: p.end),
        preview: p.sound,
        previewId: p.clip.id,
      ),
    );
  }

  /// Stops a solo preview without starting timeline playback.
  void stopPreview() {
    if (trying) return endTry();
    if (!listening) return;
    unawaited(_stopAudio());
    _notify();
  }

  List<StudioTarget>? _targets;
  String? _targetsFor;

  /// Destinations shared by the inspector and drag feedback for one selection.
  List<StudioTarget> targets(StudioClip clip) {
    if (_targetsFor != clip.id) {
      _targetsFor = clip.id;
      _targets = null;
    }
    return _targets ??= List.unmodifiable(_destinations(clip));
  }

  Iterable<StudioTarget> _destinations(StudioClip clip) sync* {
    yield const StudioTarget(StudioClip.fixed, Duration.zero, "Fixed time");
    for (final stage in timeline.stages) {
      if (stage.key.isNotEmpty) {
        yield StudioTarget(
          stage.key,
          stage.start,
          "Stage · ${studioName(stage.key)}",
          stage: true,
          end: stage.end,
        );
      }
      for (final beat in stage.beats) {
        final name = studioName(beat.key);
        yield StudioTarget(beat.key, beat.start, "Beat · $name", end: beat.end);
        for (final mark in beat.marks) {
          yield StudioTarget(
            mark.key,
            beat.start + mark.at,
            "$name · ${mark.key.split("@").last}",
          );
        }
        yield StudioTarget(ScriptKey.end(beat.key), beat.end, "$name · end");
      }
    }
    final rows = {for (final row in layer.clips) row.id: row}..remove(clip.id);
    for (final p in timeline.clips) {
      if (p.kind != null ||
          p.clip.id == clip.id ||
          p.clip.rootIn(rows) == null) {
        continue;
      }
      yield StudioTarget(
        StudioClip.attachedTo(p.clip.id),
        p.start,
        "${p.sound.name} · ${studioTime(p.start)}",
        end: p.end,
        audio: p.clip.track,
        occurrence: p.key,
      );
    }
  }

  /// Changes the timing reference, preserving the audible position.
  void attach(StudioTarget target) {
    final p = placement;
    if (p == null || p.clip.track.onePerKey) return;
    _occurrence = target.occurrence ?? target.key;
    setClip(
      p.clip.copyWith(key: target.key, offset: _rounded(p.start - target.at)),
    );
  }

  /// Preserves the audible position when changing the source start. A
  /// timeline at zero has no earlier space for previously trimmed samples.
  StudioClip trimmedStart(PlacedClip placed, StudioClip updated) {
    final clip = placed.clip;
    final from = clip.fromIn(placed.sound);
    final delta = updated.fromIn(placed.sound) - from;
    final earliest = placed.start.isNegative ? Duration.zero : -placed.start;
    if (delta < earliest) {
      final room = (earliest.inMicroseconds ~/ 1000).ms;
      if (room == Duration.zero) return clip;
      final cut = updated.copyWith(cutIn: () => from + room);
      return cut.copyWith(offset: clip.offset + room + _led(placed, cut));
    }
    return updated.copyWith(
      offset: clip.offset + delta + _led(placed, updated),
    );
  }

  /// How much later [updated] has to land than the clip of [placed] to start
  /// where it does: a pick that is cut elsewhere has another lead.
  Duration _led(PlacedClip placed, StudioClip updated) {
    final landing = placed.kind?.landing;
    if (landing == null) return Duration.zero;
    final sound = placed.sound;
    return updated.leadIn(sound, landing) - placed.clip.leadIn(sound, landing);
  }

  /// The edit that brings the side of [p] at [edge], [ClipField.cutIn] or
  /// [ClipField.cutOut], to the moment [to] of the talk, with the other side
  /// where it is. It cuts the sound there, or plays it slower or faster
  /// where the clip is stretched ([ClipFit.stretch]).
  ///
  /// A cut is made in one wave, so a pick left to the library stays with the
  /// sound it plays now. A side dragged by hand no longer follows the beat,
  /// and keeps the short fade it had there.
  RowEdit trimEdit(PlacedClip p, Duration to, ClipField edge) {
    if (p.fit == ClipFit.stretch) return _stretchEdit(p, to, edge);
    if (p.kind == null) {
      return sourceEdit(
        p,
        to - (edge == ClipField.cutIn ? p.start : p.start + p.played),
        edge,
      );
    }
    final clip = _held(p);
    final from = clip.fromIn(p.sound);
    if (edge == ClipField.cutIn) {
      final last = from + _inSource(p, p.played) - _shortest;
      final cut = from + _inSource(p, to - p.start);
      final at = cut.isNegative
          ? Duration.zero
          : cut > last
          ? last
          : cut;
      return _fieldsEdit(
        trimmedStart(p, clip.copyWith(cutIn: () => _rounded(at))),
        {ClipField.cutIn, ClipField.offset, ClipField.sound},
      );
    }
    final cut = from + _inSource(p, to - p.start);
    final at = cut < from + _shortest
        ? from + _shortest
        : cut > p.sound.length
        ? p.sound.length
        : cut;
    final trimmed = clip.copyWith(
      cutOut: () => _rounded(at),
      fit: () => null,
      fadeOut: _rounded(p.fadeOut),
    );
    final led = _led(p, trimmed);
    return _fieldsEdit(trimmed.copyWith(offset: clip.offset + led), {
      ClipField.cutOut,
      ClipField.fit,
      ClipField.fadeOut,
      ClipField.sound,
      if (led != Duration.zero) ClipField.offset,
    });
  }

  /// The shortest an automatic sound is trimmed to.
  static final _shortest = 20.ms;

  static Duration _inSource(PlacedClip p, Duration time) =>
      (time.inMicroseconds * p.speed).round().microseconds;

  /// The clip of [p] with its sound its own, also when the library picked it.
  StudioClip _held(PlacedClip p) => p.clip.sound is AutoSound
      ? p.clip.copyWith(sound: PinnedSound(p.sound.hash))
      : p.clip;

  RowEdit _stretchEdit(PlacedClip p, Duration to, ClipField edge) {
    final clip = _held(p);
    final window = clip.toIn(p.sound) - clip.fromIn(p.sound);
    final lead = _inSource(p, p.lead);
    Duration bounded(Duration length) {
      final (:slowest, :fastest) = PlacedClip.stretches;
      final least = window * (1 / fastest);
      final most = window * (1 / slowest);
      return _rounded(
        length < least
            ? least
            : length > most
            ? most
            : length,
      );
    }

    if (edge == ClipField.cutOut) {
      final heard = window - lead;
      final length = heard > Duration.zero && to > p.lands
          ? window * ((to - p.lands).inMicroseconds / heard.inMicroseconds)
          : _shortest;
      return _fieldsEdit(clip.copyWith(length: () => bounded(length)), {
        ClipField.length,
        ClipField.sound,
      });
    }
    final end = p.start + p.played;
    final length = bounded(end - to);
    final share = length.inMicroseconds / max(1, window.inMicroseconds);
    return _fieldsEdit(
      clip.copyWith(
        length: () => length,
        offset: _rounded(end - length + lead * share - p.at),
      ),
      {ClipField.length, ClipField.offset, ClipField.sound},
    );
  }

  /// Fits [p] to the beat it plays with as [fit] says, undoing a cut or a
  /// length made by hand: cut off or stretched to end with it, or whole. It
  /// starts where it did, also where a cut had left out its hit. A
  /// sound that plays with no beat is stretched from the length it has.
  void setFit(PlacedClip p, ClipFit fit) {
    final byItself = p.kind?.ending == SoundEnding.beat
        ? ClipFit.cut
        : ClipFit.whole;
    final stretches = fit == ClipFit.stretch;
    final clip = (stretches ? _held(p) : p.clip).copyWith(
      fit: () => fit == byItself ? null : fit,
      length: () => stretches && p.beatEnd == null ? _rounded(p.played) : null,
      cutOut: stretches ? null : () => null,
    );
    setClip(clip.copyWith(offset: clip.offset + _led(p, clip)));
  }

  /// Sets how long [p] plays from its start to [length], by a cut or a
  /// stretch as it is fitted now.
  void setPlayed(PlacedClip p, Duration length) {
    preview(trimEdit(p, p.start + length, ClipField.cutOut));
    commitPreview();
  }

  /// The edit that moves the part of its sound [p] plays by [delta]: its
  /// side at [edge], or both sides together without one.
  ///
  /// A clip placed by hand keeps the samples that remain in sync. An
  /// automatic or stretched sound keeps its moment instead, so the part that
  /// is chosen plays there ([_partEdit]).
  RowEdit sourceEdit(PlacedClip p, Duration delta, ClipField? edge) {
    final clip = p.clip;
    final (start: a, end: b) = p.part;
    final limit = p.sound.length;
    final least = p.kind == null ? 1.ms : _shortest;
    final minLength = b - a < least ? b - a : least;
    Duration bound(Duration low, Duration high) {
      final d = _rounded(delta);
      return d < low
          ? low
          : d > high
          ? high
          : d;
    }

    final d = switch (edge) {
      ClipField.cutIn => bound(-a, b - a - minLength),
      ClipField.cutOut => bound(a + minLength - b, limit - b),
      _ => bound(-a, limit - b),
    };
    final from = edge == ClipField.cutOut ? a : a + d;
    final to = edge == ClipField.cutIn ? b : b + d;
    if (p.kind != null || p.fit == ClipFit.stretch) {
      return _partEdit(p, from, to);
    }
    if (edge == ClipField.cutIn) {
      return RowEdit.clipFields(
        trimmedStart(p, clip.copyWith(cutIn: () => from)),
        {ClipField.cutIn, ClipField.offset},
      );
    }
    if (edge == ClipField.cutOut) {
      final cut = clip.copyWith(cutOut: () => to);
      if (!p.isCut) return RowEdit.clipFields(cut, {ClipField.cutOut});
      return RowEdit.clipFields(
        cut.copyWith(fit: () => null, fadeOut: _rounded(p.fadeOut)),
        {ClipField.cutOut, ClipField.fit, ClipField.fadeOut},
      );
    }
    return RowEdit.clipFields(
      clip.copyWith(cutIn: () => from, cutOut: () => to),
      {ClipField.cutIn, ClipField.cutOut},
    );
  }

  /// Has [p] play its sound [from] one moment of it [to] another and nothing
  /// else of it, so its beat no longer cuts it, though a stretch still fits
  /// it, and a speed of its own ([speedEdit]) stays. It holds on to the sound
  /// the part was chosen in.
  RowEdit _partEdit(PlacedClip p, Duration from, Duration to) {
    final clip = _held(p).copyWith(cutIn: () => from, cutOut: () => to);
    final fields = {
      ClipField.cutIn,
      ClipField.cutOut,
      if (p.kind != null) ClipField.sound,
    };
    if (p.fit == ClipFit.stretch) {
      if (clip.length == null) return _fieldsEdit(clip, fields);
      return _fieldsEdit(
        clip.copyWith(length: () => _lasting(to - from, p.speed)),
        {...fields, ClipField.length},
      );
    }
    return _fieldsEdit(
      clip.copyWith(
        fit: () => null,
        fadeOut: p.isCut ? _rounded(p.fadeOut) : null,
      ),
      {...fields, ClipField.fit, if (p.isCut) ClipField.fadeOut},
    );
  }

  static Duration _lasting(Duration source, double speed) {
    final length = _rounded(source * (1 / speed));
    return length < 1.ms ? 1.ms : length;
  }

  /// The edit that plays the part of its sound [p] plays now at [speed] times
  /// as recorded, at its own pitch and still on its moment, or null when it
  /// plays at that speed already. The speed is held to
  /// [PlacedClip.stretches]; at 1 the sound plays as recorded.
  ///
  /// A sound its beat cuts off keeps the part that is heard, so it ends
  /// sooner or later than the beat, and the short fade it had there is played
  /// at that speed too.
  RowEdit? speedEdit(PlacedClip p, double speed) {
    final (:slowest, :fastest) = PlacedClip.stretches;
    final to = speed.clamp(slowest, fastest);
    if ((to - p.stretch).abs() < .0005) return null;
    final (:start, :end) = p.part;
    final held = _held(p);
    final part = p.isCut
        ? held.copyWith(
            cutIn: () => start,
            cutOut: () => _rounded(end),
            fadeOut: p.clip.fadeOut == Duration.zero
                ? _lasting(p.fadeOut, to / p.stretch)
                : null,
          )
        : held;
    final window = part.toIn(p.sound) - part.fromIn(p.sound);
    final recorded = to == 1;
    final wouldBeCut =
        p.kind?.ending == SoundEnding.beat && part.cutOut == null;
    final clip = part.copyWith(
      fit: () => !recorded
          ? ClipFit.stretch
          : wouldBeCut
          ? ClipFit.whole
          : null,
      length: () =>
          recorded ? null : _lasting(window, to * p.speed / p.stretch),
    );
    final led = _led(p, clip);
    return _fieldsEdit(clip.copyWith(offset: clip.offset + led), {
      ClipField.fit,
      ClipField.length,
      if (p.kind != null) ClipField.sound,
      if (p.isCut) ...{ClipField.cutIn, ClipField.cutOut, ClipField.fadeOut},
      if (led != Duration.zero) ClipField.offset,
    });
  }

  /// Plays [p] at [speed] times as recorded ([speedEdit]).
  void setSpeed(PlacedClip p, double speed) {
    preview(speedEdit(p, speed));
    commitPreview();
  }

  /// Moves the side of the part [p] plays at [edge] to [to] in its sound.
  void setPart(PlacedClip p, ClipField edge, Duration to) {
    final (:start, :end) = p.part;
    final was = edge == ClipField.cutIn ? start : end;
    preview(sourceEdit(p, to - was, edge));
    commitPreview();
  }

  StudioItem? _selected;
  String? _toast;
  String? _error;
  Timer? _toastTimer;
  final _undo = <StudioChange>[];
  final _redo = <StudioChange>[];

  /// The studio layer the timeline shows: what the file holds with the
  /// edits sent and not yet written.
  StudioLayer get layer => _layer;

  /// How long of a frame to spend at most on playing the talk again after a
  /// change of its times, so a drag keeps up with the pointer.
  static final slice = 4.ms;

  /// How long of a frame to spend at most on playing the slide shown to
  /// another moment. It is less than [slice], since it comes on top of
  /// drawing the timeline while a stage is dragged.
  static final pictureSlice = 1.ms;

  /// The play of the talk with its studio layer, which the slide shows. After
  /// a change of the times it is the play before it until the talk has been
  /// played again.
  Playthrough get play => _play;

  /// The timeline of the play.
  StudioTimeline get timeline => _timeline;

  /// Where the playhead is on the talk's clock.
  Duration get playhead => _playhead;

  /// Whether the studio plays from the playhead.
  bool get playing => _playing;

  late final _voice = StudioVoiceRecorder(
    session,
    place: (clip, sound, path) async {
      final applied = await _edit(
        StudioChange([RowEdit.clip(clip.id, clip)], audio: {sound.hash: path}),
      );
      return applied == null ? _error ?? "The studio file was closed" : null;
    },
    say: (problem) {
      _error = problem;
      _notify();
    },
    onChanged: _notify,
  );

  /// Whether a voice is being recorded.
  bool get recording => _voice.recording;

  /// Whether a voice that was recorded is still being saved.
  bool get savingVoice => _voice.saving;

  /// What is selected, or null.
  StudioItem? get selected => _selected;

  /// What another process changed last, for a few seconds, or null.
  String? get toast => _toast;

  /// Why the last edit could not be written, or null.
  String? get error => _error;

  /// What is wrong with the studio file when nothing of it reads, or null;
  /// [repair] puts another in its place.
  StudioFileBroken? get brokenFile => _broken;

  /// Puts the copy Studio keeps of a file that does not read in its place,
  /// or starts a new one without a copy ([StudioFile.repair]).
  Future<void> repair() async {
    final broken = _broken;
    if (broken == null || _repairing) return;
    _repairing = true;
    try {
      await session.file.repair();
      _error = null;
      _saveError = null;
      _say(
        broken.backup == null
            ? "Started a new studio file. The old one is in build/studio_backup"
            : "Restored the copy. The old file is in build/studio_backup",
      );
    } on StateError catch (error) {
      _error = "The studio file could not be replaced: ${error.message}";
      _notify();
    } finally {
      _repairing = false;
    }
  }

  /// Whether an edit can be undone.
  bool get canUndo => _undo.isNotEmpty;

  /// Whether an undone edit can be done again.
  bool get canRedo => _redo.isNotEmpty;

  /// The stage the slide shows and how far into it: where the playhead is, or
  /// the side of the range that is being dragged.
  ({TimelineStage stage, Duration within})? get shown =>
      _timeline.at(_glance ?? _playhead);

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

  /// The selected clip, also an automatic sound the file holds no row of, or
  /// null.
  StudioClip? get selectedClip => switch (_selected) {
    SelectedClip(:final id) =>
      _layer.clips.where((clip) => clip.id == id).firstOrNull ??
          placement?.clip,
    _ => null,
  };

  /// Builds the timeline of the layer. Times that changed show at once, as
  /// they are expected to come out ([Playthrough.expectedSteps]), while the
  /// talk is played again in slices of the frames that follow.
  void _build() {
    final overrides = deck.withStudio(_layer).playedOverrides;
    if ((_ahead ?? _play).overrides != overrides) {
      final dragged = _preview != null;
      _cancelAhead();
      final next = _play.withOverrides(overrides);
      if (!dragged && _playSlice(next)) {
        _play = next;
      } else {
        _ahead = next;
        _playAhead(after: dragged ? _restFrames : 0);
      }
    }
    _draw();
  }

  void _draw() {
    _targets = null;
    _timeline = StudioTimeline.of(
      _ahead ?? _play,
      studio: _layer,
      includeMuted: true,
    );
  }

  static bool _playSlice(Playthrough play) {
    final spent = Stopwatch()..start();
    return play.playAhead(() => spent.elapsed < slice);
  }

  /// How many frames a drag stays put before the talk is played again: a
  /// slice of a play the next move throws away only slows the drag.
  static const _restFrames = 8;

  void _playAhead({int after = 0}) {
    _aheadFrame = SchedulerBinding.instance.scheduleFrameCallback((_) {
      _aheadFrame = null;
      if (after > 0) return _playAhead(after: after - 1);
      if (!_playSlice(_ahead!)) return _playAhead();
      _takeAhead();
      _notify();
    });
  }

  void _cancelAhead() {
    if (_aheadFrame case final id?) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(id);
    }
    _aheadFrame = null;
    _ahead = null;
  }

  /// Shows the play that has been played to its end.
  void _takeAhead() {
    final next = _ahead!;
    final lanes = _play.laneMoments;
    _cancelAhead();
    _play = next;
    final clips = _timeline.clips;
    _draw();
    _keepInside();
    if (_playing &&
        !(listEquals(clips, _timeline.clips) &&
            listEquals(lanes, _play.laneMoments))) {
      unawaited(_startAudio());
    }
  }

  /// Plays what is left of a changed talk at once, for whoever needs its
  /// exact times.
  void _finishPlay() {
    final next = _ahead;
    if (next == null) return;
    next.playAhead(() => true);
    _takeAhead();
    _notify();
  }

  /// Takes what happened to the file, in the order it happened: another
  /// process's change shows with its toast, and an own edit's result shows
  /// with what else changed since the file was last told of.
  void _onFile(StudioFileEvent event) {
    switch (event) {
      case final StudioFileBroken broken:
        _broken = broken;
        _notify();
      case StudioFileRead(:final rows):
        _broken = null;
        final before = _file;
        final change = before.layer.changeTo(rows.layer);
        _file = rows;
        _show();
        if (_sayAnswered(before) || change.isEmpty) return;
        _say(describeChange(change));
      case StudioFileWrote(:final applied):
        _broken = null;
        if (_pending.isEmpty) return;
        final sent = _pending.removeFirst();
        final before = _file;
        final outside = before.layer
            .changeTo(applied.layer)
            .outside(sent.change);
        _file = applied.rows;
        _error = null;
        switch (sent.kind) {
          case _Kind.edit:
            if (!applied.undo.isEmpty) _undo.add(applied.undo);
            _redo.clear();
          case _Kind.undo:
            if (!applied.undo.isEmpty) _redo.add(applied.undo);
          case _Kind.redo:
            if (!applied.undo.isEmpty) _undo.add(applied.undo);
        }
        _show();
        if (!_sayAnswered(before) && !outside.isEmpty) {
          _say(describeChange(outside));
        }
        if (sent.kind != _Kind.edit && !applied.skipped.isEmpty) {
          _say(
            "${sent.kind == _Kind.undo ? "Undo" : "Redo"} skipped "
            "${describeChange(applied.skipped)}: another process changed it "
            "since",
          );
        }
        sent.done.complete(applied);
      case StudioFileFailed(:final reason):
        _writeFailures++;
        _saveError = reason;
        if (_pending.isEmpty) return;
        final sent = _pending.removeFirst();
        _error = reason;
        switch (sent.kind) {
          case _Kind.edit:
            break;
          case _Kind.undo:
            _undo.add(sent.change);
          case _Kind.redo:
            _redo.add(sent.change);
        }
        _show();
        sent.done.complete(null);
    }
  }

  /// Shows what the file holds with the edits still being written, each
  /// played on the rows the file gave ([StudioRows.apply]) as the file
  /// writes it, so what it shows is what the file then holds. The
  /// timeline is built again only when that layer changed, so an own edit
  /// that is written as it was sent costs one build, not two.
  void _show() {
    var rows = _pending.fold(_file, _written);
    if (_preview case final change?) rows = _apply(rows, change);
    _shown = rows;
    final layer = rows.layer.withLibrary(session.file.library);
    final changed = layer != _layer;
    if (changed) {
      _layer = layer;
      _build();
    }
    _keepInside();
    if (changed && _playing) unawaited(_startAudio());
    _notify();
  }

  /// Keeps the playhead and the range within the timeline.
  void _keepInside() {
    if (_returnTime != null && placement == null) {
      _playhead = _returnTime!;
      _returnTime = null;
    }
    if (waveform case final p?) {
      if (_playhead < p.start) _playhead = p.start;
      if (_playhead > p.end) _playhead = p.end;
    }
    if (_preview == null) {
      if (waveform == null) _playhead = _bounded(_playhead);
      if (_range case final r? when r.end > timeline.length) {
        _range = r.start < timeline.length
            ? (start: r.start, end: timeline.length)
            : null;
        if (_range == null) _looping = false;
      }
    }
  }

  /// [rows] with [sent] written, as the file writes it: the file writes
  /// none of a change it refuses, such as a value a setting cannot hold,
  /// and says why ([StudioFileFailed]).
  static StudioRows _written(StudioRows rows, _Pending sent) =>
      sent.change.audio.isEmpty ? _apply(rows, sent.change) : rows;

  static StudioRows _apply(StudioRows rows, StudioChange change) {
    try {
      return rows.apply(change).rows;
    } on FormatException {
      return rows;
    }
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
  Future<void> _sound(
    List<ClipMix> mix, {
    StudioSound? preview,
    String? previewId,
    Duration? lasts,
  }) async {
    final request = ++_playRequest;
    _clearAudition();
    _audition = preview;
    _previewId = previewId;
    if (preview != null) _notify();
    _preparingAudio = _playing && mix.isNotEmpty;
    final List<StudioSound> missing;
    try {
      missing = await session.audio.play(mix);
    } on Object catch (error) {
      if (request != _playRequest) return;
      _clearAudition();
      _playing = false;
      _error = "The studio cannot play: $error";
      _notify();
      return;
    } finally {
      if (request == _playRequest && _preparingAudio) {
        _preparingAudio = false;
        _notify();
      }
    }
    if (request != _playRequest) return;
    if (preview != null) {
      if (mix.isEmpty || missing.contains(preview)) {
        _clearAudition();
        _notify();
      } else {
        _auditionTimer = Timer(lasts ?? mix.first.plays, () {
          _clearAudition();
          _notify();
        });
      }
    }
    final silent = {for (final sound in missing) sound.hash};
    _unplayable.removeWhere(
      (hash) =>
          !silent.contains(hash) &&
          mix.any((play) => play.placed.sound.hash == hash),
    );
    final fresh = [
      for (final sound in missing)
        if (_unplayable.add(sound.hash)) sound,
    ];
    if (fresh.isEmpty) return;
    final names = fresh.map((sound) => sound.name).join(", ");
    _say(
      "Cannot play $names. Check that the audio files are available and readable.",
    );
    _notify();
  }

  /// Moves the playhead to [time], the slide with it, and plays the sound
  /// under it for a moment when [sound] is set and the studio is not
  /// playing.
  void seek(Duration time, {bool sound = true}) {
    if (trying) endTry();
    if (waveform case final p?) {
      _playhead = time < p.start
          ? p.start
          : time > p.end
          ? p.end
          : time;
      if (_playing) unawaited(_startAudio());
      notifyListeners();
      return;
    }
    _playhead = _bounded(time);
    _rangeIsNew = false;
    if (_range case final r? when _playhead < r.start || _playhead >= r.end) {
      _looping = false;
    }
    if (_playing) {
      unawaited(_startAudio());
    } else if (sound) {
      unawaited(_sound(_scrubAt(_playhead)));
    }
    notifyListeners();
  }

  /// Plays from the playhead, or stops playing.
  void togglePlay() {
    if (trying) return endTry();
    _playing = !_playing;
    _rangeIsNew = false;
    if (waveform case final p?) {
      if (_playing && (_playhead < p.start || _playhead >= p.end)) {
        _playhead = p.start;
      }
    } else if (_playing && _playhead >= timeline.length) {
      _playhead = Duration.zero;
    }
    unawaited(_playing ? _startAudio() : _stopAudio());
    notifyListeners();
  }

  Future<void> _stopAudio() {
    _playRequest++;
    _preparingAudio = false;
    _clearAudition();
    return session.audio.stop();
  }

  Future<void> _startAudio() async {
    if (trying) return endTry();
    if (waveform case final placed?) {
      return _sound([_solo(placed)].mixFrom(_playhead, until: placed.end));
    }
    _sayUnfound();
    await _sound(_mixFrom(_playhead, until: _looping ? _range?.end : null));
  }

  /// Moves the playhead on by [elapsed] while playing, and stops at the
  /// end of the talk.
  void advance(Duration elapsed) {
    if (!_playing || _preparingAudio) return;
    if (_try case (:final left, :final back)) {
      if (left <= elapsed) return endTry();
      _try = (left: left - elapsed, back: back);
      _playhead = _bounded(_playhead + elapsed);
      return notifyListeners();
    }
    _playhead += elapsed;
    if (waveform case final p?) {
      if (_playhead >= p.end) {
        _playhead = p.end;
        togglePlay();
      } else {
        notifyListeners();
      }
      return;
    }
    if (_range case final r? when _looping && _playhead >= r.end) {
      final extra =
          (_playhead - r.start).inMicroseconds %
          (r.end - r.start).inMicroseconds;
      _playhead = r.start + Duration(microseconds: extra);
      unawaited(_startAudio());
    } else if (_playhead >= _timeline.length) {
      _playhead = _timeline.length;
      _playing = false;
      unawaited(_stopAudio());
    }
    notifyListeners();
  }

  /// Selects [item], or nothing.
  void select(StudioItem? item) {
    if (item == _selected) return;
    closeWaveform();
    _occurrence = null;
    _selected = item;
    notifyListeners();
  }

  /// Has the stage of [key] last [hold], playing its motion faster where
  /// that is shorter than it takes ([endEdit]).
  void setHold(String key, Duration hold) {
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

  /// How long [stage] was set to last where that holds it at rest, and how
  /// long it lasts otherwise.
  static Duration lengthOf(TimelineStage stage) => switch (stage.hold) {
    final hold? when hold >= stage.rests => hold,
    _ => stage.length,
  };

  static bool _isHeld(TimelineStage stage) =>
      stage.length - stage.rests > 2.frames;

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
      _rounded(hold.isNegative ? Duration.zero : hold);

  /// The same hold for a drag preview and a saved edit.
  RowEdit holdEdit(String key, Duration hold) =>
      RowEdit.cell(StudioSetting.hold.on(key), _hold(hold));

  /// Sets the length of the beat of [key], and of every round of its loop.
  void setLength(String key, Duration length) => _cell(
    StudioSetting.length.on(ScriptKey.withoutRounds(key)),
    _length(_atScriptPace(key, length)),
  );

  Duration _length(Duration length) => _rounded(length < 1.ms ? 1.ms : length);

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

  Duration _wait(Duration wait) =>
      _rounded(wait.isNegative ? Duration.zero : wait);

  /// The same wait for a drag preview and a saved edit.
  RowEdit waitEdit(String key, Duration wait) => RowEdit.cell(
    StudioSetting.wait.on(ScriptKey.withoutRounds(key)),
    _wait(_atScriptPace(key, wait)),
  );

  /// Puts back the value the code gives for [cell].
  void unset(StudioCell cell) => _cell(cell, null);

  /// Writes [clip] in place of the clip of its id: only the fields it
  /// changes, onto the clip the file holds, so what another process
  /// changed in the others stays. A pick whose cut keeps nothing of the
  /// library sound it is pinned to ([StudioLayerPins.checkPickCut]) is said
  /// as the error and not written.
  void setClip(StudioClip clip) {
    final before = _clip(clip.id);
    if (before == clip) return;
    try {
      clip.checkAttachment({for (final row in _layer.clips) row.id: row});
      _layer.checkPickCut(clip);
    } on FormatException catch (error) {
      _error = error.message;
      _notify();
      return;
    }
    if (before == null) {
      _edit(StudioChange([RowEdit.clip(clip.id, clip)]));
      return;
    }
    final was = before.toRow();
    final now = clip.toRow();
    _edit(
      _withFollowers(
        RowEdit.clipFields(clip, {
          for (final field in ClipField.values)
            if (was[field.columnName] != now[field.columnName]) field,
        }),
      ),
    );
  }

  /// Moves the selected stage's end, beat's end or clips by [steps] times
  /// [nudgeStep].
  void nudge(int steps) {
    final by = nudgeStep * steps;
    if (selectedNote case final placed?) {
      if (!movesNote(placed)) return;
      preview(moveNoteEdit(placed, placed.start + by));
      return commitPreview();
    }
    if (_selected is SelectedClips) {
      previewAll(movedTogether(placements, by));
      return commitPreview();
    }
    if (selectedStage case final stage?) {
      return setHold(stage.key, lengthOf(stage) + by);
    }
    if (selectedBeat case final beat?) {
      return setLength(beat.key, beat.length + by);
    }
    if (waveform case final p?) {
      unawaited(_edit(StudioChange([sourceEdit(p, -by, null)])));
      return;
    }
    if (selectedClip case final clip?) {
      return setClip(clip.copyWith(offset: clip.offset + by));
    }
  }

  /// Undoes the last edit where the file still holds what it wrote, and
  /// says what another process changed since and so stays. An undo that
  /// cannot be written keeps its place, so the next one tries it again.
  ///
  /// It waits for the edits sent before it to be written first, so the
  /// last edit is the last one made, also one still being written, such
  /// as a nudge whose key is still held. Nothing is undone while a voice is
  /// recorded.
  Future<void> undo() => _stepBack(_undo, _Kind.undo);

  Future<void> _stepBack(List<StudioChange> from, _Kind kind) async {
    await _sent();
    if (from.isEmpty || recording) return;
    await _send(from.removeLast(), kind);
  }

  /// Does the last undone edit again where the file still holds what the
  /// undo wrote. A redo that cannot be written keeps its place. Like
  /// [undo], it waits for what was sent before it.
  Future<void> redo() => _stepBack(_redo, _Kind.redo);

  /// Completes once no edit is being written, also none sent while it
  /// waited, so a redo pressed right after an undo finds what that undid.
  Future<void> _sent() async {
    while (_pending.isNotEmpty) {
      await _pending.last.done.future;
    }
  }

  /// The voice clip of the stage of [key], or null.
  StudioClip? voiceOf(String key) => _layer.clips
      .where((clip) => clip.track == ClipTrack.voice && clip.key == key)
      .firstOrNull;

  /// Starts recording a voice for the stage of [key]; false when the
  /// microphone may not be used or does not start, which [error] says, and
  /// while a recording starts, runs or is still being saved. Stops playing
  /// first.
  Future<bool> startRecording(String key) {
    if (recording || savingVoice || _closed) return Future.value(false);
    if (_playing) togglePlay();
    stopPreview();
    return _voice.start(key);
  }

  /// Stops recording and places what was said as the voice of the stage it
  /// was recorded for, in place of its voice ([StudioVoiceRecorder.stop]).
  Future<StudioClip?> stopRecording() => _voice.stop();

  /// Whether the studio can be left without losing anything that needs a
  /// decision first: edits of a performance that could not be saved. When it
  /// is not, [takes] ask for that decision ([StudioTakes.asksToSettle]).
  Future<bool> settle() async => await takes?.settle() ?? true;

  /// Ends the studio: stops playing, waits for a recording that is still
  /// starting and keeps a take being recorded as the voice of its stage,
  /// so the microphone is off once it completes, and waits until every
  /// edit sent was written or failed.
  Future<void> close() => _closing ??= _close();

  Future<void>? _closing;

  Future<void> _close() async {
    _closed = true;
    _try = null;
    _clearAudition();
    _playing = false;
    try {
      await _stopAudio();
    } on Object catch (error) {
      debugPrint("studio: cannot stop playing: $error");
    }
    await _importDone?.future;
    await _voice.close();
    while (_pending.isNotEmpty) {
      await _pending.last.done.future;
    }
  }

  /// Pins the pick of the cue of [key] to the library's [sound] of its
  /// kind's group, or leaves it to the library again where [sound] is null
  /// ([StudioLayerPins.pinning]); a key no sound of a beat plays at, or a
  /// sound of another group, is said as the error and not written.
  void pin(String key, StudioSound? sound) {
    final kind = _timeline.kinds[key];
    if (kind == null) {
      _error = "No sound of a beat plays at $key";
      _notify();
      return;
    }
    final StudioChange change;
    try {
      change = _layer.pinning(key, sound);
    } on FormatException catch (error) {
      _error = error.message;
      _notify();
      return;
    }
    if (change.isEmpty) return;
    _edit(change);
  }

  /// Has the pick at [key] play [sound], also one the folder's library does
  /// not hold yet, which it then does. With [everywhere] the kind of the
  /// pick picks from it too from then on, in every talk of the folder.
  ///
  /// False, with [error], when the library could not take it.
  Future<bool> useSound(
    String key,
    StudioSound sound, {
    bool everywhere = false,
  }) async {
    final kind = everywhere ? _timeline.kinds[key]?.name : null;
    final shared = _layer.library.sounds.containsKey(sound.hash);
    if (!shared || kind != null) {
      final folder = shared
          ? session.file.folders.library
          : session.file.folders.talk;
      final added = await _share(sound, "$folder/${sound.file}", group: kind);
      if (!added) return false;
    }
    pin(key, sound);
    return true;
  }

  /// Reads the audio file at [path] into the folder's library and gives its
  /// sound, or null, with [error], when that did not work.
  Future<StudioSound?> shareFile(String path) async {
    final read = session.readAudio;
    if (read == null) return null;
    final StudioSound sound;
    try {
      sound = await read(path);
    } on Object catch (error) {
      debugPrint("studio: cannot read $path: $error");
      if (_closed) return null;
      final name = path.split(RegExp(r"[/\\]")).last;
      _error = "Cannot read $name. Choose an audio file.";
      _notify();
      return null;
    }
    if (_layer.library.sounds[sound.hash] case final known?) return known;
    return await _share(sound, path) ? sound : null;
  }

  Future<bool> _share(StudioSound sound, String path, {String? group}) async {
    try {
      await session.file.addToLibrary(sound, path, group: group);
    } on StateError catch (error) {
      if (_closed) return false;
      _error = error.message;
      _notify();
      return false;
    }
    if (_closed) return false;
    _show();
    return true;
  }

  /// Has the pick at [key] stay silent, or play again
  /// ([StudioLayerPins.mutingPick]).
  void mutePick(String key, {required bool muted}) {
    final change = _layer.mutingPick(key, muted: muted);
    if (!change.isEmpty) _edit(change);
  }

  StudioClip? _clip(String id) =>
      _layer.clips.where((clip) => clip.id == id).firstOrNull;

  void _cell(StudioCell cell, Object? value) {
    final before = _layer.settings.cells[cell];
    if (before == value) return;
    _edit(StudioChange([RowEdit.cell(cell, value)]));
  }

  /// Sends [change] as a new edit; gives what it did, or null when it
  /// could not be written, which [error] says.
  Future<AppliedChange?> _edit(StudioChange change) =>
      _send(change, _Kind.edit);

  Future<AppliedChange?> _send(StudioChange change, _Kind kind) {
    final sent = _Pending(change, kind);
    _pending.add(sent);
    if (change.audio.isEmpty) _show();
    session.file.apply(change);
    return sent.done.future;
  }

  static Duration _rounded(Duration time) =>
      (time.inMicroseconds / 1000).round().ms;

  Future<void>? _ended;

  /// Ends the studio: [close]s it, keeping a take being recorded and
  /// waiting for its edits, lets go of the controller, and then disposes
  /// its [session], so the recorder and the file are never let go of
  /// before the take is kept.
  Future<void> end() => _ended ??= _end();

  Future<void> _end() async {
    await close();
    await takes?.end();
    dispose();
    unawaited(_events.cancel());
    await session.dispose();
  }

  /// Lets go of the studio and [end]s it: a studio disposed while it
  /// records keeps the take, and disposes its session after that.
  @override
  void dispose() {
    if (_disposed) return;
    _toastTimer?.cancel();
    _cancelAhead();
    _disposed = true;
    sounds.dispose();
    super.dispose();
    unawaited(end());
  }
}

/// What an edit sent to the file is: a new edit, an undo or a redo.
enum _Kind { edit, undo, redo }

/// An edit sent to the file and not yet written: the [change], what
/// [kind] of edit it is, and [done] once it was written, with what it did,
/// or failed, with null.
class _Pending {
  _Pending(this.change, this.kind);

  final StudioChange change;
  final _Kind kind;
  final done = Completer<AppliedChange?>();
}

/// What [change] writes, said in a line for a toast, one part per edit
/// and read through its table's description ([StudioTable.showCell]),
/// such as `hold of Launch/intro 2290ms → 3790ms` or `gain of tick -3dB →
/// -9dB` where it says what was held ([RowEdit.were]), or `hold of
/// Launch/orbit` where it does not: what another process changed
/// ([StudioLayerDiff.changeTo]), and what an undo skipped. A patch of some
/// columns of a row says those columns.
String describeChange(StudioChange change) {
  final lines = [for (final edit in change.edits) _describe(edit)];
  if (lines.isEmpty) return "nothing";
  final more = lines.length - 1;
  return "${lines.first}${more == 0 ? "" : " and $more more"}";
}

String _describe(RowEdit edit) {
  final table = edit.table;
  final were = edit.were;
  final row = edit.row;
  if (table.name == StudioTable.settings.name) {
    final key = "${edit.key.first}";
    if (!edit.isRow) return "every setting of $key";
    final name = "${edit.key.last} of $key";
    if (were == null) return name;
    String shown(Map<String, Object?>? row) => switch (row) {
      null => "code",
      final row =>
        table.showCell(
              edit.key,
              SettingField.value.columnName,
              row[SettingField.value.columnName],
            ) ??
            "?",
    };
    return "$name ${shown(were.row)} → ${shown(row)}";
  }
  final noun = switch (table.commands) {
    NounCommands(:final noun) => noun,
    _ => table.name,
  };
  final named = "$noun ${edit.key.join(" ")}";
  if (were == null) return named;
  final was = were.row;
  if (row == null) return was == null ? named : "$named removed";
  if (was == null) return edit.patch ? named : "$named added";
  for (final column in table.columns) {
    final name = column.columnName;
    if (column.isKey || !row.containsKey(name) || !was.containsKey(name)) {
      continue;
    }
    if (RowEdit.same({name: was[name]}, {name: row[name]})) continue;
    String shown(Object? stored) =>
        table.showCell(edit.key, name, stored) ?? "?";
    return "${column.word} of ${edit.key.join(" ")} "
        "${shown(was[name])} → ${shown(row[name])}";
  }
  return "$named changed";
}

/// A timing reference shown by both the inspector and timeline.
@immutable
class StudioTarget {
  /// A stage, beat, mark, audio occurrence or the absolute clock.
  const StudioTarget(
    this.key,
    this.at,
    this.label, {
    this.end,
    this.audio,
    this.occurrence,
    this.stage = false,
  });

  /// The key persisted in the clip row.
  final String key;

  /// Start time on the talk clock.
  final Duration at;

  /// Name shown when choosing a target.
  final String label;

  /// Right boundary of a draggable target.
  final Duration? end;

  /// Audio lane of a parent clip.
  final ClipTrack? audio;

  /// The root cue for a repeated parent.
  final String? occurrence;

  /// Whether this belongs on the stage lane.
  final bool stage;
}

/// The short name of a stage, a beat or a mark of one in the editor.
String studioName(String key) =>
    key.split("/").last.replaceAll("_", " ").replaceAll("@", ", ");

/// Where a placement is in the recording it plays, whatever speed it plays at.
extension PlacedSource on PlacedClip {
  /// The part of its sound it plays, one round of it for a loop.
  ({Duration start, Duration end}) get part {
    final start = clip.fromIn(sound);
    final heard = loops ? kept : played;
    final end = start + heard * speed;
    return (start: start, end: end > sound.length ? sound.length : end);
  }

  /// The moment of its sound it plays at [time] of the talk.
  Duration sourceAt(Duration time) {
    final into = time - start;
    final round = loops
        ? Duration(microseconds: into.inMicroseconds % kept.inMicroseconds)
        : into;
    return part.start + round * speed;
  }

  /// When it plays the moment [source] of its sound, in its first round.
  Duration timeAt(Duration source) =>
      start + (source - part.start) * (1 / speed);
}

extension on ({Duration start, Duration end}) {
  /// Whether some of [sound] plays in this range.
  bool holds(PlacedClip sound) => sound.start < end && sound.end > start;
}
