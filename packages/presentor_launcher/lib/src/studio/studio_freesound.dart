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

const _panel = Color(0xFF1B1E26);
const _well = Color(0xFF13161C);
const _raised = Color(0xFF2C303A);
const _chosen = Color(0xFF323047);
const _ready = Color(0xFF7FD6A8);
const _problem = Color(0xFFFFBDAE);
const _soft = Color(0xFFAAB1C1);
const _iris = Color(0xFFC4B8FF);

const _ideas = ["whoosh", "click", "pop", "notification", "typing", "applause"];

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
  Future<void> _keyRead = Future.value();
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
    if (_store != null) _keyRead = _loadKey();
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

  /// The result that sounds, once its preview is there.
  int? _heard;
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
      _heard = null;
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
          setState(() => _heard = hit.id);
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
      await _keyRead;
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

  Widget _header() => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Find a sound", style: 21.0.chrome(weight: 650)),
            const SizedBox(height: 4),
            Text(
              "Free CC0 sounds from Freesound",
              style: 13.0.chrome(color: _soft),
            ),
          ],
        ),
      ),
      IconButton(
        key: const ValueKey("freesound:close"),
        tooltip: "Close",
        visualDensity: VisualDensity.compact,
        icon: const Icon(Icons.close_rounded, size: 18, color: _soft),
        onPressed: () => Navigator.of(context).pop(),
      ),
    ],
  );

  Widget _searchBar() => Row(
    children: [
      Expanded(
        child: TextField(
          key: const ValueKey("freesound:query"),
          controller: _query,
          autofocus: true,
          enabled: !_busy,
          style: 15.0.chrome(),
          cursorColor: _iris,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _search(),
          decoration: _fieldLook(
            hint: "Describe a sound, like door slam",
            icon: Icons.search_rounded,
          ),
        ),
      ),
      const SizedBox(width: 10),
      _Action(
        key: const ValueKey("freesound:search"),
        label: "Search",
        primary: true,
        onPressed: _busy ? null : _search,
      ),
    ],
  );

  Widget _suggestions() => Center(
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.graphic_eq_rounded, size: 34, color: _iris),
          const SizedBox(height: 12),
          Text("Start with one of these", style: 14.0.chrome(weight: 600)),
          const SizedBox(height: 14),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final words in _ideas)
                  _Action(
                    label: words,
                    onPressed: _busy
                        ? null
                        : () {
                            _query.text = words;
                            unawaited(_search());
                          },
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _playButton(FreesoundHit hit) {
    final on = _listening == hit.id;
    return IconButton(
      key: ValueKey("freesound:play:${hit.id}"),
      tooltip: on ? "Stop" : "Listen (downloads the preview)",
      style: IconButton.styleFrom(
        shape: const CircleBorder(),
        fixedSize: const Size.square(36),
        minimumSize: const Size.square(36),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        backgroundColor: on ? _iris : _raised,
        foregroundColor: on ? _panel : _iris,
        disabledBackgroundColor: _raised,
      ),
      iconSize: 20,
      onPressed: _busy ? null : () => _listen(hit),
      icon: on && _heard != hit.id
          ? const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: _panel),
            )
          : Icon(on ? Icons.stop_rounded : Icons.play_arrow_rounded),
    );
  }

  Widget _result(FreesoundHit hit) => DecoratedBox(
    decoration: BoxDecoration(
      color: _listening == hit.id ? _chosen : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        children: [
          if (widget.player != null) ...[
            _playButton(hit),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hit.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: 14.0.chrome(weight: 600),
                ),
                const SizedBox(height: 2),
                Text(
                  "by ${hit.author}",
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: 12.0.chrome(color: _soft),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            "${(hit.length.inMilliseconds / 1000).toStringAsFixed(1)} s",
            style: 13.0.chrome(color: _soft),
          ),
          const SizedBox(width: 14),
          _Action(
            key: ValueKey("freesound:save:${hit.id}"),
            label: "Add to talk",
            onPressed: _busy ? null : () => _save(hit),
          ),
        ],
      ),
    ),
  );

  Widget _results() => switch (_hits) {
    null => _suggestions(),
    [] => Center(
      child: Text(
        "No CC0 sounds found. Try fewer or different words.",
        style: 14.0.chrome(color: _soft),
      ),
    ),
    final hits => Material(
      type: MaterialType.transparency,
      child: ListView.separated(
        itemCount: hits.length,
        separatorBuilder: (_, _) => const SizedBox(height: 2),
        itemBuilder: (_, index) => _result(hits[index]),
      ),
    ),
  };

  Widget _statusLine(String status) => Row(
    children: [
      if (_busy)
        const SizedBox.square(
          dimension: 14,
          child: CircularProgressIndicator(strokeWidth: 2, color: _iris),
        )
      else
        const Icon(Icons.error_outline_rounded, size: 16, color: _problem),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          status,
          key: const ValueKey("freesound:status"),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: 13.0.chrome(color: _busy ? _soft : _problem),
        ),
      ),
    ],
  );

  Widget _about(String text) => Text(
    text,
    key: const ValueKey("freesound:about"),
    style: 12.0.chrome(color: _soft, height: 1.45),
  );

  Widget _keyProblem(String problem) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Text(problem, style: 13.0.chrome(color: _problem)),
  );

  Widget _keyStatus() => Row(
    children: [
      const Icon(Icons.check_circle_rounded, color: _ready, size: 16),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          _saved != null
              ? "API key ready, saved on this device"
              : "API key ready, loaded from your environment",
          key: const ValueKey("freesound:ready"),
          style: 13.0.chrome(),
        ),
      ),
      if (_store != null)
        _Action(
          label: _saved == null ? "Use another key" : "Replace",
          quiet: true,
          onPressed: _busy || _loading
              ? null
              : () => setState(() {
                  _editing = true;
                  _keyError = null;
                }),
        ),
      if (_saved != null)
        _Action(
          label: "Remove",
          quiet: true,
          onPressed: _busy ? null : () => setState(() => _removing = true),
        ),
    ],
  );

  void _cancelKey() => setState(() {
    _editing = false;
    _removing = false;
    _input.clear();
    _keyError = null;
  });

  List<Widget> _removal() => [
    Text(
      "Remove the saved key for all Presentor projects on this device?",
      style: 14.0.chrome(height: 1.4),
    ),
    if (_keyError case final problem?) _keyProblem(problem),
    const SizedBox(height: 20),
    _buttons([
      _Action(label: "Cancel", onPressed: _busy ? null : _cancelKey),
      _Action(
        label: "Remove key",
        primary: true,
        onPressed: _busy ? null : () => _changeKey(remove: true),
      ),
    ]),
  ];

  List<Widget> _keyEditor({required bool keyed}) => [
    if (!keyed) ...[
      _about(
        "Get a free key for non-commercial use at freesound.org/apiv2/apply. "
        "You can also set FREESOUND_API_KEY, or import local audio without "
        "a key.",
      ),
      const SizedBox(height: 16),
    ],
    if (_store != null) ...[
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
        style: 15.0.chrome(),
        cursorColor: _iris,
        onSubmitted: (_) => _changeKey(),
        decoration: _fieldLook(
          hint: keyed ? "New Freesound API key" : "Freesound API key",
          icon: Icons.key_rounded,
        ),
      ),
      const SizedBox(height: 10),
      Text(
        "Saved in your system’s secure storage for all Presentor projects on "
        "this device.",
        style: 12.0.chrome(color: _soft, height: 1.45),
      ),
      if (_keyError case final problem?) _keyProblem(problem),
      const SizedBox(height: 20),
      _buttons([
        if (keyed)
          _Action(label: "Cancel", onPressed: _busy ? null : _cancelKey),
        _Action(
          label: "Save key",
          primary: true,
          onPressed: _busy ? null : _changeKey,
        ),
      ]),
    ],
  ];

  Widget _buttons(List<Widget> buttons) => Row(
    mainAxisAlignment: MainAxisAlignment.end,
    spacing: 8,
    children: buttons,
  );

  List<Widget> _finder() => [
    _searchBar(),
    if (_status case final status?) ...[
      const SizedBox(height: 12),
      _statusLine(status),
    ],
    const SizedBox(height: 12),
    Expanded(child: _results()),
    const SizedBox(height: 12),
    const Divider(height: 1, color: ChromeColors.line),
    const SizedBox(height: 10),
    _keyStatus(),
    if (_keyError case final problem?) _keyProblem(problem),
    const SizedBox(height: 6),
    _about(
      "A search sends your words and API key to freesound.org, whose API is "
      "for non-commercial use. Sounds are added as MP3 previews.",
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final keyed = _saved != null || widget.freesound.transport.apiKey != null;
    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      backgroundColor: _panel,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: ChromeColors.line),
        borderRadius: BorderRadius.circular(14),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(),
              const SizedBox(height: 18),
              if (_removing)
                ..._removal()
              else if (_editing)
                ..._keyEditor(keyed: keyed)
              else if (keyed)
                ..._finder()
              else if (_loading)
                const LinearProgressIndicator(color: _iris)
              else
                ..._keyEditor(keyed: false),
            ],
          ),
        ),
      ),
    );
  }
}

