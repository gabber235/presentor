import "dart:async";
import "dart:convert";
import "dart:math";
import "dart:ui" as ui;

import "package:collection/collection.dart";
import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_freesound_preview.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio/studio_sound_ideas.dart";

export "package:presentor_launcher/src/studio/studio_freesound_io.dart"
    if (dart.library.js_interop) "package:presentor_launcher/src/studio/studio_freesound_none.dart"
    show platformFreesound;

/// A desktop credential shared by the current user's Presentor projects.
abstract interface class FreesoundKeyStore {
  /// Reads the saved credential without contacting Freesound.
  Future<String?> readKey();

  /// Stores a replacement in the operating system credential store.
  Future<void> saveKey(String value);

  /// Forgets the saved credential, leaving the environment untouched.
  Future<void> removeKey();
}

/// What the Freesound search needs of the machine it runs on: the
/// presenter's API key, HTTPS and a place for a file until it is saved.
abstract interface class FreesoundTransport {
  /// An optional key supplied by the launching environment.
  String? get apiKey;

  /// The body of [uri], fetched over HTTPS with [headers] and without
  /// following a redirect.
  ///
  /// Throws a [FreesoundFailure] when the answer is no success or is
  /// larger than [maxBytes].
  Future<Uint8List> get(
    Uri uri, {
    required int maxBytes,
    Map<String, String> headers = const {},
  });

  /// The file at [uri] from byte [from] on, piece by piece as it comes in,
  /// fetched as [get] fetches, with the size of the whole file when the
  /// answer says so.
  ///
  /// It fails as [get] does, also while the bytes come in.
  Future<({int? size, Stream<Uint8List> bytes})> open(
    Uri uri, {
    required int maxBytes,
    int from = 0,
  });

  /// Writes [bytes] to a temporary file called [name] and gives its path.
  Future<String> writeTemp(String name, List<int> bytes);

  /// Deletes the temporary file at [path].
  Future<void> discard(String path);
}

/// Why a Freesound search or download did not work, in words to show.
class FreesoundFailure implements Exception {
  /// A failure that reads as [message].
  const FreesoundFailure(this.message);

  /// [error] in words to show.
  factory FreesoundFailure.of(Object error) => switch (error) {
    final FreesoundFailure failure => failure,
    FormatException() => const FreesoundFailure(
      "Freesound gave an answer that does not read",
    ),
    _ => const FreesoundFailure("Freesound could not be reached"),
  };

  /// What went wrong.
  final String message;

  @override
  String toString() => message;
}

/// A CC0 sound a Freesound search found.
@immutable
class FreesoundHit {
  /// The sound of [id], called [name], by [author], [length] long, whose
  /// high quality MP3 preview is at [preview].
  const FreesoundHit({
    required this.id,
    required this.name,
    required this.author,
    required this.length,
    required this.preview,
    this.wave,
    this.score = 0,
    this.loudness,
  });

  /// Its number on Freesound.
  final int id;

  /// Its name, cleaned of what is no plain text.
  final String name;

  /// Who made it, cleaned the same way.
  final String author;

  /// How long it lasts.
  final Duration length;

  /// Where its high quality MP3 preview is, on an allowed origin.
  final Uri preview;

  /// Where the picture of its waveform is, on an allowed origin, or null.
  final Uri? wave;

  /// How good a result it is, to order results by: how well it matches, how
  /// well it is rated and by how many, and how often it was downloaded.
  final double score;

  /// About how loud its preview is, in LUFS, or null when Freesound does not
  /// say.
  final double? loudness;

  /// How far the peak of a sound usually is over its loudness, in decibels.
  static const _crest = 13.0;

  /// What it is taken to be before its preview is measured, so it can be
  /// heard at about its level at once, or null without a [loudness].
  StudioSound? get expected => switch (loudness) {
    null => null,
    final loudness => StudioSound(
      hash: "$id".padLeft(64, "0"),
      name: name,
      format: "mp3",
      length: length,
      loudness: loudness,
      peak: min(0, loudness + _crest),
    ),
  };

