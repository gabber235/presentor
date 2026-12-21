import "dart:async";
import "dart:convert";
import "dart:typed_data";

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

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

  /// Writes [bytes] to a temporary file called [name] and gives its path.
  Future<String> writeTemp(String name, List<int> bytes);

  /// Deletes the temporary file at [path].
  Future<void> discard(String path);
}

/// Why a Freesound search or download did not work, in words to show.
class FreesoundFailure implements Exception {
  /// A failure that reads as [message].
  const FreesoundFailure(this.message);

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

  /// Its page on Freesound, built from [id] alone.
  String get source => "https://freesound.org/s/$id/";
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

  /// The hosts a preview may come from.
  static const previewHosts = {"cdn.freesound.org", "freesound.org"};

  /// The most a search answer may weigh.
  static const searchBytes = 256 * 1024;

  /// The most a preview may weigh.
  static const previewBytes = 16 * 1024 * 1024;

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

  static FreesoundHit? _hit(Object? result) {
    if (result is! Map) return null;
    final id = result["id"];
    final seconds = result["duration"];
    final previews = result["previews"];
    if (id is! int || id <= 0 || seconds is! num || previews is! Map) {
      return null;
    }
    if (!_cc0.hasMatch("${result["license"]}")) return null;
    if (!seconds.isFinite || seconds <= 0 || seconds > 3600) return null;
    final preview = Uri.tryParse("${previews["preview-hq-mp3"]}");
    if (preview == null ||
        preview.scheme != "https" ||
        !previewHosts.contains(preview.host) ||
        preview.userInfo.isNotEmpty ||
        preview.port != 443 ||
        !preview.path.endsWith(".mp3")) {
      return null;
    }
    return FreesoundHit(
      id: id,
      name: _clean(result["name"], "Sound $id"),
      author: _clean(result["username"], "unknown"),
      length: Duration(microseconds: (seconds * 1000000).round()),
      preview: preview,
    );
  }

  Future<T> _guarded<T>(Future<T> Function() ask) async {
    try {
      return await ask();
    } on FreesoundFailure {
      rethrow;
    } on FormatException {
      throw const FreesoundFailure(
        "Freesound gave an answer that does not read",
      );
    } on Object {
      throw const FreesoundFailure("Freesound could not be reached");
    }
  }

  /// The CC0 sounds that match [query], best first.
  ///
  /// Throws a [FreesoundFailure] without an API key or when the search
  /// fails.
  Future<List<FreesoundHit>> search(String query, {String? savedKey}) =>
      _guarded(() async {
        final key = savedKey ?? transport.apiKey;
        if (key == null) {
          throw const FreesoundFailure("No Freesound API key is set");
        }
        final words = query.trim();
        final body = await transport.get(
          Uri.https("freesound.org", "/apiv2/search/", {
            "query": words.length > 100 ? words.substring(0, 100) : words,
            "filter": 'license:"Creative Commons 0"',
            "fields": "id,name,username,license,duration,previews",
            "page_size": "20",
          }),
          maxBytes: searchBytes,
          headers: {"Authorization": "Token $key"},
        );
        final answer = jsonDecode(utf8.decode(body));
        if (answer is! Map || answer["results"] is! List) {
          throw const FormatException("no results");
        }
        return [for (final result in answer["results"] as List) ?_hit(result)];
      });

  /// Downloads the preview of [hit] to a temporary file and gives its
  /// path, for the caller to discard.
  ///
  /// Throws a [FreesoundFailure] when the download fails.
  Future<String> download(FreesoundHit hit) => _guarded(() async {
    final bytes = await transport.get(hit.preview, maxBytes: previewBytes);
    return transport.writeTemp("freesound_${hit.id}.mp3", bytes);
  });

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
            ? "Install ffmpeg to save MP3 sounds"
            : "That preview is no audio Presentor reads",
      );
    }
  }
}

/// How the Freesound search lets a result be heard: [play] starts the
/// audio file at a path for a length and returns once it sounds, [stop]
/// ends it and lets go of the file.
typedef FreesoundPlayer = ({
  Future<void> Function(String path, Duration length) play,
  Future<void> Function() stop,
});

