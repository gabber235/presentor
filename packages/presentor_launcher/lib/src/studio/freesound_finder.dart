import "dart:async";

import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_freesound.dart";
import "package:presentor_launcher/src/studio/studio_freesound_preview.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio/studio_sound_ideas.dart";

/// How the Freesound search lets a result be heard: [play] starts the
/// audio file at a path from a time in it for a length, as loud as `sound`,
/// what is known of it, calls for, and returns once it sounds. [stream] does
/// so for audio that is still coming in, from its first byte. Both give how
/// long the talk plays before and after it. [stop] ends
/// either and lets go of the file, and [peaks] reads how loud a number of
/// equal parts of a file are, from 0 to 1, or null when it cannot.
typedef FreesoundPlayer = ({
  Future<TalkAround> Function(
    String path,
    Duration from,
    Duration length,
    StudioSound? sound,
  )
  play,
  Future<TalkAround> Function(
    Stream<Uint8List> bytes,
    Duration length,
    StudioSound? sound,
  )
  stream,
  Future<void> Function() stop,
  Future<List<double>?> Function(String path, int count) peaks,
});

/// The least of a result that is left to hear after a jump to its end.
final _leastHeard = 100.ms;

/// The Freesound search of a studio while it is open: the API key it asks
/// with, what it found for [words], and the one result that is heard or
/// added.
///
/// It sends nothing until [search] is called. The sounds the words call for,
/// such as those of words that say what happens on a slide, are offered as
/// [ideas] to search for next, and searched for when one is chosen.
///
/// A long result is heard while it still comes in, a short one once it is
/// measured. It keeps one preview at a time, which adding the same result
/// uses again, and deletes it when it is disposed.
class FreesoundFinder extends ChangeNotifier {
  /// Searches [freesound]. An added sound goes through [onAdd] with the path
  /// of its temporary file. With a [player] a result can be heard.
  /// [ideas] names sounds for what is typed.
  FreesoundFinder(
    this.freesound, {
    required this.onAdd,
    this.player,
    SoundIdeas? ideas,
  }) : _ideasOf = ideas;

  final SoundIdeas? _ideasOf;

  /// What is searched.
  final Freesound freesound;

  /// Keeps an added sound; its temporary file is deleted once this ends.
  final Future<void> Function(StudioSound sound, String path) onAdd;

  /// Plays a result, or null where the studio cannot play a file.
  final FreesoundPlayer? player;

  FreesoundKeyStore? get _store => switch (freesound.transport) {
    final FreesoundKeyStore store => store,
    _ => null,
  };

  Future<void>? _keyRead;
  bool _readingKey = false;
  String? _saved;
  String? _keyProblem;

  String _typed = "";

  /// Counts the searches; the answer to an older one is dropped.
  int _asks = 0;
  final _waves = <int, Future<List<double>?>>{};
  String? _words;
  FreesoundLength _length = FreesoundLength.any;
  List<FreesoundHit> _hits = const [];

  /// What each chosen idea of [_words] found.
  final _found = <String, List<FreesoundHit>>{};
  List<String> _ideas = const [];
  ({String words, List<String> ideas})? _thought;
  String? _idea;
  FreesoundHit? _liked;
  List<FreesoundHit> _alike = const [];
  String? _problem;
  bool _searching = false;
  int? _adding;
  bool _savingKey = false;
  bool _disposed = false;

  /// One step at a time: a download, a start, a stop and an add never
  /// overlap, so there is one temporary file and one sound at most.
  Future<void> _steps = Future.value();

  /// Counts what the presenter asked last; a step of an older turn stops.
  int _turn = 0;
  FreesoundPreview? _preview;
  FreesoundPart? _part;
  ({int id, String path})? _temp;
  Future<StudioSound>? _measured;
  int? _listening;
  int? _heard;
  Duration _from = Duration.zero;
  Duration _lead = Duration.zero;
  List<double>? _peaks;
  bool _sounding = false;
  Timer? _end;

