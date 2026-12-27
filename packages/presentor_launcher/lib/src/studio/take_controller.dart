import "dart:async";
import "dart:convert";

import "package:file_selector/file_selector.dart";
import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";
import "package:presentor/takes.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio/take_outcome_fields.dart";
import "package:presentor_launcher/src/studio/take_preview.dart";
import "package:presentor_launcher/src/studio/take_store.dart";

/// Asks where to save a shared take called [name] and writes [text] there.
/// Gives the path, or null when the editor closed the dialog.
typedef TakeExporter = Future<String?> Function(String name, String text);

Future<String?> _saveFile(String name, String text) async {
  final location = await getSaveLocation(
    suggestedName: name,
    acceptedTypeGroups: const [
      XTypeGroup(label: "Take", extensions: ["json"]),
    ],
  );
  if (location == null) return null;
  await XFile.fromData(
    utf8.encode(text),
    mimeType: "application/json",
    name: name,
  ).saveTo(location.path);
  return location.path;
}

/// The takes of a talk in its studio: the list of them, and the one that is
/// open with its playback and its edits.
///
/// Playing a take only shows what was recorded. Nothing is accepted again,
/// and the scores and scripts of the live talk are not touched. Edits are
/// saved beside the recording as they are made.
class StudioTakes extends ChangeNotifier {
  /// The takes in [store] of [deck], heard through [audio].
  ///
  /// [timeline] gives the talk as the studio has it now, whose stages say
  /// where a recorded one is, and [library] the sounds picks choose from.
  StudioTakes({
    required this.deck,
    required this.store,
    required this.audio,
    required this.timeline,
    required this.library,
    this.previews,
    this.exporter = _saveFile,
  });

  /// The talk.
  final Deck deck;

  /// Where the takes are.
  final TakeStore store;

  /// Plays their sound.
  final StudioAudio audio;

  /// The talk as the studio has it now.
  final StudioTimeline Function() timeline;

  /// The sound library.
  final SoundLibrary Function() library;

  /// What draws a take with its archived code, or null where nothing can.
  final TakePreviewRenderer? Function(StoredTake take)? previews;

  /// Saves a shared take.
  final TakeExporter exporter;

  List<TakeEntry> _entries = const [];
  StoredTake? _opened;
  late TakeBranch _branch;
  late ResolvedTake _original;
  late ResolvedTake _resolved;
  late TakeTraversal _traversal;
  late Playthrough _play;
  List<PlacedClip> _clips = const [];
  StudioAudio? _pinnedAudio;

  TakePreview? _preview;
  bool _waiting = false;

  StudioAudio get _output => _pinnedAudio ?? audio;
  Map<String, PresentationPosition> _places = const {};
  List<String> _warnings = const [];
  Duration _playhead = Duration.zero;
  bool _playing = false;
  bool _preparing = false;
  int _saved = 0;
  Future<void>? _saving;
  List<TakeEdit>? _lost;
  String? _visit;
  String? _outcome;
  String? _message;
  TakeRecord? _last;
  bool _disposed = false;
  int _opening = 0;

  /// Every take, newest first.
  List<TakeEntry> get entries => _entries;

  /// The take that is open, or null.
  StoredTake? get opened => _opened;

  /// The edits of the open take.
  TakeBranch get branch => _branch;

  /// The open take as it was performed.
  ResolvedTake get original => _original;

  /// The open take with its edits.
  ResolvedTake get resolved => _resolved;

  /// The play that shows the slides of the open take, with the times the
  /// talk had when it was recorded.
  Playthrough get play => _play;

  /// The clips the open take plays, on its output clock.
  List<PlacedClip> get clips => _clips;

  /// Whether a preview must use the recorded source instead of this binary.
  bool get requiresPinnedPreview => _opened?.currentDefinition == false;

  /// The pictures of the open take by its archived code, when
  /// [requiresPinnedPreview] and this computer can draw them.
  TakePreview? get preview => _preview;

  /// What makes the open take look or sound different from the performance.
  List<String> get warnings => _warnings;

