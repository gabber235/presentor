import "dart:async";

import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/sound_search.dart";
import "package:presentor_launcher/src/studio/studio_audio_files.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_freesound.dart";
import "package:presentor_launcher/src/studio/studio_freesound_finder.dart";
import "package:presentor_launcher/src/studio/studio_freesound_results.dart";
import "package:presentor_launcher/src/studio/studio_sound_tile.dart";
import "package:presentor_launcher/src/studio/studio_switch.dart";
import "package:presentor_launcher/src/studio/studio_time.dart";

const _panel = Color(0xFF191C23);
const _well = Color(0xFF14161D);
const _field = Color(0xFF262A33);
const _soft = Color(0xFFAAB1C1);
const _iris = StudioColors.accent;

/// Lets the presenter choose what plays at [key], where a beat of the code
/// asks for a sound of a kind: listen first, then take the automatic one,
/// none, any sound of the folder's library or the talk, a result of
/// Freesound or a file.
///
/// It stands beside the slide, which plays along with what is heard.
Future<void> showSoundChooser(
  BuildContext context,
  StudioController studio,
  String key,
) async {
  final kind = studio.timeline.kinds[key];
  if (kind == null || studio.recording) return;
  final placed = studio.timeline.clips
      .where((p) => p.kind != null && p.key == key)
      .firstOrNull;
  if (placed != null) studio.selectPlacement(placed);
  final tries = studio.triesSounds;
  if (studio.playing) studio.togglePlay();
  studio
    ..choosing = key
    ..triesSounds = true;
  final edits = await showDialog<bool>(
    context: context,
    barrierColor: const Color(0x33000000),
    builder: (_) => SoundChooser(studio: studio, soundKey: key, kind: kind),
  );
  if (studio.closed) return;
  studio
    ..stopPreview()
    ..choosing = null
    ..triesSounds = tries;
  if (edits != true) return;
  final chosen = studio.timeline.clips
      .where((p) => p.kind != null && p.key == key)
      .firstOrNull;
  if (chosen == null) return;
  studio
    ..selectPlacement(chosen)
    ..openWaveform();
}

/// What can play at a spot.
sealed class _Choice {
  const _Choice();
}

class _Automatic extends _Choice {
  const _Automatic();
}

class _Silence extends _Choice {
  const _Silence();
}

class _Sound extends _Choice {
  const _Sound(this.sound);
  final StudioSound sound;

  @override
  bool operator ==(Object other) =>
      other is _Sound && other.sound.hash == sound.hash;

  @override
  int get hashCode => sound.hash.hashCode;
}

class _Hit extends _Choice {
  const _Hit(this.hit);
  final FreesoundHit hit;

  @override
  bool operator ==(Object other) => other is _Hit && other.hit.id == hit.id;

  @override
  int get hashCode => hit.id.hashCode;
}

/// The panel of [showSoundChooser].
class SoundChooser extends StatefulWidget {
  /// Chooses the sound of [kind] at [soundKey].
  const SoundChooser({
    required this.studio,
    required this.soundKey,
    required this.kind,
    this.freesound = platformFreesound,
    super.key,
  });

  /// The studio it chooses for.
  final StudioController studio;

  /// The key of the beat or mark the sound plays at.
  final String soundKey;

  /// The kind the code asks for there.
  final SoundKind kind;

  /// Where it searches Freesound, or null where it does not.
  final FreesoundTransport? freesound;

  @override
  State<SoundChooser> createState() => _SoundChooserState();
}

class _SoundChooserState extends State<SoundChooser> {
  StudioController get _studio => widget.studio;
  String get _key => widget.soundKey;
  String get _kind => widget.kind.name;