InputDecoration _fieldLook({required String hint, required IconData icon}) {
  OutlineInputBorder border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: BorderSide(color: color),
  );
  return InputDecoration(
    filled: true,
    fillColor: _well,
    hoverColor: Colors.transparent,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    hintText: hint,
    hintStyle: 15.0.chrome(color: _soft),
    prefixIcon: Icon(icon, color: _soft, size: 20),
    border: border(ChromeColors.line),
    enabledBorder: border(ChromeColors.line),
    disabledBorder: border(ChromeColors.line),
    focusedBorder: border(_iris),
  );
}

class _Action extends StatelessWidget {
  const _Action({
    required this.label,
    required this.onPressed,
    this.primary = false,
    this.quiet = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool primary;
  final bool quiet;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      backgroundColor: primary
          ? _iris
          : quiet
          ? Colors.transparent
          : _raised,
      disabledBackgroundColor: quiet ? Colors.transparent : _raised,
      foregroundColor: primary
          ? _panel
          : quiet
          ? _iris
          : ChromeColors.text,
      disabledForegroundColor: _soft,
      minimumSize: Size(0, primary ? 44 : 34),
      padding: EdgeInsets.symmetric(horizontal: primary ? 18 : 12),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      textStyle: 13.0.chrome(weight: 600),
    ),
    child: Text(label),
  );
}
