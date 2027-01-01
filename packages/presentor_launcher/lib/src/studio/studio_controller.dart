import "dart:async";
import "dart:collection";
import "dart:convert";
import "dart:math";

import "package:collection/collection.dart";
import "package:flutter/foundation.dart";
import "package:flutter/scheduler.dart";
import "package:flutter/services.dart";
import "package:presentor/engine.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/clock_reading.dart";
import "package:presentor_launcher/src/studio/code_sound.dart";
import "package:presentor_launcher/src/studio/live_sound_output.dart";
import "package:presentor_launcher/src/studio/sound_search.dart";
import "package:presentor_launcher/src/studio/studio_audio_lane.dart";
import "package:presentor_launcher/src/studio/studio_selection.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio/studio_time.dart";
import "package:presentor_launcher/src/studio/studio_voice_recorder.dart";
import "package:presentor_launcher/src/studio/take_controller.dart";
import "package:presentor_launcher/src/studio/take_preview_io.dart"
    if (dart.library.js_interop) "package:presentor_launcher/src/studio/take_preview_none.dart";
import "package:presentor_launcher/src/studio/talk_code.dart";

part "studio_clip_edits.dart";
part "studio_conflicts.dart";
part "studio_control_tracks.dart";
part "studio_editing.dart";
part "studio_knobs.dart";
part "studio_notes.dart";
part "studio_playing.dart";
part "studio_seen.dart";
part "studio_typing.dart";
part "studio_timing_edits.dart";
part "studio_words.dart";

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
    look(null);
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

  /// What the file holds with the edits sent and not yet written, and that
  /// with what is only shown: a drag or a version of a conflict.
  late StudioRows _kept = _file;

  /// What all at once can settle of the choices in [rows].
  ({StudioRows? rows, Map<VersionOrigin, bool> can}) _everyOf = (
    rows: null,
    can: const {},
  );

  late StudioRows _shown = _file;
  ConflictVersion? _lookedAt;
  ConflictVersion? _heard;
  StudioConflict? _openConflict;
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

  final _typed = <Object, TypedText>{};
  final _savingTyped = <Future<void>>{};
  final _unread = <Object, Map<String, UnreadText>>{};
  final _unreadSince = <Object, SeenTalk>{};
  int _asks = 0;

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

  /// Every [seen] that is still held on to, and the one an edit is made from
  /// now.
  final _seen = <WeakReference<SeenTalk>>[];
  SeenTalk? _madeFrom;

  /// The controls as the talk lists them, read once: a panel is the same one
  /// for as long as the studio is open.
  late final List<StudioControl> _talkControls = [
    ...{...deck.controls},
  ];
  late final List<List<StudioControl>> _slideControls = [
    for (final slide in deck.slides)
      [
        ...{...slide.controls},
      ],
  ];
  late final _knobs = {
    for (final control in [..._talkControls, ..._slideControls.flattened])
      ...control.knobs,
  };

  /// What the talk plays with, also of a version that is only looked at, what
  /// the file has it play with, and that with the change of a knob that goes on
  /// ([_tryKnobs]).
  late Overrides _overrides = deck.withStudio(_layer).playedOverrides;
  late Overrides _saved = _overrides;
  late Overrides _knobsNow = _saved;
  _KnobChange? _knobChange;

  /// Whose change was given up on and is still held, so what it does until it
  /// is let go is not a change.
  Object? _givenUp;
  StudioControl? _activeControl;
  PresentationData? _slideData;
  final _failedTracks = <Object>{};
  final _clocks = <Signal<double>, ClockReading>{};
  final _failedClocks = <Signal<double>, Playthrough>{};
  final _reads = <Signal<double>, (ClockReading, Iterator<void>)>{};
  int? _clockFrame;
  bool _takesControl = false;
  bool _showsHandles = true;

  /// The slide shown with the knobs as they are now, before the whole talk
  /// was played with them.
  ({Playthrough of, Overrides knobs, int slide, Playthrough play})? _trial;

  /// The moment the playhead stays at while a knob changes how long the
  /// stages take, and where that put it last.
  ({String key, Duration within, Duration at})? _pin;

  final _mutedLanes = <StudioAudioLane>{};
  StudioAudioLane? _soloLane;

  ({StudioTimeline timeline, Playthrough play, bool voices, TalkBeds beds})?
  _placedBeds;
  final _unfound = <String>{};

  ({StudioTimeline timeline, Playthrough play, List<CodeSound> sounds})?
  _placedCode;

  /// The selected interval on the talk clock, with an exclusive end.
  ({Duration start, Duration end})? get range => _range;

  /// Where the slide looks while a side of the range is dragged, or null
  /// where it shows the playhead.
  Duration? _glance;

  /// Whether the range was marked after the playhead last moved.
  bool _rangeIsNew = false;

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

  Duration _bounded(Duration time) => time.isNegative
      ? Duration.zero
      : time > timeline.length
      ? timeline.length
      : time;

  /// Whether a drag is being previewed before its write.
  bool get previewing => _preview != null || _knobChange != null;

  /// Restores an in progress gesture without committing on pointer release.
  VoidCallback? cancelGesture;

  /// Shows the latest drag against the file and pending writes without saving.
  void preview(RowEdit? edit) => previewAll([?edit]);

  /// Shows the latest drag that makes several [edits] at once, or none of
  /// them once it is back where it started, as [preview] does.
  void previewAll(List<RowEdit> edits) {
    if (_disposed || (edits.isEmpty && _preview == null)) return;
    if (_playing) togglePlay();
    if (edits.isNotEmpty && _refuses()) return;
    _preview = edits.isEmpty
        ? null
        : StudioChange([
            for (final edit in edits) ..._withFollowers(edit).edits,
          ]).seenIn(_before);
    _show();
  }

  /// Saves only the last position as one undoable edit.
  void commitPreview() {
    _keepKnobs();
    final change = _preview;
    if (change == null) return;
    _preview = null;
    unawaited(_edit(change));
  }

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
    if (_selected case SelectedClip(:final id)) return _placedOf(id);
    return null;
  }

  PlacedClip? _placedOf(String id) {
    final matches = timeline.clips.where((p) => p.clip.id == id);
    return matches.where((p) => p.key == _occurrence).firstOrNull ??
        matches.firstOrNull;
  }

  /// Whether the talk still has [item]. It always has what null stands for, the
  /// talk itself.
  bool holds(StudioItem? item) => switch (item) {
    SelectedStage(:final key) => timeline.stages.any((one) => one.key == key),
    SelectedBeat(:final key) => timeline.stages.any(
      (stage) => stage.beats.any((beat) => beat.key == key),
    ),
    SelectedClip(:final id) =>
      _layer.clips.any((clip) => clip.id == id) || _placedOf(id) != null,
    SelectedNote(:final id) => notes.any((placed) => placed.note.id == id),
    SelectedClips() || SelectedCodeSound() || null => true,
  };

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

  /// When every stage, beat and mark of the timeline starts, by its key.
  Map<String, Duration> get _starts => _placedStarts ??= {
    for (final stage in _timeline.stages) ...{
      stage.key: stage.start,
      for (final beat in stage.beats) ...{
        beat.key: beat.start,
        ScriptKey.end(beat.key): beat.end,
        for (final mark in beat.marks) mark.key: beat.start + mark.at,
      },
    },
  };
  Map<String, Duration>? _placedStarts;

  List<StudioTarget>? _targets;
  String? _targetsFor;

  /// The shortest an automatic sound is trimmed to.
  static final _shortest = 20.ms;

  static Duration _inSource(PlacedClip p, Duration time) =>
      (time.inMicroseconds * p.speed).round().microseconds;

  /// The clip of [p] with its sound its own, also when the library picked it.
  StudioClip _held(PlacedClip p) => p.clip.sound is AutoSound
      ? p.clip.copyWith(sound: PinnedSound(p.sound.hash))
      : p.clip;

  static Duration _lasting(Duration source, double speed) {
    final length = _rounded(source * (1 / speed));
    return length < 1.ms ? 1.ms : length;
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

  /// The talk as it was when the voice being recorded began.
  SeenTalk? _voiceSeen;

  late final _voice = StudioVoiceRecorder(
    session,
    place: (clip, sound, path) async {
      look(null);
      final applied = await (_voiceSeen ?? seen).edit(
        () => _edit(
          StudioChange(
            [RowEdit.clip(clip.id, clip)],
            audio: {sound.hash: path},
          ),
        ),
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
  ///
  /// The first line says it, and any line after that explains it.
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
    if (!StudioKnobs._sameKnobs(overrides, _overrides)) _pinPlayhead();
    _overrides = overrides;
    _readSaved();
    if ((_ahead ?? _play).overrides != overrides) {
      final dragged = _preview != null;
      _cancelAhead();
      final next = _play.withOverrides(overrides);
      if ((!dragged || next.isPlayed) && _playSlice(next)) {
        _play = next;
      } else {
        _ahead = next;
        _playAhead(after: dragged ? _restFrames : 0);
      }
    }
    _draw();
  }

  /// Takes up what the file has the talk play with, which the edits of its
  /// knobs start from.
  void _readSaved() {
    _saved = looking ? _playedWith(_kept) : _overrides;
    _tryKnobs();
  }

  Overrides _playedWith(StudioRows rows) => deck
      .withStudio(rows.layer.withLibrary(session.file.library))
      .playedOverrides;

  void _draw() {
    _targets = _placedStarts = null;
    _timeline = StudioTimeline.of(
      _ahead ?? _play,
      studio: _layer,
      includeMuted: true,
    );
    _followPin();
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
        final merged = rows.conflicts.toSet().difference({...before.conflicts});
        if (merged.isNotEmpty) {
          final added = merged.whereNot(
            (conflict) => before.conflicts.any(conflict.isWith),
          );
          if (added.isNotEmpty) return _sayToChoose(added.length);
          return _say(
            merged.length == 1
                ? "1 choice changed"
                : "${merged.length} choices changed",
          );
        }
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
        final opened = sent.kind == _Kind.edit
            ? applied.rows.conflicts.whereNot(
                (conflict) => before.conflicts.any(conflict.isWith),
              )
            : const <StudioConflict>[];
        if (opened.isNotEmpty) {
          _sayToChoose(opened.length);
        } else if (!_sayAnswered(before) && !outside.isEmpty) {
          _say(describeChange(outside));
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
    final left = _kept.conflicts;
    var rows = _kept = _pending.fold(_file, _written);
    if (_preview case final change?) rows = _apply(rows, change);
    _lookedAt = _lookedAt == null ? null : _asItIs(_lookedAt!);
    if (looking) rows = _apply(rows, _lookedAt!.change!);
    _shown = rows;
    final layer = rows.layer.withLibrary(session.file.library);
    final changed = layer != _layer;
    if (changed) {
      _layer = layer;
      _build();
    }
    _readSaved();
    _openConflict =
        conflicts.firstWhereOrNull((one) => !left.contains(one)) ??
        _openConflict;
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
    if (unreadTexts.isEmpty) _asks = 0;
    notifyListeners();
  }

  void _sayToChoose(int count) =>
      _say(count == 1 ? "1 new choice to make" : "$count new choices to make");

  void _say(String text, {Duration? lasts}) {
    if (_disposed) return;
    _toast = text;
    _toastTimer?.cancel();
    _toastTimer = Timer(lasts ?? toastTime, () {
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

  /// Selects [item], or nothing.
  void select(StudioItem? item) {
    if (item == _selected) return;
    closeWaveform();
    _occurrence = null;
    _selected = item;
    notifyListeners();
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

  /// How long [stage] was set to last where that holds it at rest, and how
  /// long it lasts otherwise.
  static Duration lengthOf(TimelineStage stage) => switch (stage.hold) {
    final hold? when hold >= stage.rests => hold,
    _ => stage.length,
  };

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

  /// Puts back the value the code gives for [cell].
  void unset(StudioCell cell) => _cell(cell, null);

  /// Writes [clip] in place of the clip of its id: only the fields that differ
  /// from what the presenter had before them ([seen]), onto the clip the file
  /// holds, so what another process changed in the others stays. A pick whose
  /// cut keeps nothing of the library sound it is pinned to
  /// ([StudioLayerPins.checkPickCut]) is said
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
    look(null);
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
    _sayLeftOut(
      kind == _Kind.undo ? "Undo skipped" : "Redo skipped",
      await _send(from.removeLast(), kind),
    );
  }

  /// Says what of an edit the file did not take, as [what], since it held
  /// something else there by then.
  void _sayLeftOut(String what, AppliedChange? applied) {
    if (applied == null || applied.skipped.isEmpty) return;
    _say("$what ${describeChange(applied.skipped)}. The talk changed.");
    _notify();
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
    look(null);
    if (_playing) togglePlay();
    stopPreview();
    _voiceSeen = seen;
    return _voice.start(key);
  }

  /// Stops recording and places what was said as the voice of the stage it
  /// was recorded for, in place of its voice ([StudioVoiceRecorder.stop]).
  Future<StudioClip?> stopRecording() => _voice.stop();

  /// Whether the studio can be left without losing anything the presenter does
  /// not know of. What is still being typed or dragged is kept first. When that
  /// cannot be written, [error] says so, and the next time it can be left. A
  /// text that does not read is asked about ([StudioTyping.asksAboutText]), and
  /// so are edits of a performance that could not be saved
  /// ([StudioTakes.asksToSettle]).
  Future<bool> settle() async {
    final failures = _writeFailures;
    _keepTyped();
    await Future.wait(_savingTyped);
    await _sent();
    if (_writeFailures != failures) {
      _sayLeftUnsaved();
      return false;
    }
    if (unreadTexts.isNotEmpty) {
      _asks++;
      _notify();
      return false;
    }
    return await takes?.settle() ?? true;
  }

  /// Says that the last write failed while Studio was being left, and why.
  void _sayLeftUnsaved() {
    final why = _saveError?.split("\n") ?? const [];
    _error = [
      "This edit wasn't saved. Close Studio again to leave without it.",
      ...why.skip(why.length > 1 ? 1 : 0),
    ].join("\n");
    _notify();
  }

  /// Ends the studio: stops playing, waits for a recording that is still
  /// starting and keeps a take being recorded as the voice of its stage,
  /// so the microphone is off once it completes, keeps what is still being
  /// typed, and waits until every edit sent was written or failed.
  Future<void> close() => _closing ??= _close();

  Future<void>? _closing;

  Future<void> _close() async {
    _keepTyped();
    _closed = true;
    _try = null;
    _clearAudition();
    _playing = false;
    try {
      await _stopAudio();
    } on Object catch (error) {
      debugPrint("studio: cannot stop playing: $error");
    }
    await Future.wait(_savingTyped);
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
    look(null);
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
    final before = seen;
    if (!shared || kind != null) {
      final folder = shared
          ? session.file.folders.library
          : session.file.folders.talk;
      final added = await _share(sound, "$folder/${sound.file}", group: kind);
      if (!added) return false;
    }
    before.edit(() => pin(key, sound));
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
    look(null);
    final change = _layer.mutingPick(key, muted: muted);
    if (!change.isEmpty) _edit(change);
  }

  StudioClip? _clip(String id) =>
      _before.layer.clips.where((clip) => clip.id == id).firstOrNull;

  void _cell(StudioCell cell, Object? value) {
    look(null);
    final before = _before.layer.settings.cells[cell];
    if (before == value) return;
    _edit(StudioChange([RowEdit.cell(cell, value)]));
  }

  /// Sends [change] as a new edit; gives what it did, or null when it
  /// could not be written, which [error] says. Where the file holds something
  /// else by then than the presenter had before them ([seen]), it keeps both
  /// to choose. What of it the file did not take is said too.
  ///
  /// An edit is worked out from what the file holds, so whatever makes one ends
  /// the look at another version first ([look]). One that was made from what is
  /// only looked at would save that along with it, and is refused.
  Future<AppliedChange?> _edit(StudioChange change) async {
    if (_refuses()) return null;
    final applied = await _send(change.seenIn(_before), _Kind.edit);
    _sayLeftOut("Not saved:", applied);
    return applied;
  }

  /// Whether an edit made now was made from a version that is only looked at,
  /// which is said and ends the look.
  bool _refuses() {
    if (!looking) return false;
    look(null);
    _say("Preview closed. Your edit wasn't saved. Try again.");
    _notify();
    return true;
  }

  /// Sends [change] and gives what it did, for a caller that sees to what the
  /// file did not take of it.
  Future<AppliedChange?> _send(StudioChange change, _Kind kind) {
    _lookedAt = null;
    final sent = _Pending(change, kind);
    _pending.add(sent);
    _seen.removeWhere((seen) => seen.target == null);
    for (final seen in _seen) {
      seen.target?._took(change);
    }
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
    _dropClocks();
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

/// The short name of a stage, a beat or a mark of one in the editor.
String studioName(String key) =>
    key.split("/").last.replaceAll("_", " ").replaceAll("@", ", ");

/// The automatic sounds among placed clips.
extension AutomaticSounds on PlacedClip {
  /// Whether this is the automatic sound at [key].
  bool picks(String? key) => kind != null && this.key == key;
}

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