  /// Where the open take stands on its output clock.
  Duration get playhead => _playhead;

  /// Whether the open take plays.
  bool get playing => _playing;

  /// Whether the take waits for its sound to load or its pictures to be
  /// drawn.
  bool get preparing => _playing && (_preparing || _waiting);

  /// The id of the selected visit, or null.
  String? get selectedVisit => _visit;

  /// The id of the selected outcome, or null.
  String? get selectedOutcome => _outcome;

  /// What went wrong last or was done, for the editor, or null.
  String? get message => _message;

  /// What came by last while playing, or null after a landing.
  TakeRecord? get last => _last;

  /// Whether a change was not saved because someone else edited the take,
  /// and can be made again on top of theirs.
  bool get hasLostEdit => _lost != null;

  /// Whether every edit is on disk.
  bool get isSaved => _opened == null || _branch.revision == _saved;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _say(String? message) {
    _message = message;
    _notify();
  }

  /// Shows [message], such as why a recording was not saved.
  void tell(String message) => _say(message);

  /// Reads the list of takes again.
  Future<void> refresh() async {
    try {
      _entries = await store.list();
    } on Exception catch (error) {
      _message = "$error";
    }
    _notify();
  }

  /// Opens the take [id] at its start, once the edits of the one before are
  /// saved.
  Future<void> open(String id) async {
    final opening = ++_opening;
    await _saving;
    final StoredTake stored;
    try {
      stored = await store.open(id);
    } on Exception catch (error) {
      return _say("$error");
    }
    if (_disposed || opening != _opening) return;
    _stop();
    _show(stored);
  }

  void _show(StoredTake stored) {
    final oldAudio = _pinnedAudio;
    _pinnedAudio = switch ((audio, stored.audioFolders)) {
      (final TakeAudioOutput output, final folders?) => output.forFolders(
        folders,
      ),
      _ => null,
    };
    if (oldAudio != null) unawaited(oldAudio.dispose());
    final take = stored.take;
    unawaited(_closePreview());
    _opened = stored;
    if (requiresPinnedPreview) {
      final renderer = previews?.call(stored);
      if (renderer != null) {
        _preview = TakePreview(renderer)..addListener(_onPreview);
      }
    }
    _branch = stored.branch;
    _saved = _branch.revision;
    _original = ResolvedTake(take);
    _play = Playthrough(deck.slides, overrides: take.manifest.played);
    _places = {
      for (final stage in timeline().stages)
        stage.key: PresentationPosition(stage.slide, stage.index),
    };
    _warnings = _warningsOf(stored);
    _lost = null;
    _visit = null;
    _outcome = null;
    _message = null;
    _playhead = Duration.zero;
    _resolve();
    _land(_playhead);
    _followPreview();
    _notify();
  }

  Future<void> _closePreview() async {
    final preview = _preview;
    _preview = null;
    preview?.removeListener(_onPreview);
    await preview?.close();
  }

  /// Has the preview draw the edits on disk. While they are being saved it
  /// keeps none of the pictures from before them.
  void _followPreview() {
    final stored = _opened;
    if (stored == null) return;
    _preview
      ?..follow(
        revision: isSaved ? _branch.revision : null,
        length: _resolved.length,
        blocker: !stored.take.isClosed || stored.isDamaged
            ? "This recording is incomplete or damaged, so its recorded "
                  "slides cannot be drawn"
            : _resolved.segments.isEmpty
            ? "The edits leave nothing to show"
            : _resolved.conflicts.isNotEmpty
            ? "Settle the conflicts to see the recorded slides"
            : null,
      )
      ..want(_playhead);
  }

  void _onPreview() {
    final preview = _preview!;
    if (_playing && _waiting) {
      if (preview.readyAt(_playhead)) {
        _start();
      } else if (preview.problem case final problem?) {
        _stop();
        _message = problem;
      }
    }
    _notify();
  }