  /// Whether a key can be saved here.
  bool get storesKey => _store != null;

  /// Whether the key saved on this device is used, over the environment's.
  bool get usesSavedKey => _saved != null;

  /// Whether there is a key to search with.
  bool get keyed => _saved != null || freesound.transport.apiKey != null;

  /// Whether the saved key is still being read.
  bool get readingKey => _readingKey;

  /// Why the key could not be read, saved or removed, or null.
  String? get keyProblem => _keyProblem;

  /// The words of the last search, or null before the first.
  String? get words => _words;

  /// Whether [text] could be searched for and was not yet.
  bool awaits(String text) =>
      keyed && text.trim().isNotEmpty && text.trim() != _words;

  /// How long a result may be.
  FreesoundLength get length => _length;

  /// What is on show, best first: the sounds like [liked], or those of the
  /// chosen [idea], or else what the last search found.
  List<FreesoundHit> get hits => _liked != null
      ? _alike
      : _idea != null
      ? _found[_idea] ?? const []
      : _hits;

  /// Other sounds to search for, made of the last words on this device.
  /// Nothing is sent for one until it is chosen ([choose]).
  List<String> get ideas => _ideas;

  /// The one of [ideas] whose results are on show, or null for all.
  String? get idea => _idea;

  /// The result whose likes are on show, or null.
  FreesoundHit? get liked => _liked;

  /// Why the last search, preview or add did not work, or null.
  String? get problem => _problem;

  /// Whether a search is going.
  bool get searching => _searching;

  /// How loud the parts of [hit] are, from 0 to 1, before it was heard, or
  /// null when that is not known.
  Future<List<double>?> waveOf(FreesoundHit hit) =>
      _waves.putIfAbsent(hit.id, () => freesound.wave(hit));

  /// The id of the result being added, or null.
  int? get adding => _adding;

  /// The id of the result asked to be heard, or null.
  int? get listening => _listening;

  /// The id of the result that sounds, once its preview is there.
  int? get heard => _heard;

  /// Where in the result asked to be heard its sound starts.
  Duration get from => _listening == null ? Duration.zero : _from;

  /// How long after [heard] its sound starts, as when the talk plays first.
  Duration get lead => _heard == null ? Duration.zero : _lead;

  /// Tells one press to listen from the next, also of the same result.
  int get turn => _turn;

  /// How long [hit] sounds when it starts at [from].
  Duration heardOf(FreesoundHit hit, Duration from) => hit.length - from;

  /// How loud the parts of the result asked to be heard are, from 0 to 1,
  /// or null until its preview is there.
  List<double>? get peaks => _peaks;

  /// Whether an add or a key change is going.
  bool get busy => _adding != null || _savingKey;

  void _changed([VoidCallback? change]) {
    if (_disposed) return;
    change?.call();
    notifyListeners();
  }

  /// Reads the saved key, once, without contacting Freesound.
  Future<void> readKey() => _keyRead ??= _readKey();

  /// Reads the saved key again, as after another search changed it.
  Future<void> reloadKey() => _keyRead = _readKey();

  Future<void> _readKey() async {
    final store = _store;
    if (store == null) return;
    _readingKey = true;
    _keyProblem = null;
    try {
      final key = (await store.readKey())?.trim() ?? "";
      _saved = key.isEmpty ? null : key;
    } on Object {
      _keyProblem = "Unlock your system’s secure storage and try again";
    }
    _changed(() => _readingKey = false);
  }

  /// Saves [value] as the key for every Presentor project on this device;
  /// false, with [keyProblem], when it could not.
  Future<bool> saveKey(String value) async {
    final key = value.trim();
    if (key.isEmpty || RegExp("[^!-~]").hasMatch(key)) {
      _changed(() => _keyProblem = "Enter an API key without spaces");
      return false;
    }
    return _changeKey(
      key,
      (store) => store.saveKey(key),
      "Could not save the key. Unlock secure storage and try again",
    );
  }

