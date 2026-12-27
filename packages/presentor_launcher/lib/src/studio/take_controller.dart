import "dart:async";

import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";
import "package:presentor/takes.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio/take_edit_queue.dart";
import "package:presentor_launcher/src/studio/take_preview.dart";
import "package:presentor_launcher/src/studio/take_store.dart";

/// What an editor did to a take that was not saved, since someone else saved
/// their own edits first: both sides, to choose between.
@immutable
class LostTakeEdits {
  /// Holds [mine] against [theirs], which are kept now.
  const LostTakeEdits({
    required this.mine,
    required this.theirs,
    required this.replay,
  });

  /// What was not saved.
  final TakeBranchChange mine;

  /// What the other editor did meanwhile.
  final TakeBranchChange theirs;

  /// Their version with what can be done again of [mine], or null when
  /// nothing can: an undo of a step they built on since.
  final TakeBranch? replay;

  /// Whether both decided about the same thing, so doing [mine] again takes
  /// the place of what they did.
  bool get overwrites => mine.overlaps(theirs);
}

/// Everything of the take that is open, let go of as a whole.
class _OpenTake {
  _OpenTake(
    this.stored, {
    required this.edits,
    required this.play,
    required this.places,
    required this.warnings,
    required this.pinnedAudio,
    required this.preview,
    required this.placeSound,
  }) {
    resolve();
  }

  final StoredTake stored;
  final TakeEditQueue edits;
  final Playthrough play;
  final Map<String, PresentationPosition> places;
  final List<String> warnings;

  /// Plays the sounds pinned beside the take, or null where it has none.
  final StudioAudio? pinnedAudio;
  final TakePreview? preview;
  final List<PlacedClip> Function(ResolvedTake take) placeSound;

  late final original = ResolvedTake(take);
  late ResolvedTake resolved;
  late TakeTraversal traversal;
  List<ClipMix>? _recorded;
  List<PlacedClip>? _placed;
  LostTakeEdits? lost;
  Duration playhead = Duration.zero;
  String? visit;
  String? outcome;
  TakeRecord? last;

  PerformanceTake get take => stored.take;

  /// Whether leaving the take now would lose edits.
  bool get isUnsettled => !edits.isSaved || lost != null;

  /// Applies the edits, and lets go of a selection they left out.
  void resolve() {
    resolved = ResolvedTake(take, edits.branch.edits.toList());
    traversal = TakeTraversal(resolved);
    _recorded = null;
    _placed = null;
    if (!resolved.outcomes.any((each) => each.id == outcome)) outcome = null;
    if (!resolved.segments.any((part) => part.visit.id == visit)) visit = null;
  }