/// Opens the Freesound search over [freesound] and gives the sound the
/// presenter saved, or null. A saved sound went through [onSave] with the
/// path of its temporary file. With a [player] each result has a play
/// button, which downloads its preview only when pressed and plays at
/// most [freesoundListen] of it. The search keeps one downloaded preview
/// at a time, which a save of the same result uses again, and deletes it
/// when it closes.
Future<StudioSound?> showFreesound(
  BuildContext context, {
  required Freesound freesound,
  required Future<bool> Function(StudioSound sound, String path) onSave,
  FreesoundPlayer? player,
}) => showDialog<StudioSound>(
  context: context,
  builder: (_) =>
      _FreesoundDialog(freesound: freesound, onSave: onSave, player: player),
);

/// The most of a result the Freesound search plays.
final freesoundListen = 8.seconds;

const _panel = Color(0xFF191C23);
const _field = Color(0xFF262A33);
const _soft = Color(0xFFAAB1C1);
const _iris = Color(0xFFC4B8FF);

class _FreesoundDialog extends StatefulWidget {
  const _FreesoundDialog({
    required this.freesound,
    required this.onSave,
    required this.player,
  });

  final Freesound freesound;
  final Future<bool> Function(StudioSound sound, String path) onSave;
  final FreesoundPlayer? player;

  @override
  State<_FreesoundDialog> createState() => _FreesoundDialogState();
}

class _FreesoundDialogState extends State<_FreesoundDialog> {
  final _query = TextEditingController();
  final _input = TextEditingController();
  String? _saved;
  bool _loading = false;
  bool _editing = false;
  bool _removing = false;
  String? _keyError;
  FreesoundKeyStore? get _store => switch (widget.freesound.transport) {
    final FreesoundKeyStore store => store,
    _ => null,
  };

  @override
  void initState() {
    super.initState();
    if (_store != null) unawaited(_loadKey());
  }