  /// Forgets the saved key; false, with [keyProblem], when it could not.
  Future<bool> removeKey() => _changeKey(
    null,
    (store) => store.removeKey(),
    "Could not remove the key. Unlock secure storage and try again",
  );

  Future<bool> _changeKey(
    String? key,
    Future<void> Function(FreesoundKeyStore store) write,
    String problem,
  ) async {
    final store = _store;
    if (store == null || busy) return false;
    _changed(() {
      _savingKey = true;
      _keyProblem = null;
    });
    try {
      await write(store);
      _saved = key;
      _forget();
    } on FreesoundFailure catch (failure) {
      _keyProblem = failure.message;
    } on Object {
      _keyProblem = problem;
    }
    _changed(() => _savingKey = false);
    return _keyProblem == null;
  }

  void _forget() {
    _asks++;
    _searching = false;
    _words = null;
    _hits = const [];
    _problem = null;
    _clearIdeas();
  }

  void _clearIdeas() {
    _found.clear();
    _ideas = const [];
    _idea = null;
    _liked = null;
    _alike = const [];
  }

  /// Takes [text] as the words a search would be for, without searching.
  /// What was found for other words is forgotten.
  void type(String text) {
    final words = text.trim();
    if (words == _typed || _disposed) return;
    _typed = words;
    if (words == _words) return;
    _changed(_forget);
    unawaited(silence());
  }

  /// Searches for [query] and nothing else, which is when it is sent to
  /// Freesound.
  Future<void> search(String query) async {
    final words = query.trim();
    if (words.isEmpty) return;
    _typed = words;
    final ask = ++_asks;
    await readKey();
    if (_disposed || ask != _asks) return;
    if (!keyed || _savingKey) return _changed();
    _changed(() {
      _searching = true;
      _words = words;
      _problem = null;
    });
    var hits = const <FreesoundHit>[];
    String? problem;
    try {
      hits = await freesound.search(words, savedKey: _saved, length: _length);
    } on FreesoundFailure catch (failure) {
      problem = failure.message;
    }
    if (_disposed || ask != _asks) return;
    _waves.clear();
    _changed(() {
      _searching = false;
      _clearIdeas();
      _hits = hits;
      _problem = problem;
    });
    await _silenceGone();
    if (problem != null) return;
    final ideas = await _think(words);
    if (_disposed || ask != _asks || ideas.isEmpty) return;
    _changed(() => _ideas = ideas);
  }

  /// The fewest letters of a word that is searched for alone.
  static const _word = 3;

  /// The sounds [words] call for: those the system names, or else, for more
  /// words than one, each of them alone.
  Future<List<String>> _think(String words) async {
    if (_thought case final thought? when thought.words == words) {
      return thought.ideas;
    }
    final typed = words.toLowerCase();
    final named =
        await _ideasOf?.call(Freesound.asked(words)) ?? const <String>[];
    final parts = typed.split(RegExp(r"\s+"));
    final ideas = [
      for (final idea
          in named.isEmpty && parts.length > 1
              ? parts.where((part) => part.length >= _word).toSet()
              : named)
        if (idea != typed) idea,
    ].take(5).toList();
    _thought = (words: words, ideas: ideas);
    return ideas;
  }

  Future<void> _silenceGone() async {
    if (_listening == null || hits.any((hit) => hit.id == _listening)) return;
    await silence();
  }

  /// Shows only what [idea] of [ideas] finds, or everything again for null.
  Future<void> choose(String? idea) => _show(() async {
    if (idea != null && !_found.containsKey(idea)) {
      final hits = await freesound.search(
        idea,
        savedKey: _saved,
        length: _length,
      );
      return () {
        _found[idea] = hits;
        _idea = idea;
        _liked = null;
      };
    }
    return () {
      _idea = idea;
      _liked = null;
    };
  });