  /// Its page on Freesound, built from [id] alone.
  String get source => "https://freesound.org/s/$id/";
}

/// How long the results of a search may be.
enum FreesoundLength {
  /// Any length.
  any("Any length", null),

  /// A hit, such as a click.
  hit("Up to 2s", 2),

  /// An effect, such as a whoosh.
  effect("Up to 10s", 10);

  const FreesoundLength(this.label, this.seconds);

  /// What the panel calls it.
  final String label;

  /// The most seconds a result lasts, or null for no limit.
  final int? seconds;
}

/// The search of Freesound for CC0 sounds and the download of a preview,
/// over [transport]. It asks nothing until [search] or [fetch] is called,
/// sends the API key to `freesound.org/apiv2` only, and trusts no text or
/// address of an answer: a result that is not CC0, or whose preview is not
/// an HTTPS MP3 on Freesound's own hosts, is left out.
class Freesound {
  /// Searches over [transport] and measures a download with [read].
  const Freesound(this.transport, this.read);

  /// The machine's key, HTTPS and temporary files.
  final FreesoundTransport transport;

  /// Measures the audio file at a path, named by its file name.
  final Future<StudioSound> Function(String path) read;

  /// The license every result has, as a sound's credits name it.
  static const license = "CC0-1.0";

  /// The group of the sound library an added sound goes in. A sound in a
  /// group is kept by `presentor sounds prune`, and no beat hits this one.
  static const group = "freesound";

  /// The hosts a preview and the picture of a waveform may come from.
  static const previewHosts = {"cdn.freesound.org", "freesound.org"};

  /// The most a search answer may weigh.
  static const searchBytes = 512 * 1024;

  /// The most the picture of a waveform may weigh.
  static const waveBytes = 128 * 1024;

  /// The most a preview may weigh.
  static const previewBytes = 96 * 1024 * 1024;

  static final _cc0 = RegExp(
    r"^https?://creativecommons\.org/publicdomain/zero/1\.0/?$",
  );
  static final _notText = RegExp(
    r"[\x00-\x1F\x7F-\x9F\u2028-\u202E\u2066-\u2069]|\s+",
  );

  static String _clean(Object? text, String fallback) {
    final clean = "${text ?? ""}".replaceAll(_notText, " ").trim();
    if (clean.isEmpty) return fallback;
    return clean.length > 80 ? "${clean.substring(0, 80).trim()}…" : clean;
  }

  /// The address in [value], or null for one that is not an HTTPS file of
  /// [type] on Freesound's own hosts.
  static Uri? _file(Object? value, String type) {
    final uri = Uri.tryParse("$value");
    if (uri == null ||
        uri.scheme != "https" ||
        !previewHosts.contains(uri.host) ||
        uri.userInfo.isNotEmpty ||
        uri.port != 443 ||
        !uri.path.endsWith(type)) {
      return null;
    }
    return uri;
  }

  static double _number(Object? value) =>
      value is num && value.isFinite && value > 0 ? value.toDouble() : 0;

  /// The fewest ratings that say a sound is poor, and the average below
  /// which it is.
  static const _heard = 5;
  static const _poor = 3.0;

  /// The rating a sound without ratings is taken to have, and how many
  /// ratings that counts for, so one five star rating says little.
  static const _usual = 3.5;
  static const _usualVotes = 8;

  static double _scoreOf(int rank, double rating, double votes, double saves) {
    final rated =
        (rating * votes + _usual * _usualVotes) / (votes + _usualVotes);
    return 4 / (8 + rank) + .8 * (rated - _usual) + .15 * log(1 + saves) / ln10;
  }

  /// How much louder the loudest stretch of a sound usually is, which its
  /// level goes by, than Freesound says all of it is on average.
  static const _loudest = 4.0;