  List<String> _warningsOf(StoredTake stored) {
    final take = stored.take;
    final gone = {
      for (final visit in take.visits)
        if (!_places.containsKey(visit.key)) visit.key,
    };
    final sounds = library().sounds.keys.toSet();
    final missing = take.manifest.library
        .where((hash) => !sounds.contains(hash))
        .length;
    return [
      for (final problem in stored.problems) "$problem",
      if (!take.isClosed)
        "The recording broke off, so it ends at the last moment that was saved",
      if (!stored.currentDefinition)
        "The talk changed since. The slides are drawn by its recorded version.",
      if (stored.currentDefinition)
        for (final key in gone) "The talk has no $key any more, so it is blank",
      if (missing > 0 && !ResolvedTake(take).hasRecordedSound)
        "$missing sounds of the library then are gone, so a pick can differ",
      for (final record in take.records)
        if (record is TakeLiveOnly) record.what,
    ];
  }

  /// Closes the open take, once its edits are saved.
  Future<void> close() async {
    _opening++;
    _stop();
    await _saving;
    await _closePreview();
    _opened = null;
    _message = null;
    _notify();
  }

  /// Removes the take [id] for good.
  Future<void> remove(String id) async {
    if (_opened?.take.id == id) await close();
    try {
      await store.delete(id);
    } on Exception catch (error) {
      _message = "$error";
    }
    await refresh();
  }

  void _resolve() {
    _resolved = ResolvedTake(_opened!.take, _branch.edits.toList());
    _traversal = TakeTraversal(_resolved);
    _clips = _resolved.placeSound(kinds: timeline().kinds, library: library());
    final visits = {for (final part in _resolved.segments) part.visit.id};
    if (_outcome case final id? when !_opened!.take.outcomes.containsKey(id)) {
      _outcome = null;
    }
    if (_visit case final id? when !visits.contains(id)) _visit = null;
  }

  /// The slide, stage and time at the playhead, or null for a stage the talk
  /// does not have any more or a take with nothing to play.
  ({PresentationPosition position, Duration time})? get shown {
    final shown = _resolved.shownAt(_playhead);
    final place = _places[shown?.visit.key];
    if (shown == null || place == null) return null;
    return (position: place, time: Animator.onFrame(shown.within));
  }

  /// Goes to [time] without telling what lies between.
  void seek(Duration time) {
    if (_opened == null) return;
    _land(time);
    _preview?.want(_playhead);
    if (_playing) _start();
    _notify();
  }

  /// Plays from the playhead once its picture is there.
  void _start() {
    final preview = _preview;
    _waiting = requiresPinnedPreview && !(preview?.readyAt(_playhead) ?? true);
    if (!_waiting) return unawaited(_sound());
    _preparing = false;
    preview!.want(_playhead);
    unawaited(_output.stop());
  }

  void _land(Duration time) {
    _playhead = time < Duration.zero
        ? Duration.zero
        : time > _resolved.length
        ? _resolved.length
        : time;
    _traversal.land(_playhead);
    _last = null;
  }

  /// Goes [count] frames on.
  void stepFrame(int count) =>
      seek(Animator.onFrame(_playhead) + Animator.timeOf(1) * count);

  /// Goes to the start of the next visit, or of this one or the one before.
  void jumpVisit({required bool forward}) {
    if (_opened == null) return;
    final starts = [for (final part in _resolved.segments) part.start];
    seek(
      forward
          ? starts.firstWhere(
              (start) => start > _playhead,
              orElse: () => _resolved.length,
            )
          : starts.lastWhere(
              (start) => start < _playhead,
              orElse: () => Duration.zero,
            ),
    );
  }

  /// Plays from the playhead, or stops.
  void togglePlay() {
    if (_opened == null || _resolved.segments.isEmpty) return;
    if (_playing) {
      _stop();
      return _notify();
    }
    if (_playhead >= _resolved.length) _land(Duration.zero);
    if (_preview case final preview?
        when preview.problem != null && !preview.readyAt(_playhead)) {
      return _say(preview.problem);
    }
    _playing = true;
    _start();
    _notify();
  }