  List<ClipMix> soundFrom(Duration from) {
    if (!resolved.hasRecordedSound) {
      return (_placed ??= placeSound(resolved)).mixFrom(from);
    }
    return [
      for (final mix in _recorded ??= resolved.recordedMix(
        includeSecrets: false,
      ))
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

  void land(Duration time) {
    playhead = time < Duration.zero
        ? Duration.zero
        : time > resolved.length
        ? resolved.length
        : time;
    traversal.land(playhead);
    last = null;
  }

  Duration get sourceTime =>
      resolved.segmentAt(playhead)?.sourceAt(playhead) ?? Duration.zero;

  Duration outputOf(Duration source) {
    for (final part in resolved.segments) {
      if (source < part.from) return part.start;
      if (source < part.to) return part.outputAt(source);
    }
    return resolved.length;
  }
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

  List<TakeEntry> _entries = const [];
  Timer? _recordings;
  _OpenTake? _open;
  bool _waiting = false;
  bool _playing = false;
  bool _preparing = false;
  bool _asksToSettle = false;
  String? _message;
  int _playRequest = 0;
  int _opening = 0;
  bool _disposed = false;

  StudioAudio get _output => _open?.pinnedAudio ?? audio;

  /// Every take, newest first.
  List<TakeEntry> get entries => _entries;

  /// The take that is open, or null.
  StoredTake? get opened => _open?.stored;

  /// The edits of the open take.
  TakeBranch get branch => _open!.edits.branch;

  /// The open take as it was performed.
  ResolvedTake get original => _open!.original;

  /// The open take with its edits.
  ResolvedTake get resolved => _open!.resolved;

  /// The play that shows the slides of the open take, with the times the
  /// talk had when it was recorded.
  Playthrough get play => _open!.play;

  /// Whether a preview must use the recorded source instead of this binary.
  bool get requiresPinnedPreview => opened?.currentDefinition == false;

  /// The pictures of the open take by its archived code, when
  /// [requiresPinnedPreview] and this computer can draw them.
  TakePreview? get preview => _open?.preview;

  /// What makes the open take look or sound different from the performance.
  List<String> get warnings => _open?.warnings ?? const [];

  /// Where the open take stands on its output clock.
  Duration get playhead => _open?.playhead ?? Duration.zero;

  /// Whether the open take plays.
  bool get playing => _playing;

  /// Whether the take waits for its sound to load or its pictures to be
  /// drawn.
  bool get preparing => _playing && (_preparing || _waiting);

  /// The id of the selected visit, or null.
  String? get selectedVisit => _open?.visit;

  /// The id of the selected outcome, or null.
  String? get selectedOutcome => _open?.outcome;

  /// What went wrong last or was done, for the editor, or null.
  String? get message => _message;

  /// What came by last while playing, or null after a landing.
  TakeRecord? get last => _open?.last;

  /// The edits that gave way to those of someone else, until the editor
  /// chose ([repeatLostEdit], [discardEdits]), or null.
  LostTakeEdits? get lost => _open?.lost;

  /// Why the edits of the open take are not on disk, or null while nothing
  /// went wrong. They are kept until they are saved ([retrySave]) or the
  /// editor lets go of them ([discardEdits]).
  String? get saveProblem => _open?.edits.problem;

  /// Whether every edit is on disk.
  bool get isSaved => _open?.edits.isSaved ?? true;

  /// Whether the editor wanted to leave the open take while its edits were
  /// not settled ([settle]), so it should show.
  bool get asksToSettle => _asksToSettle && (_open?.isUnsettled ?? false);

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
      if (_disposed) return;
      _recordings?.cancel();
      final active = _entries.where((entry) => entry.isRecording).toList();
      if (active.isNotEmpty) {
        _recordings = Timer.periodic(2.seconds, (timer) {
          if (active.every((entry) => store.isWriting(entry.id))) return;
          timer.cancel();
          unawaited(refresh());
        });
      }
    } on Exception catch (error) {
      _message = "$error";
    }
    _notify();
  }

  /// Opens the take [id] at its start, once the edits of the one before are
  /// settled. An edit made while it is read keeps the take that is open.
  Future<void> open(String id) async {
    final opening = ++_opening;
    while (await settle() && opening == _opening) {
      final before = _open?.edits.branch;
      final StoredTake stored;
      try {
        stored = await store.open(id);
      } on Exception catch (error) {
        return _say("$error");
      }
      if (_disposed || opening != _opening) return;
      if (identical(before, _open?.edits.branch)) {
        _show(stored);
        final entry = _entries.where((entry) => entry.id == id).firstOrNull;
        return entry?.isRecording ?? false ? refresh() : null;
      }
      if (opened?.take.id == id) return;
    }
  }