  /// Shows the sounds that sound like [hit], or for null what was on show
  /// before.
  Future<void> like(FreesoundHit? hit) => _show(() async {
    if (hit == null) return () => _liked = null;
    final alike = await freesound.similar(
      hit,
      savedKey: _saved,
      length: _length,
    );
    return () {
      _alike = alike;
      _liked = hit;
    };
  });

  Future<void> _show(Future<VoidCallback> Function() find) async {
    if (busy || _disposed) return;
    final ask = ++_asks;
    _changed(() {
      _searching = true;
      _problem = null;
    });
    VoidCallback? show;
    String? problem;
    try {
      show = await find();
    } on FreesoundFailure catch (failure) {
      problem = failure.message;
    }
    if (_disposed || ask != _asks) return;
    _changed(() {
      _searching = false;
      _problem = problem;
      show?.call();
    });
    await _silenceGone();
  }

  /// Keeps the results to [length], and runs the last search again with it.
  Future<void> limit(FreesoundLength length) async {
    if (length == _length || busy) return;
    _changed(() => _length = length);
    if (_words case final words?) await search(words);
  }

  /// Plays [hit], or stops it when it is the one playing. With [from] it
  /// plays from there on instead, also when it plays already.
  void listen(FreesoundHit hit, {Duration? from}) {
    final player = this.player;
    if (player == null || busy) return;
    final turn = _nextTurn();
    _letGoOfOther(hit);
    final stops = from == null && _listening == hit.id;
    final last = hit.length - _leastHeard;
    final start = switch (from) {
      final from? when from > Duration.zero && last > Duration.zero =>
        from < last ? from : last,
      _ => Duration.zero,
    };
    _changed(() {
      _listening = stops ? null : hit.id;
      _heard = null;
      _from = start;
      if (_temp?.id != hit.id) _peaks = null;
      _problem = null;
    });
    unawaited(
      _step(() async {
        await _stop();
        if (stops || turn != _turn) return;
        try {
          final length = heardOf(hit, start);
          final TalkAround talk;
          if (_streams(hit)) {
            final preview = _previewOf(hit);
            unawaited(_readPeaksLater(player, preview, turn));
            _sounding = true;
            final part = _part = preview.from(
              start.inMicroseconds / hit.length.inMicroseconds,
            );
            talk = await player.stream(part.bytes, length, hit.expected);
          } else {
            final path = await _downloaded(hit);
            final sound = await _soundOf(hit, path)
                .then<StudioSound?>((sound) => sound)
                .onError<Object>((_, _) => null);
            if (turn != _turn) return;
            if (_peaks == null) unawaited(_readPeaks(player, path, turn));
            _sounding = true;
            talk = await player.play(path, start, length, sound);
          }
          if (turn != _turn) return;
          _changed(() {
            _heard = hit.id;
            _lead = talk.lead;
          });
          _end = Timer(talk.lead + length + talk.tail, () {
            if (turn != _turn) return;
            _changed(() => _listening = _heard = null);
            unawaited(_step(_stop));
          });
        } on Object catch (error) {
          if (turn != _turn) return;
          _sounding = false;
          _changed(() {
            _listening = null;
            _problem = error is FreesoundFailure
                ? error.message
                : "That preview could not be played";
          });
        }
      }),
    );
  }

  /// The longest result that is measured before it is heard: all of it comes
  /// in at once, and Freesound's loudness says little of so short a sound.
  static final _brief = 3.seconds;

  /// Whether [hit] is heard while its preview comes in.
  bool _streams(FreesoundHit hit) =>
      hit.length > _brief &&
      hit.loudness != null &&
      _temp?.id != hit.id &&
      !(_preview?.hit.id == hit.id && _preview!.arrived);

  /// Reads the peaks of [preview] once it is whole, for a result Freesound
  /// drew no waveform of.
  Future<void> _readPeaksLater(
    FreesoundPlayer player,
    FreesoundPreview preview,
    int turn,
  ) async {
    if (preview.hit.wave != null) return;
    try {
      await preview.whole;
    } on FreesoundFailure {
      return;
    }
    await _step(() async {
      if (turn != _turn) return;
      final path = await _downloaded(preview.hit);
      unawaited(_readPeaks(player, path, turn));
    });
  }

