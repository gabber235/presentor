import "dart:async";
import "dart:convert";
import "dart:math";
import "dart:ui" as ui;

import "package:collection/collection.dart";
import "package:flutter/foundation.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_freesound_preview.dart";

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