  void _show(StoredTake stored) {
    _stop();
    final before = _open;
    final take = stored.take;
    final places = {
      for (final stage in timeline().stages)
        stage.key: PresentationPosition(stage.slide, stage.index),
    };
    late final _OpenTake open;
    open = _open = _OpenTake(
      stored,
      edits: TakeEditQueue(
        store,
        stored.branch,
        onChanged: () {
          if (!identical(_open, open)) return;
          _followPreview();
          _notify();
        },
        onConflict: () => _takeTheirs(open),
      ),
      play: Playthrough(deck.slides, overrides: take.manifest.played),
      places: places,
      warnings: _warningsOf(stored, places),
      pinnedAudio: switch ((audio, stored.audioFolders)) {
        (final TakeAudioOutput output, final folders?) => output.forFolders(
          folders,
        ),
        _ => null,
      },
      preview: stored.currentDefinition ? null : _previewOf(stored),
      placeSound: (resolved) =>
          resolved.placeSound(kinds: timeline().kinds, library: library()),
    );
    unawaited(_release(before));
    _message = null;
    open.land(Duration.zero);
    _followPreview();
    _notify();
  }

  TakePreview? _previewOf(StoredTake stored) {
    final renderer = previews?.call(stored);
    if (renderer == null) return null;
    return TakePreview(renderer)..addListener(_onPreview);
  }

  /// Shows no take any more.
  Future<void> _letGo() {
    final open = _open;
    _open = null;
    return _release(open);
  }

  /// Lets go of the pictures and the loaded sounds of [open].
  Future<void> _release(_OpenTake? open) async {
    open?.preview?.removeListener(_onPreview);
    await Future.wait([?open?.preview?.close(), ?open?.pinnedAudio?.dispose()]);
  }

  /// Has the preview draw the edits on disk. While they are being saved it
  /// keeps none of the pictures from before them.
  void _followPreview() {
    final open = _open;
    if (open == null) return;
    open.preview
      ?..follow(
        revision: isSaved ? open.edits.branch.revision : null,
        length: open.resolved.length,
        blocker: !open.take.isClosed || open.stored.isDamaged
            ? "This recording is incomplete or damaged, so its recorded "
                  "slides cannot be drawn"
            : open.resolved.segments.isEmpty
            ? "The edits leave nothing to show"
            : open.resolved.conflicts.isNotEmpty
            ? "Settle the conflicts to see the recorded slides"
            : null,
      )
      ..want(open.playhead);
  }

  void _onPreview() {
    final preview = this.preview!;
    if (_playing && _waiting) {
      if (preview.readyAt(playhead)) {
        _start();
      } else if (preview.problem case final problem?) {
        _stop();
        _message = problem;
      }
    }
    _notify();
  }