  Future<void> _readPeaks(FreesoundPlayer player, String path, int turn) async {
    final peaks = await player.peaks(path, 96).onError<Object>((_, _) => null);
    if (turn == _turn) _changed(() => _peaks = peaks);
  }

  /// Stops the result that is heard.
  Future<void> silence() {
    _nextTurn();
    if (_listening != null) _changed(() => _listening = _heard = null);
    return _step(_stop);
  }

  /// Forgets the result that is heard without stopping the studio's audio,
  /// which plays something else by now.
  void playedOver() {
    if (_listening == null) return;
    _nextTurn();
    _end?.cancel();
    _sounding = false;
    _changed(() => _listening = _heard = null);
  }

  /// Adds [hit] through [onAdd] and gives the sound it became, or null,
  /// with [problem], when that did not work.
  Future<StudioSound?> add(FreesoundHit hit) async {
    if (busy || _disposed) return null;
    _changed(() {
      _adding = hit.id;
      _problem = null;
    });
    _letGoOfOther(hit);
    await silence();
    StudioSound? added;
    await _step(() async {
      try {
        final path = await _downloaded(hit);
        final sound = await _soundOf(hit, path);
        await onAdd(sound, path);
        added = sound;
      } on FreesoundFailure catch (failure) {
        _problem = failure.message;
      } on Object catch (error) {
        debugPrint("studio: cannot add a Freesound result: $error");
        _problem = "The sound could not be added";
      } finally {
        await _dropTemp();
      }
    });
    _changed(() => _adding = null);
    return added;
  }

  /// Starts another turn. What an older one still waits to hear ends here,
  /// as the steps after it would wait for it too.
  int _nextTurn() {
    _part?.end(
      _heard == null ? const FreesoundFailure("The preview was stopped") : null,
    );
    _part = null;
    return ++_turn;
  }

  Future<void> _step(Future<void> Function() work) =>
      _steps = _steps.then((_) => work()).onError<Object>((_, _) {});

  Future<void> _stop() async {
    _end?.cancel();
    if (!_sounding) return;
    _sounding = false;
    await player?.stop();
  }

  Future<void> _dropTemp() async {
    final temp = _temp;
    _temp = null;
    _measured = null;
    if (temp != null) await freesound.transport.discard(temp.path);
  }

  /// The download of [hit] at [path], measured once for hearing and adding.
  Future<StudioSound> _soundOf(FreesoundHit hit, String path) async {
    try {
      return await (_measured ??= freesound.measure(hit, path));
    } on FreesoundFailure {
      _measured = null;
      rethrow;
    }
  }

  Future<String> _downloaded(FreesoundHit hit) async {
    if (_temp case (:final id, :final path) when id == hit.id) return path;
    await _dropTemp();
    final path = await freesound.download(_previewOf(hit));
    _temp = (id: hit.id, path: path);
    _preview = null;
    return path;
  }

  FreesoundPreview _previewOf(FreesoundHit hit) {
    _letGoOfOther(hit);
    if (_preview case final preview? when !preview.failed) return preview;
    return _preview = FreesoundPreview(freesound.transport, hit);
  }

  /// Stops fetching the preview of any result but [hit], so what is asked
  /// for now does not wait for it.
  void _letGoOfOther(FreesoundHit? hit) {
    if (_preview == null || _preview?.hit.id == hit?.id) return;
    _preview?.cancel();
    _preview = null;
  }

  @override
  void dispose() {
    _disposed = true;
    _nextTurn();
    _end?.cancel();
    _letGoOfOther(null);
    unawaited(
      _step(() async {
        await _stop();
        await _dropTemp();
      }),
    );
    super.dispose();
  }
}