  static double? _loudness(Object? loudness) {
    if (loudness is! num || !loudness.isFinite) return null;
    if (loudness < -60 || loudness > 0) return null;
    return loudness + _loudest;
  }

  static FreesoundHit? _hit(Object? result, int rank) {
    if (result is! Map) return null;
    final id = result["id"];
    final seconds = result["duration"];
    final previews = result["previews"];
    if (id is! int || id <= 0 || seconds is! num || previews is! Map) {
      return null;
    }
    if (!_cc0.hasMatch("${result["license"]}")) return null;
    if (!seconds.isFinite || seconds <= 0 || seconds > 3600) return null;
    final preview = _file(previews["preview-hq-mp3"], ".mp3");
    if (preview == null) return null;
    final rating = _number(result["avg_rating"]);
    final votes = _number(result["num_ratings"]);
    if (votes >= _heard && rating < _poor) return null;
    return FreesoundHit(
      id: id,
      name: _clean(result["name"], "Sound $id"),
      author: _clean(result["username"], "unknown"),
      length: Duration(microseconds: (seconds * 1000000).round()),
      preview: preview,
      wave: switch (result["images"]) {
        final Map<Object?, Object?> images => _file(
          images["waveform_l"],
          ".png",
        ),
        _ => null,
      },
      loudness: _loudness(result["loudness"]),
      score: _scoreOf(rank, rating, votes, _number(result["num_downloads"])),
    );
  }

  Future<T> _guarded<T>(Future<T> Function() ask) async {
    try {
      return await ask();
    } on Object catch (error) {
      throw FreesoundFailure.of(error);
    }
  }

  /// What is asked for [words]: a hundred letters of them at most.
  static String asked(String words) =>
      words.length > 100 ? words.substring(0, 100) : words;

  /// The CC0 sounds that match [query] and are no longer than [length], best
  /// first ([FreesoundHit.score]). A sound many rated poorly is left out, and
  /// of a pack only the sound that matches best is in.
  ///
  /// Throws a [FreesoundFailure] without an API key or when the search
  /// fails.
  Future<List<FreesoundHit>> search(
    String query, {
    String? savedKey,
    FreesoundLength length = FreesoundLength.any,
  }) async {
    final hits = await _ask(
      {"query": asked(query.trim()), "group_by_pack": "1"},
      savedKey: savedKey,
      length: length,
    );
    return hits.sorted((a, b) => b.score.compareTo(a.score));
  }

  /// The CC0 sounds that sound most like [hit], the closest first, no longer
  /// than [length]. Freesound compares the audio itself.
  ///
  /// Throws a [FreesoundFailure] as [search] does.
  Future<List<FreesoundHit>> similar(
    FreesoundHit hit, {
    String? savedKey,
    FreesoundLength length = FreesoundLength.any,
  }) async => [
    for (final found in await _ask(
      {"similar_to": "${hit.id}"},
      savedKey: savedKey,
      length: length,
    ))
      if (found.id != hit.id) found,
  ];

  Future<List<FreesoundHit>> _ask(
    Map<String, String> about, {
    required String? savedKey,
    required FreesoundLength length,
  }) => _guarded(() async {
    final key = savedKey ?? transport.apiKey;
    if (key == null) {
      throw const FreesoundFailure("No Freesound API key is set");
    }
    final body = await transport.get(
      Uri.https("freesound.org", "/apiv2/search/", {
        ...about,
        "filter": [
          'license:"Creative Commons 0"',
          if (length.seconds case final most?) "duration:[0 TO $most]",
        ].join(" "),
        "fields":
            "id,name,username,license,duration,previews,images,"
            "avg_rating,num_ratings,num_downloads,loudness",
        "page_size": "30",
      }),
      maxBytes: searchBytes,
      headers: {"Authorization": "Token $key"},
    );
    final answer = jsonDecode(utf8.decode(body));
    if (answer is! Map || answer["results"] is! List) {
      throw const FormatException("no results");
    }
    return [
      for (final (rank, result) in (answer["results"] as List).indexed)
        ?_hit(result, rank),
    ];
  });