  final _query = TextEditingController();
  final _focus = FocusNode(debugLabel: "sound chooser search");
  final _askFocus = FocusNode(debugLabel: "sound chooser Freesound");
  final _scroll = ScrollController();
  final _chosenRow = GlobalKey(debugLabel: "sound chooser chosen");
  late final StudioFreesound? _finder = StudioFreesound.of(
    _studio,
    transport: widget.freesound,
  );
  late final _Choice _now = _current();
  late _Choice _chosen = _now;
  late final StudioSound? _automatic = _studio.placedAs(_key, null)?.sound;
  bool _everywhere = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _studio.addListener(_changed);
    _studio.sounds.addListener(_changed);
    unawaited(_studio.sounds.readLabels());
    _finder?.addListener(_changed);
    _query.addListener(_typed);
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  @override
  void dispose() {
    _studio.removeListener(_changed);
    _studio.sounds.removeListener(_changed);
    _finder?.dispose();
    _query.dispose();
    _focus.dispose();
    _askFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _typed() {
    _finder?.type(_words);
    _changed();
  }

  String get _words => _query.text.trim();

  SoundLibrary get _library => _studio.layer.library;

  _Choice _current() {
    final row = _studio.layer.clips.pickRowOf(_key);
    if (row?.muted ?? false) return const _Silence();
    return switch (row?.sound) {
      PinnedSound(:final hash) => switch (_library.sounds[hash]) {
        final sound? => _Sound(sound),
        null => const _Automatic(),
      },
      _ => const _Automatic(),
    };
  }

  List<({String title, List<StudioSound> sounds})> get _sections {
    final listed = <String>{};
    List<StudioSound> found(Iterable<StudioSound> sounds) => [
      for (final sound in _studio.sounds.find(_words, sounds))
        if (listed.add(sound.hash)) sound,
    ].byName;
    final names = _library.groups.keys.where((name) => name != _kind).toList()
      ..sort();
    return [
      for (final (title, sounds) in [
        (_kind, _library.groupOf(_kind)),
        ("This talk", _studio.assets.where((s) => !_isTake(s))),
        for (final name in names) (name, _library.groupOf(name)),
        ("Other", _library.sounds.values),
      ])
        if (found(sounds) case final sounds when sounds.isNotEmpty)
          (title: title, sounds: sounds),
    ];
  }

  /// Whether [sound] is the presenter speaking, which no beat plays.
  bool _isTake(StudioSound sound) => _studio.layer.clips.any(
    (clip) => clip.sound.hash == sound.hash && !clip.track.levelled,
  );

  List<_Choice> get _choices => [
    if (_words.isEmpty) ...const [_Automatic(), _Silence()],
    for (final section in _sections)
      for (final sound in section.sounds) _Sound(sound),
    if (_words.isNotEmpty)
      for (final hit in _finder?.hits ?? const <FreesoundHit>[])
        if (_studio.sounds.savedFrom(hit) == null) _Hit(hit),
  ];

  void _choose(_Choice choice) {
    setState(() => _chosen = choice);
    _play(choice);
  }

  void _play(_Choice choice) {
    switch (choice) {
      case _Automatic():
        if (_automatic case final sound?) _studio.audition(sound);
      case _Silence():
        _studio.stopPreview();
      case _Sound(:final sound):
        _studio.audition(sound);
      case _Hit(:final hit):
        _finder?.listen(hit);
    }
  }

  void _step(int by) {
    final choices = _choices;
    if (choices.isEmpty) {
      if (_finder?.awaits(_words) ?? false) _askFocus.requestFocus();
      return;
    }
    final at = choices.indexOf(_chosen);
    final next = at < 0 ? 0 : (at + by).clamp(0, choices.length - 1);
    if (next == at) return;
    _choose(choices[next]);
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  void _reveal() {
    final row = _chosenRow.currentContext;
    if (row == null) return;
    unawaited(Scrollable.ensureVisible(row, alignment: .4, duration: 120.ms));
  }

  Future<void> _use({bool edits = false}) async {
    if (_busy) return;
    final chosen = _chosen;
    setState(() => _busy = true);
    var used = true;
    switch (chosen) {
      case _Automatic():
        _studio
          ..pin(_key, null)
          ..mutePick(_key, muted: false);
      case _Silence():
        _studio.mutePick(_key, muted: true);
      case _Sound(:final sound):
        used = await _studio.useSound(_key, sound, everywhere: _shares);
      case _Hit(:final hit):
        final sound = await _finder?.add(hit);
        used =
            sound != null &&
            await _studio.useSound(_key, sound, everywhere: _shares);
    }
    if (!mounted) return;
    if (!used) return setState(() => _busy = false);
    Navigator.of(context).pop(edits);
  }

  Future<void> _import() async {
    final List<String> paths;
    try {
      paths = await chooseAudioFiles(many: false);
    } on Object {
      _studio.pickerFailed();
      return;
    }
    if (paths.isEmpty || !mounted) return;
    setState(() => _busy = true);
    final sound = await _studio.shareFile(paths.single);
    if (!mounted) return;
    setState(() => _busy = false);
    if (sound == null) return;
    _query.clear();
    _choose(_Sound(sound));
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  /// Whether the chosen sound is one the kind does not pick from yet.
  bool get _isNew => switch (_chosen) {
    _Hit() => true,
    _Sound(:final sound) => !_library.groupOf(_kind).contains(sound),
    _ => false,
  };

  /// Whether there is a sound to use here of which a part can be chosen.
  bool get _editable =>
      !_busy &&
      switch (_chosen) {
        _Silence() => false,
        _Automatic() => _automatic != null,
        _ => true,
      };

  bool get _shares => _everywhere && _isNew;

  SoundPlayback _playbackOf(StudioSound? sound) =>
      sound != null && _studio.auditioning?.hash == sound.hash
      ? SoundPlayback.sounding
      : SoundPlayback.silent;

  Widget _keyed(_Choice choice, Widget child) =>
      choice == _chosen ? KeyedSubtree(key: _chosenRow, child: child) : child;

  Widget? _mark(_Choice choice) => SizedBox(
    width: 18,
    child: choice == _now
        ? const Tooltip(
            message: "Plays here now",
            child: Icon(Icons.check_rounded, size: 17, color: _iris),
          )
        : null,
  );

  Widget _soundRow(StudioSound sound) {
    final choice = _Sound(sound);
    return _keyed(
      choice,
      SoundTile(
        key: ValueKey("choose:${sound.hash}"),
        title: audioTitle(sound.name),
        length: sound.length.listLabel,
        playback: _playbackOf(sound),
        playKey: ValueKey("choose:play:${sound.hash}"),
        onPlay: () => _choose(choice),
        onTap: () => _choose(choice),
        selected: choice == _chosen,
        focused: true,
        trailing: _mark(choice),
      ),
    );
  }

  List<Widget> _first() {
    final automatic = _automatic;
    return [
      _keyed(
        const _Automatic(),
        SoundTile(
          key: const ValueKey("choose:auto"),
          title: "Automatic",
          detail: automatic == null
              ? "No $_kind sounds yet"
              : "Now ${audioTitle(automatic.name)}",
          length: automatic?.length.listLabel ?? "",
          playback: _chosen is _Automatic
              ? _playbackOf(automatic)
              : SoundPlayback.silent,
          playKey: const ValueKey("choose:play:auto"),
          onPlay: automatic == null ? null : () => _choose(const _Automatic()),
          onTap: () => _choose(const _Automatic()),
          selected: _chosen is _Automatic,
          focused: true,
          trailing: _mark(const _Automatic()),
        ),
      ),
      _keyed(
        const _Silence(),
        _SilenceTile(
          key: const ValueKey("choose:silent"),
          selected: _chosen is _Silence,
          onTap: () => _choose(const _Silence()),
          trailing: _mark(const _Silence()),
        ),
      ),
    ];
  }

  Widget _heading(String title, int count) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 16, 8, 6),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: 12.0.chrome(color: _soft, weight: 600),
          ),
        ),
        Text("$count", style: 12.0.chrome(color: _soft, weight: 450)),
      ],
    ),
  );

  Widget _list() {
    final sections = _sections;
    final finder = _finder;
    final searching = _words.isNotEmpty;
    return CustomScrollView(
      controller: _scroll,
      slivers: [
        if (!searching) SliverList.list(children: _first()),
        for (final (:title, :sounds) in sections) ...[
          SliverToBoxAdapter(child: _heading(title, sounds.length)),
          SliverList.builder(
            itemCount: sounds.length,
            itemBuilder: (_, index) => _soundRow(sounds[index]),
          ),
        ],
        if (searching && sections.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
              child: Text(
                "Nothing in the library or this talk",
                style: 13.0.chrome(color: _soft, weight: 450),
              ),
            ),
          ),
        if (searching && finder != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: FreesoundResults(
                finder: finder,
                query: _words,
                searchFocus: _askFocus,
                onSearch: (words) {
                  _query.text = words;
                  _focus.requestFocus();
                  unawaited(finder.search(words));
                },
                onListen: (hit) => _choose(_Hit(hit)),
                onJump: (hit, from) {
                  setState(() => _chosen = _Hit(hit));
                  finder.listen(hit, from: from);
                },
                onAdd: (hit) async {
                  final sound = await finder.add(hit);
                  if (mounted && sound != null) {
                    setState(() => _chosen = _Sound(sound));
                  }
                },
                added: (hit) => _studio.sounds.savedFrom(hit) == null
                    ? null
                    : const SizedBox.shrink(),
                active: switch (_chosen) {
                  _Hit(:final hit) => hit,
                  _ => null,
                },
                activeKey: _chosen is _Hit ? _chosenRow : null,
              ),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 10)),
      ],
    );
  }

  Widget _head() => Padding(
    padding: const EdgeInsets.fromLTRB(18, 14, 10, 12),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("Choose a sound", style: 17.0.chrome(weight: 650)),
              const SizedBox(height: 2),
              Text(
                "$_kind at ${studioName(_key)}",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: 12.0.chrome(color: _soft, weight: 450),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: "Close",
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close_rounded, size: 18, color: _soft),
        ),
      ],
    ),
  );

  Widget _search() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14),
    child: Row(
      children: [
        Expanded(
          child: TextField(
            key: const ValueKey("choose:search"),
            controller: _query,
            focusNode: _focus,
            autofocus: true,
            style: 13.0.chrome(),
            cursorColor: _iris,
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: _field,
              hintText: "Search sounds",
              hintStyle: 13.0.chrome(color: _soft, weight: 450),
              prefixIcon: const Icon(
                Icons.search_rounded,
                size: 18,
                color: _soft,
              ),
              prefixIconConstraints: const BoxConstraints(
                minWidth: 36,
                minHeight: 38,
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 11),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(9),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        if (_studio.session.readAudio != null) ...[
          const SizedBox(width: 8),
          Tooltip(
            message: "Use an audio file",
            child: Material(
              color: _field,
              borderRadius: BorderRadius.circular(9),
              child: InkWell(
                key: const ValueKey("choose:file"),
                borderRadius: BorderRadius.circular(9),
                canRequestFocus: false,
                onTap: _busy ? null : _import,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Text("File", style: 13.0.chrome(weight: 600)),
                ),
              ),
            ),
          ),
        ],
      ],
    ),
  );

  String get _title => switch (_chosen) {
    _Automatic() => "Automatic",
    _Silence() => "No sound here",
    _Sound(:final sound) => audioTitle(sound.name),
    _Hit(:final hit) => audioTitle(hit.name),
  };

  Widget _wave() {
    final sound = switch (_chosen) {
      _Automatic() => _automatic,
      _Sound(:final sound) => sound,
      _ => null,
    };
    if (_chosen case _Hit(:final hit)) {
      return FreesoundWave(
        hit: hit,
        finder: _finder!,
        onJump: (hit, from) => _finder.listen(hit, from: from),
        height: 34,
      );
    }
    if (sound == null) return const SizedBox(height: 34);
    final heard = _studio.auditioning?.hash == sound.hash
        ? _studio.auditioned
        : null;
    double part(Duration time) =>
        time.inMicroseconds / sound.length.inMicroseconds;
    return FutureBuilder(
      key: ValueKey(sound.hash),
      future: _studio.sourcePeaks(sound),
      builder: (context, peaks) => PlayingWave(
        peaks: peaks.data,
        sounding: heard != null,
        plays: heard == null ? Duration.zero : heard.end - heard.start,
        from: heard == null ? 0 : part(heard.start),
        until: heard == null ? 0 : part(heard.end),
        turn: heard?.turn ?? 0,
        height: 34,
      ),
    );
  }

  Widget _foot() => Container(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
    decoration: const BoxDecoration(
      color: _well,
      borderRadius: BorderRadius.vertical(bottom: Radius.circular(14)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SoundTitle(_title),
        const SizedBox(height: 6),
        _wave(),
        const SizedBox(height: 8),
        StudioSwitch(
          key: const ValueKey("choose:tries"),
          label: "Listen with the slide",
          on: _studio.triesSounds,
          onChanged: (on) {
            _studio.triesSounds = on;
            _play(_chosen);
          },
        ),
        StudioSwitch(
          key: const ValueKey("choose:everywhere"),
          label: "Also add to every $_kind",
          on: _shares,
          onChanged: _isNew ? (on) => setState(() => _everywhere = on) : null,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Material(
              color: _field,
              borderRadius: BorderRadius.circular(9),
              child: InkWell(
                key: const ValueKey("choose:edit"),
                borderRadius: BorderRadius.circular(9),
                canRequestFocus: false,
                onTap: _editable ? () => _use(edits: true) : null,
                child: SizedBox(
                  height: 40,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      children: [
                        Icon(
                          Icons.graphic_eq_rounded,
                          size: 16,
                          color: _editable ? _iris : _soft,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          "Edit waveform",
                          style: 13.0.chrome(
                            weight: 600,
                            color: _editable ? ChromeColors.text : _soft,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Material(
                color: _busy ? _field : _iris,
                borderRadius: BorderRadius.circular(9),
                child: InkWell(
                  key: const ValueKey("choose:use"),
                  borderRadius: BorderRadius.circular(9),
                  canRequestFocus: false,
                  onTap: _busy ? null : _use,
                  child: SizedBox(
                    height: 40,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          _chosen is _Silence ? "Keep it silent" : "Use here",
                          style: 14.0.chrome(
                            weight: 650,
                            color: _busy ? _soft : _panel,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          Icons.keyboard_return_rounded,
                          size: 16,
                          color: _busy ? _soft : _panel,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.arrowDown): () => _step(1),
      const SingleActivator(LogicalKeyboardKey.arrowUp): () => _step(-1),
      const SingleActivator(LogicalKeyboardKey.enter): _use,
      const SingleActivator(LogicalKeyboardKey.numpadEnter): _use,
    },
    child: Align(
      alignment: Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Material(
          key: const ValueKey("sound_chooser"),
          color: _panel,
          elevation: 8,
          shadowColor: const Color(0x80000000),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: ChromeColors.line),
          ),
          child: SizedBox(
            width: 388,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _head(),
                _search(),
                const SizedBox(height: 8),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: _list(),
                  ),
                ),
                if (_studio.error case final error?)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 6, 18, 8),
                    child: Text(
                      error,
                      style: 12.0.chrome(color: const Color(0xFFFFBDAE)),
                    ),
                  ),
                _foot(),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _SilenceTile extends StatelessWidget {
  const _SilenceTile({
    required this.selected,
    required this.onTap,
    required this.trailing,
    super.key,
  });

  final bool selected;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 1),
    child: Material(
      color: selected ? const Color(0xFF2B2A3C) : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: selected ? const BorderSide(color: _iris) : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        canRequestFocus: false,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          child: Row(
            children: [
              const SizedBox.square(
                dimension: 28,
                child: Icon(Icons.volume_off_rounded, size: 18, color: _soft),
              ),
              const SizedBox(width: 10),
              const Expanded(child: SoundTitle("No sound here")),
              ?trailing,
            ],
          ),
        ),
      ),
    ),
  );
}