  List<String> _warningsOf(
    StoredTake stored,
    Map<String, PresentationPosition> places,
  ) {
    final take = stored.take;
    final gone = {
      for (final visit in take.visits)
        if (!places.containsKey(visit.key)) visit.key,
    };
    final sounds = library().sounds.keys.toSet();
    final missing = take.manifest.library
        .where((hash) => !sounds.contains(hash))
        .length;
    return [
      for (final problem in stored.problems) "$problem",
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

  /// Saves the edits of the open take, and says whether nothing of them is
  /// left to decide. When it is not, the take stays open and [asksToSettle],
  /// with [saveProblem] or [lost] to settle.
  Future<bool> settle() async {
    await _open?.edits.save();
    if (_disposed) return false;
    _asksToSettle = _open?.isUnsettled ?? false;
    if (_asksToSettle) _notify();
    return !_asksToSettle;
  }

  /// Saves the edits once more after a [saveProblem].
  void retrySave() {
    unawaited(_open?.edits.save());
    _notify();
  }

  /// Lets go of the edits that were not saved: the take is as it is on disk.
  void discardEdits() {
    final open = _open;
    if (open == null) return;
    open.lost = null;
    if (open.edits.isSaved) return _notify();
    _stop();
    final source = open.sourceTime;
    open.edits.discard();
    open.resolve();
    open.land(open.outputOf(source));
    _followPreview();
    _notify();
  }

  /// Closes the open take, once its edits are settled ([settle]).
  Future<void> close() async {
    final opening = ++_opening;
    _stop();
    if (!await settle() || opening != _opening) return;
    _message = null;
    final gone = _letGo();
    _notify();
    await gone;
  }

  /// Removes the take [id] for good, with its edits.
  Future<void> remove(String id) async {
    if (_open case final open? when open.take.id == id) {
      _opening++;
      _stop();
      await open.edits.idle;
      await _letGo();
    }
    try {
      await store.delete(id);
    } on Exception catch (error) {
      _message = "$error";
    }
    await refresh();
  }

  /// The slide, stage and time that play at [at], or null for a stage the
  /// talk does not have any more or a take with nothing to play.
  ({PresentationPosition position, Duration time})? shownAt(Duration at) {
    final open = _open!;
    final shown = open.resolved.shownAt(at);
    final place = open.places[shown?.visit.key];
    if (shown == null || place == null) return null;
    return (position: place, time: shown.within.onFrame);
  }

  /// Goes to [time] without telling what lies between.
  void seek(Duration time) {
    final open = _open;
    if (open == null) return;
    open.land(time);
    open.preview?.want(open.playhead);
    if (_playing) _start();
    _notify();
  }

  /// Plays from the playhead once its picture is there.
  void _start() {
    final request = ++_playRequest;
    _waiting = requiresPinnedPreview && !(preview?.readyAt(playhead) ?? true);
    if (!_waiting) return unawaited(_sound(request));
    _preparing = false;
    preview!.want(playhead);
    unawaited(_output.stop());
  }

  /// Goes [count] frames on.
  void stepFrame(int count) => seek(playhead.onFrame + 1.frames * count);

  /// Goes to the start of the next visit, or of this one or the one before.
  void jumpVisit({required bool forward}) {
    final open = _open;
    if (open == null) return;
    final starts = [for (final part in open.resolved.segments) part.start];
    seek(
      forward
          ? starts.firstWhere(
              (start) => start > open.playhead,
              orElse: () => open.resolved.length,
            )
          : starts.lastWhere(
              (start) => start < open.playhead,
              orElse: () => Duration.zero,
            ),
    );
  }

  /// Plays from the playhead, or stops.
  void togglePlay() {
    final open = _open;
    if (open == null || open.resolved.segments.isEmpty) return;
    if (_playing) {
      _stop();
      return _notify();
    }
    if (open.playhead >= open.resolved.length) open.land(Duration.zero);
    if (open.preview case final preview?
        when preview.problem != null && !preview.readyAt(open.playhead)) {
      return _say(preview.problem);
    }
    _playing = true;
    _start();
    _notify();
  }

  /// Loads and starts the sound of the press [request], and does nothing any
  /// more once another took its place.
  Future<void> _sound(int request) async {
    _preparing = true;
    try {
      final silent = await _output.play(_open!.soundFrom(playhead));
      if (request != _playRequest) return;
      if (silent.isNotEmpty) {
        _message =
            "No audio for ${silent.map((s) => s.name).toSet().join(", ")}";
      }
    } on StateError catch (error) {
      if (request != _playRequest) return;
      _stop();
      _message = "${error.message} Trim the performance so fewer play at once.";
    } on Exception catch (error) {
      if (request != _playRequest) return;
      _message = "The sound does not play: $error";
    }
    _preparing = false;
    _notify();
  }

  void _stop() {
    if (!_playing) return;
    _playRequest++;
    _playing = false;
    _preparing = false;
    _waiting = false;
    unawaited(_output.stop());
  }

  /// Plays on by [elapsed].
  void advance(Duration elapsed) {
    final open = _open;
    if (open == null || !_playing || _preparing || _waiting) return;
    final to = open.playhead + elapsed;
    final ends = to >= open.resolved.length;
    open.playhead = ends ? open.resolved.length : to;
    final passed = open.traversal.advance(open.playhead);
    if (passed.isNotEmpty) open.last = passed.last.record;
    if (ends) {
      _stop();
    } else if (open.preview case final preview?) {
      preview.want(open.playhead, ahead: true);
      if (!preview.readyAt(open.playhead)) _start();
    }
    _notify();
  }

  /// What is heard of the open take from [from] on: the sound that was
  /// recorded, or for a take without any its clips on the cues it reached.
  List<ClipMix> soundFrom(Duration from) => _open!.soundFrom(from);

  /// Selects a visit or an outcome, or nothing.
  void select({String? visit, String? outcome}) {
    _open
      ?..visit = visit
      ..outcome = outcome;
    _notify();
  }

  /// Makes the decision [edits], one step to undo.
  void edit(List<TakeEdit> edits) => _change(branch.adding(edits));

  /// Undoes the last decision.
  void undo() => _change(branch.undo());

  /// Makes the decision undone last again.
  void redo() => _change(branch.redo());

  void _change(TakeBranch next) {
    final open = _open;
    if (open == null || next.revision == open.edits.branch.revision) return;
    if (open.lost != null) {
      return _say("First choose which edits to keep, yours or theirs");
    }
    _stop();
    final source = open.sourceTime;
    open.edits.change(next);
    _message = null;
    open.resolve();
    open.land(open.outputOf(source));
    _followPreview();
    _notify();
  }

  /// Shows the edits someone else saved in place of those of [mine], and
  /// keeps what they did not have to choose from.
  Future<void> _takeTheirs(_OpenTake mine) async {
    final theirs = await store.open(mine.take.id);
    if (_disposed || !identical(_open, mine)) return;
    final base = mine.edits.saved;
    final change = mine.edits.branch.since(base);
    _show(theirs);
    _open!.land(_open!.outputOf(mine.sourceTime));
    if (!change.isEmpty) {
      _open!.lost = LostTakeEdits(
        mine: change,
        theirs: theirs.branch.since(base),
        replay: theirs.branch.replaying(change),
      );
    }
    _notify();
  }

  /// Makes the edits that were not saved again, on top of those of someone
  /// else, as far as they can be. Nothing else is edited until the editor
  /// chose, so both are as they were then.
  void repeatLostEdit() {
    final open = _open;
    final replay = open?.lost?.replay;
    if (open == null || replay == null) return;
    open.lost = null;
    _change(replay);
  }

  /// Has the take start at the playhead, or end there.
  void trimToPlayhead({required bool start}) {
    final open = _open;
    if (open == null || open.resolved.segments.isEmpty) return;
    final at = open.playhead >= open.resolved.length
        ? open.resolved.segments.last.to
        : open.sourceTime;
    final trim =
        branch.edits.whereType<TrimTake>().lastOrNull ??
        TrimTake(Duration.zero, open.take.length);
    final (from, to) = start ? (at, trim.to) : (trim.from, at);
    if (to <= from) return _say("That would leave nothing of the performance");
    edit([TrimTake(from, to)]);
  }

  /// Leaves the selected visit out, or the selected outcome.
  void removeSelected() {
    if (selectedOutcome case final outcome?) {
      return edit([DropOutcome(outcome)]);
    }
    if (selectedVisit case final visit?) return edit([CutVisit(visit)]);
  }

  /// Has the whole visit [visit] last [length].
  ///
  /// Throws a [FormatException] for a length of nothing.
  void retime(String visit, Duration length) =>
      edit([RetimeVisit(visit, length)]);

  /// Has the selected outcome happen at the playhead.
  void moveSelectedOutcome() {
    if (selectedOutcome case final outcome?) {
      edit([MoveOutcome(outcome, _open!.sourceTime)]);
    }
  }

  /// Stops and waits for the edits to be saved, then lets go.
  Future<void> end() async {
    _opening++;
    _stop();
    await _open?.edits.save();
    if (saveProblem case final problem?) {
      debugPrint("studio: the edits of a performance were not saved: $problem");
    }
    await _letGo();
    if (!_disposed) dispose();
  }

  @override
  void dispose() {
    _recordings?.cancel();
    _disposed = true;
    super.dispose();
  }
}