  Future<void> _sound() async {
    final pass = _traversal.pass;
    final traversal = _traversal;
    bool holds() =>
        !_disposed &&
        _playing &&
        !_waiting &&
        identical(traversal, _traversal) &&
        pass == traversal.pass;
    _preparing = true;
    try {
      final silent = await _output.play(soundFrom(_playhead));
      if (!holds()) return;
      if (silent.isNotEmpty) {
        _message =
            "No audio for ${silent.map((s) => s.name).toSet().join(", ")}";
      }
    } on Exception catch (error) {
      if (!holds()) return;
      _message = "The sound does not play: $error";
    }
    _preparing = false;
    _notify();
  }

  void _stop() {
    if (!_playing) return;
    _playing = false;
    _preparing = false;
    _waiting = false;
    unawaited(_output.stop());
  }

  /// Plays on by [elapsed].
  void advance(Duration elapsed) {
    if (!_playing || _preparing || _waiting) return;
    final to = _playhead + elapsed;
    final ends = to >= _resolved.length;
    _playhead = ends ? _resolved.length : to;
    final passed = _traversal.advance(_playhead);
    if (passed.isNotEmpty) _last = passed.last.record;
    if (ends) {
      _stop();
    } else if (_preview case final preview?) {
      preview.want(_playhead, ahead: true);
      if (!preview.readyAt(_playhead)) _start();
    }
    _notify();
  }

  /// The recorded device mix, or the legacy authored cue mix, from [from].
  List<ClipMix> soundFrom(Duration from) {
    if (!_resolved.hasRecordedSound) return _clips.mixFrom(from);
    return [
      for (final mix in _resolved.recordedMix(includeSecrets: false))
        if (mix.delay + mix.plays > from)
          if (mix.delay >= from)
            ClipMix.levelled(
              mix.placed,
              delay: mix.delay - from,
              seek: mix.seek,
              plays: mix.plays,
              startsAt: mix.startsAt,
              fades: mix.fades,
            )
          else
            mix.resumeAfter(from - mix.delay),
    ];
  }

  /// Selects a visit or an outcome, or nothing.
  void select({String? visit, String? outcome}) {
    _visit = visit;
    _outcome = outcome;
    _notify();
  }

  /// Makes the decision [edits], one step to undo.
  void edit(List<TakeEdit> edits) => _change(_branch.adding(edits));

  /// Undoes the last decision.
  void undo() => _change(_branch.undo());

  /// Makes the decision undone last again.
  void redo() => _change(_branch.redo());

  void _change(TakeBranch next) {
    if (_opened == null || next.revision == _branch.revision) return;
    _stop();
    final source = _sourceTime;
    _branch = next;
    _message = null;
    _resolve();
    _land(_outputOf(source));
    _saving ??= _save();
    _followPreview();
    _notify();
  }

  Duration get _sourceTime =>
      _resolved.segmentAt(_playhead)?.sourceAt(_playhead) ?? Duration.zero;

  Duration _outputOf(Duration source) {
    for (final part in _resolved.segments) {
      if (source < part.from) return part.start;
      if (source < part.to) return part.outputAt(source);
    }
    return _resolved.length;
  }

  Future<void> _save() async {
    while (_branch.revision != _saved) {
      final branch = _branch;
      try {
        await store.saveEdits(branch, over: _saved);
        _saved = branch.revision;
      } on TakeEditConflict {
        await _takeTheirs(branch);
        break;
      } on Exception catch (error) {
        _message = "$error";
        break;
      }
    }
    _saving = null;
    _followPreview();
    _notify();
  }

  /// Shows the edits someone else saved, and remembers the last decision that
  /// was not saved, to make again.
  Future<void> _takeTheirs(TakeBranch mine) async {
    final lost = mine.steps.lastOrNull;
    try {
      final theirs = await store.open(mine.take);
      if (_disposed || _opened?.take.id != mine.take) return;
      _show(theirs);
      _lost = lost;
      _message =
          "Someone else edited this take. Their edits are shown and your last "
          "change was not saved";
    } on Exception catch (error) {
      _message = "$error";
    }
  }