  /// How loud the parts of [hit] are, from 0 to 1, read from the picture
  /// Freesound draws of its waveform, or null when there is none to read.
  Future<List<double>?> wave(FreesoundHit hit) async {
    final address = hit.wave;
    if (address == null) return null;
    try {
      return await _drawn(await transport.get(address, maxBytes: waveBytes));
    } on Object {
      return null;
    }
  }

  /// How thick the line is that Freesound draws through silence.
  static const _line = 2;

  /// The most pixels of a picture that is read. Freesound's own are 900 by
  /// 201; a small file can say it is far larger.
  static const _mostDrawn = 2000 * 1000;

  /// The heights of what is drawn on the see through ground of [picture], a
  /// column at a time, against the highest. The [_line] drawn through silence
  /// counts for nothing.
  static Future<List<double>?> _drawn(Uint8List picture) async {
    final codec = await ui.instantiateImageCodecWithSize(
      await ui.ImmutableBuffer.fromUint8List(picture),
      getTargetSize: (width, height) => width * height > _mostDrawn
          ? throw const FormatException("The picture is too large")
          : const ui.TargetImageSize(),
    );
    final ui.Image image;
    try {
      image = (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
    final (width, height) = (image.width, image.height);
    final pixels = await image.toByteData();
    image.dispose();
    if (pixels == null) return null;
    final columns = List.filled(width, 0);
    for (var at = 0; at < width * height; at++) {
      if (pixels.getUint8(at * 4 + 3) > 127) columns[at % width]++;
    }
    final top = columns.fold(0, max);
    if (top <= _line || columns.every((column) => column == height)) {
      return null;
    }
    return [
      for (final column in columns) max(0, column - _line) / (top - _line),
    ];
  }

  /// Writes [preview] to a temporary file once it is whole and gives its
  /// path, for the caller to discard.
  ///
  /// Throws a [FreesoundFailure] when the download fails.
  Future<String> download(FreesoundPreview preview) => _guarded(
    () async => transport.writeTemp(
      "freesound_${preview.hit.id}.mp3",
      await preview.whole,
    ),
  );

  /// The downloaded preview of [hit] at [path] as a sound: measured, with
  /// its name and its credits.
  ///
  /// Throws a [FreesoundFailure] when the audio cannot be measured, which
  /// says so when ffmpeg is missing and never repeats the error itself.
  Future<StudioSound> measure(FreesoundHit hit, String path) async {
    try {
      final measured = await read(path);
      return StudioSound.of({
        ...measured.values,
        SoundField.name: hit.name,
      }).withCredits(source: hit.source, license: license, author: hit.author);
    } on Object catch (error) {
      throw FreesoundFailure(
        "$error".contains("ffmpeg")
            ? "Install ffmpeg to add MP3 sounds"
            : "That preview is no audio Presentor reads",
      );
    }
  }
}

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
/// It searches for what is typed once the typing pauses ([type]). What an
/// earlier search found stays until the next answer is there. Words that find
/// little by themselves, such as those that say what happens on a slide, are
/// searched for as the sounds they call for too ([ideas]).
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

  /// How long the typing has to pause before its words are searched for.
  static final pause = 500.ms;

  /// The fewest letters that are searched for by themselves.
  static const _fewest = 2;

  String _typed = "";
  Timer? _pause;

  /// Counts the searches; the answer to an older one is dropped.
  int _asks = 0;
  final _waves = <int, Future<List<double>?>>{};
  String? _words;
  FreesoundLength _length = FreesoundLength.any;
  List<FreesoundHit> _hits = const [];

  /// What each searched idea of [_words] found.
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

  /// How long a result may be.
  FreesoundLength get length => _length;

  /// What is on show, best first: the sounds like [liked], or those of the
  /// chosen [idea], or else what the last search found.
  List<FreesoundHit> get hits => _liked != null
      ? _alike
      : _idea != null
      ? _found[_idea] ?? const []
      : _hits;

  /// Other sounds to search for, made of the last words.
  List<String> get ideas => _ideas;

  /// The one of [ideas] whose results are on show, or null for all.
  String? get idea => _idea;

  /// The result whose likes are on show, or null.
  FreesoundHit? get liked => _liked;

  /// Why the last search, preview or add did not work, or null.
  String? get problem => _problem;

  /// Whether a search is going or about to.
  bool get searching => _searching || (_pause?.isActive ?? false);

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
    } on Object {
      _keyProblem = problem;
    }
    _changed(() => _savingKey = false);
    if (_typed.length >= _fewest) unawaited(search(_typed));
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