  Future<void> _loadKey() async {
    _loading = true;
    try {
      final key = await _store!.readKey();
      if (!mounted) return;
      _saved = key == null || key.trim().isEmpty ? null : key.trim();
    } on Object {
      _keyError = "Secure storage is unavailable. Unlock it and try again.";
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _changeKey({bool remove = false}) async {
    if (_busy || _loading) return;
    final value = _input.text.trim();
    if (!remove && (value.isEmpty || RegExp("[^!-~]").hasMatch(value))) {
      setState(() => _keyError = "Enter an API key without spaces.");
      return;
    }
    setState(() {
      _busy = true;
      _keyError = null;
    });
    try {
      if (remove) {
        await _store!.removeKey();
      } else {
        await _store!.saveKey(value);
      }
      if (!mounted) return;
      _saved = remove ? null : value;
      _input.clear();
      _editing = false;
      _removing = false;
      _status = null;
      _hits = null;
    } on Object {
      _keyError = remove
          ? "Could not remove the key. Check secure storage."
          : "Could not save the key. Unlock secure storage and try again.";
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _credentials(bool keyed) {
    Widget button(String text, VoidCallback run) => TextButton(
      onPressed: _busy ? null : run,
      child: Text(text, style: 13.0.chrome(color: _iris)),
    );
    void cancel() => setState(() {
      _editing = false;
      _removing = false;
      _input.clear();
      _keyError = null;
    });
    if (_loading) return const LinearProgressIndicator(color: _iris);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_removing) ...[
          Text(
            "Remove the saved key for all Presentor projects on this device?",
            style: 13.0.chrome(),
          ),
          Row(
            children: [
              button("Cancel", cancel),
              button("Remove key", () => _changeKey(remove: true)),
            ],
          ),
        ] else if (!keyed || _editing) ...[
          TextField(
            key: const ValueKey("freesound:key"),
            controller: _input,
            enabled: !_busy,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
            autofillHints: null,
            autofocus: true,
            style: 14.0.chrome(),
            cursorColor: _iris,
            onSubmitted: (_) => _changeKey(),
            decoration: InputDecoration(
              filled: true,
              fillColor: _field,
              hintText: _saved == null
                  ? "Freesound API key"
                  : "New Freesound API key",
              hintStyle: 13.0.chrome(color: _soft),
              prefixIcon: const Icon(Icons.key_rounded, color: _soft, size: 18),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(7),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            "Saved in your system’s secure storage for all Presentor projects on this device.",
            style: 12.0.chrome(color: _soft, height: 1.4),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (keyed) button("Cancel", cancel),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: _iris),
                onPressed: _busy ? null : _changeKey,
                child: Text(
                  "Save key",
                  style: 13.0.chrome(color: _panel, weight: 600),
                ),
              ),
            ],
          ),
        ] else
          Row(
            children: [
              const Icon(Icons.lock_outline_rounded, color: _soft, size: 15),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _saved != null ? "Saved API key" : "Environment key",
                  style: 12.0.chrome(color: _soft),
                ),
              ),
              button(
                _saved == null ? "Add key" : "Replace",
                () => setState(() {
                  _editing = true;
                  _keyError = null;
                }),
              ),
              if (_saved != null)
                button("Remove", () => setState(() => _removing = true)),
            ],
          ),
        if (_keyError != null)
          Text(_keyError!, style: 12.0.chrome(color: const Color(0xFFFFBDAE))),
      ],
    );
  }

  List<FreesoundHit>? _hits;
  String? _status;
  bool _busy = false;

  /// One step at a time: a download, a start, a stop and a save never
  /// overlap, so there is one temporary file and one sound at most.
  Future<void> _steps = Future.value();

  /// Counts what the presenter asked last; a step of an older turn stops.
  int _turn = 0;
  ({int id, String path})? _temp;
  int? _listening;
  bool _sounding = false;
  Timer? _end;

  @override
  void dispose() {
    _turn++;
    _end?.cancel();
    unawaited(
      _step(() async {
        await _silence();
        await _dropTemp();
      }),
    );
    _input.dispose();
    _query.dispose();
    super.dispose();
  }

  Future<void> _step(Future<void> Function() work) =>
      _steps = _steps.then((_) => work()).onError<Object>((_, _) {});

  Future<void> _silence() async {
    _end?.cancel();
    if (!_sounding) return;
    _sounding = false;
    await widget.player?.stop();
  }

  Future<void> _dropTemp() async {
    final temp = _temp;
    _temp = null;
    if (temp != null) await widget.freesound.transport.discard(temp.path);
  }

  Future<String> _downloaded(FreesoundHit hit) async {
    if (_temp case (:final id, :final path) when id == hit.id) return path;
    await _dropTemp();
    final path = await widget.freesound.download(hit);
    _temp = (id: hit.id, path: path);
    return path;
  }

  /// Plays [hit], or stops it when it is the one playing.
  void _listen(FreesoundHit hit) {
    final player = widget.player;
    if (player == null || _busy) return;
    final turn = ++_turn;
    final stops = _listening == hit.id;
    setState(() {
      _listening = stops ? null : hit.id;
      _status = null;
    });
    unawaited(
      _step(() async {
        await _silence();
        if (stops || turn != _turn) return;
        try {
          final path = await _downloaded(hit);
          if (turn != _turn) return;
          final length = hit.length < freesoundListen
              ? hit.length
              : freesoundListen;
          _sounding = true;
          await player.play(path, length);
          if (turn != _turn) return;
          _end = Timer(length, () {
            if (turn != _turn) return;
            setState(() => _listening = null);
            unawaited(_step(_silence));
          });
        } on Object catch (error) {
          if (turn != _turn) return;
          setState(() {
            _listening = null;
            _status = error is FreesoundFailure
                ? error.message
                : "That preview could not be played";
          });
        }
      }),
    );
  }

  Future<void> _run(String doing, Future<void> Function() work) async {
    if (_busy) return;
    _turn++;
    setState(() {
      _busy = true;
      _listening = null;
      _status = doing;
    });
    String? problem;
    await _step(() async {
      await _silence();
      try {
        await work();
      } on FreesoundFailure catch (failure) {
        problem = failure.message;
      } on Object {
        problem = "That did not work";
      }
    });
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = problem;
    });
  }

  Future<void> _search() async {
    if (_query.text.trim().isEmpty) return;
    await _run("Searching…", () async {
      final hits = await widget.freesound.search(_query.text, savedKey: _saved);
      if (mounted) setState(() => _hits = hits);
    });
  }

  Future<void> _save(FreesoundHit hit) => _run("Saving ${hit.name}…", () async {
    final path = await _downloaded(hit);
    final sound = await widget.freesound.measure(hit, path);
    final bool saved;
    try {
      saved = await widget.onSave(sound, path);
    } finally {
      await _dropTemp();
    }
    if (!saved) throw const FreesoundFailure("The sound could not be saved");
    if (mounted) Navigator.of(context).pop(sound);
  });

  @override
  Widget build(BuildContext context) {
    final keyed = _saved != null || widget.freesound.transport.apiKey != null;
    final searching = keyed && !_editing && !_removing && !_loading;
    final hits = searching ? _hits : null;
    return Dialog(
      backgroundColor: _panel,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440, maxHeight: 520),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text("Find sounds on Freesound", style: 15.0.chrome(weight: 600)),
              const SizedBox(height: 6),
              Text(
                keyed
                    ? "A search sends your words and your API key to "
                          "freesound.org, whose API is for non-commercial "
                          "use. Results are CC0. Save keeps the high quality "
                          "MP3 preview, not the original file."
                    : "Get a free key for non-commercial use at freesound.org/apiv2/apply. You can also use FREESOUND_API_KEY or import local audio without a key.",
                key: const ValueKey("freesound:about"),
                style: 12.0.chrome(color: _soft, height: 1.4),
              ),
              if (_store != null) ...[
                const SizedBox(height: 12),
                _credentials(keyed),
              ],
              if (searching) ...[
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey("freesound:query"),
                  controller: _query,
                  autofocus: true,
                  enabled: !_busy,
                  style: 13.0.chrome(),
                  cursorColor: _iris,
                  onSubmitted: (_) => _search(),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: _field,
                    hintText: "Search, then press Enter",
                    hintStyle: 13.0.chrome(color: _soft),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(5),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ],
              if (_status ??
                      (hits != null && hits.isEmpty
                          ? "No CC0 sounds found"
                          : null)
                  case final status?) ...[
                const SizedBox(height: 10),
                Text(
                  status,
                  key: const ValueKey("freesound:status"),
                  style: 12.0.chrome(color: _soft),
                ),
              ],
              if (hits != null && hits.isNotEmpty) ...[
                const SizedBox(height: 10),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final hit in hits)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              if (widget.player != null) ...[
                                IconButton(
                                  key: ValueKey("freesound:play:${hit.id}"),
                                  tooltip: _listening == hit.id
                                      ? "Stop"
                                      : "Listen (downloads the preview)",
                                  visualDensity: VisualDensity.compact,
                                  iconSize: 18,
                                  color: _iris,
                                  onPressed: _busy ? null : () => _listen(hit),
                                  icon: Icon(
                                    _listening == hit.id
                                        ? Icons.stop_rounded
                                        : Icons.play_arrow_rounded,
                                  ),
                                ),
                                const SizedBox(width: 4),
                              ],
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      hit.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: 13.0.chrome(),
                                    ),
                                    Text(
                                      "${hit.author} · "
                                      "${(hit.length.inMilliseconds / 1000).toStringAsFixed(1)}s · "
                                      "CC0 · MP3 preview",
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: 11.0.chrome(color: _soft),
                                    ),
                                  ],
                                ),
                              ),
                              TextButton(
                                key: ValueKey("freesound:save:${hit.id}"),
                                onPressed: _busy ? null : () => _save(hit),
                                child: Text(
                                  "Save",
                                  style: 12.0.chrome(color: _iris),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  key: const ValueKey("freesound:close"),
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text("Close", style: 12.0.chrome(color: _soft)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