  /// Makes the decision that was not saved again, on top of the edits of
  /// someone else.
  void repeatLostEdit() {
    final lost = _lost;
    _lost = null;
    if (lost != null) edit(lost);
  }

  TrimTake get _trim =>
      _branch.edits.whereType<TrimTake>().lastOrNull ??
      TrimTake(Duration.zero, _opened!.take.length);

  /// Has the take start at the playhead, or end there.
  void trimToPlayhead({required bool start}) {
    if (_opened == null || _resolved.segments.isEmpty) return;
    final at = _playhead >= _resolved.length
        ? _resolved.segments.last.to
        : _sourceTime;
    final trim = _trim;
    final (from, to) = start ? (at, trim.to) : (trim.from, at);
    if (to <= from) return _say("That would leave nothing of the take");
    edit([TrimTake(from, to)]);
  }

  /// Leaves the selected visit out, or the selected outcome.
  void removeSelected() {
    if (_opened == null) return;
    if (_outcome case final outcome?) return edit([DropOutcome(outcome)]);
    if (_visit case final visit?) return edit([CutVisit(visit)]);
  }

  /// Has the whole visit [visit] last [length].
  ///
  /// Throws a [FormatException] for a length of nothing.
  void retime(String visit, Duration length) =>
      edit([RetimeVisit(visit, length)]);

  /// Has the selected outcome happen at the playhead.
  void moveSelectedOutcome() {
    final outcome = _outcome;
    if (_opened == null || outcome == null) return;
    edit([MoveOutcome(outcome, _sourceTime)]);
  }

  /// The fields of the results of the open take, by operation, which an
  /// editor can approve to share.
  Map<String, Set<String>> get fields {
    final fields = <String, Set<String>>{};
    for (final outcome in _opened!.take.outcomes.values) {
      if (!PublicTake.canShare(outcome.operation)) continue;
      (fields[outcome.operation] ??= {}).addAll(outcome.result.keys);
    }
    return fields;
  }

  /// What the deck calls the values of the results, such as the name of the
  /// player behind an id, before and after the edits.
  Map<String, String> get _names => {
    for (final outcome in [
      ..._opened!.take.outcomes.values,
      for (final outcome in _resolved.outcomes) outcome.record,
    ])
      for (final field in outcome.fields(deck))
        if (field is StudioChoice)
          if (outcome.result[field.name] case final String value)
            value: ?field.choices[value],
  };

  PublicTake _public(TakeDisclosure disclosure) =>
      PublicTake(_resolved, disclosure, _names);

  /// Why the open take cannot be shared under [disclosure], as lines for the
  /// editor; none when it can.
  List<String> blockersOf(TakeDisclosure disclosure) => [
    if (_opened!.isDamaged)
      "Part of the recording is damaged, so it cannot be shared as whole",
    if (_resolved.segments.isEmpty) "The edits leave nothing to share",
    for (final conflict in _resolved.conflicts) "Settle: ${conflict.message}",
    if (_resolved.conflicts.isEmpty) ..._public(disclosure).leaks,
  ];

  /// Saves what [disclosure] approves of the open take to a file the editor
  /// picks. Returns whether it was saved.
  Future<bool> export(TakeDisclosure disclosure) async {
    if (blockersOf(disclosure).firstOrNull case final blocker?) {
      _say(blocker);
      return false;
    }
    try {
      final path = await exporter("take.json", _public(disclosure).encode());
      if (path == null) return false;
      _say("Saved $path");
      return true;
    } on Exception catch (error) {
      _say("The take was not saved: $error");
      return false;
    }
  }

  /// Stops and waits for the edits to be saved, then lets go.
  Future<void> end() async {
    _stop();
    await _saving;
    await _closePreview();
    await _pinnedAudio?.dispose();
    _pinnedAudio = null;
    if (!_disposed) dispose();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