  /// Searches for [text] once no other text follows for [pause]. Without
  /// enough to search for it forgets what was found.
  void type(String text) {
    final words = text.trim();
    if (words == _typed || _disposed) return;
    _typed = words;
    _pause?.cancel();
    if (words.length < _fewest) {
      _changed(_forget);
      unawaited(silence());
      return;
    }
    if (words != _words) _pause = Timer(pause, () => search(words));
    _changed();
  }

  /// Searches for [query] at once, which is when it is sent to Freesound.
  Future<void> search(String query) async {
    final words = query.trim();
    if (words.isEmpty) return;
    _typed = words;
    _pause?.cancel();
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
    var ideas = const <String>[];
    final found = <String, List<FreesoundHit>>{};
    String? problem;
    try {
      hits = await freesound.search(words, savedKey: _saved, length: _length);
      if (hits.length < _plenty && ask == _asks) {
        ideas = await _think(words);
        if (_disposed || ask != _asks) return;
        await Future.wait([
          for (final idea in ideas)
            _lookFor(idea).then((hits) => found[idea] = hits),
        ]);
        ideas = [
          for (final idea in ideas)
            if (found[idea]?.isNotEmpty ?? false) idea,
        ];
        hits = _together([hits, for (final idea in ideas) found[idea]!]);
      }
    } on FreesoundFailure catch (failure) {
      problem = failure.message;
    }
    if (_disposed || ask != _asks) return;
    _waves.clear();
    _changed(() {
      _searching = false;
      _clearIdeas();
      _hits = hits;
      _found.addAll(found);
      _ideas = ideas;
      _problem = problem;
    });
    await _silenceGone();
    if (problem != null || ideas.isNotEmpty || hits.isEmpty) return;
    final more = await _think(words);
    if (_disposed || ask != _asks || more.isEmpty) return;
    _changed(() => _ideas = more);
  }

  /// How many results are enough to search for no more than what was typed.
  static const _plenty = 12;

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

  /// What [idea] finds, or nothing when it cannot be searched for: what was
  /// typed is what the presenter asked.
  Future<List<FreesoundHit>> _lookFor(String idea) => freesound
      .search(idea, savedKey: _saved, length: _length)
      .onError<FreesoundFailure>((_, _) => const []);

  /// The results of [searches] in one list, without repeats: the best of
  /// each, then the second best of each, so no search crowds out another.
  static List<FreesoundHit> _together(List<List<FreesoundHit>> searches) {
    final seen = <int>{};
    final longest = searches.map((hits) => hits.length).fold(0, max);
    return [
      for (var place = 0; place < longest; place++)
        for (final hit in [
          for (final hits in searches)
            if (place < hits.length) hits[place],
        ].sorted((a, b) => b.score.compareTo(a.score)))
          if (seen.add(hit.id)) hit,
    ].take(_most).toList();
  }

  /// The most results on show of several searches.
  static const _most = 40;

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
    await search(_typed);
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
    _pause?.cancel();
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
