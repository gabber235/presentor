import "dart:async";
import "dart:math";

import "package:flutter/foundation.dart";
import "package:flutter/gestures.dart";
import "package:flutter/rendering.dart";
import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/media_index.dart";
import "package:presentor_launcher/src/studio/media_store_none.dart"
    if (dart.library.io) "package:presentor_launcher/src/studio/media_store_io.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/studio_freesound.dart";
import "package:presentor_launcher/src/studio/studio_freesound_results.dart";
import "package:presentor_launcher/src/studio/studio_session.dart";
import "package:presentor_launcher/src/studio/studio_sound_ideas.dart";
import "package:presentor_launcher/src/studio/studio_sound_tile.dart";
import "package:presentor_launcher/src/studio/studio_time.dart";
import "package:presentor_launcher/src/studio/studio_wave_painter.dart";

part "studio_media.dart";
part "studio_source_editor.dart";

const _panel = Color(0xFF191C23);
const _line = Color(0xFF32353F);
const _soft = Color(0xFFAAB1C1);
const _iris = Color(0xFFC4B8FF);
const _field = Color(0xFF262A33);
const _button = Color(0xFF2C303A);

const _chosen = Color(0xFF323047);

const _menuShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(6)),
  side: BorderSide(color: _line),
);

/// The tracks the browser groups the talk's audio by, in the order of the
/// timeline. A pick is left out: it plays a sound of the library.
const browserTracks = [
  ClipTrack.narration,
  ClipTrack.voice,
  ClipTrack.sound,
  ClipTrack.music,
];

/// The tracks a sound of the browser can be added to at the playhead. A
/// track with one clip per key, such as a stage's voice take, is left out:
/// its clip belongs to its stage, not to a time.
final insertTracks = [
  for (final track in browserTracks)
    if (!track.onePerKey) track,
];

/// How the browser names and draws a track.
extension BrowserTrack on ClipTrack {
  /// The track's name in the browser.
  String get label => switch (this) {
    ClipTrack.narration => "Narration",
    ClipTrack.voice => "Voice",
    ClipTrack.sound => "Sounds",
    ClipTrack.pick => "Picks",
    ClipTrack.music => "Music",
  };

  /// The track's color, as its lane on the timeline has it.
  Color get tint => switch (this) {
    ClipTrack.narration || ClipTrack.voice => const Color(0xFF75DFCA),
    ClipTrack.sound || ClipTrack.pick => const Color(0xFFF5BE83),
    ClipTrack.music => const Color(0xFF98B8FF),
  };

  /// The track's icon.
  IconData get icon => switch (this) {
    ClipTrack.narration => Icons.record_voice_over_rounded,
    ClipTrack.voice => Icons.mic_rounded,
    ClipTrack.sound || ClipTrack.pick => Icons.graphic_eq_rounded,
    ClipTrack.music => Icons.music_note_rounded,
  };
}

OutlineInputBorder _fieldEdge(Color color) => OutlineInputBorder(
  borderRadius: BorderRadius.circular(8),
  borderSide: BorderSide(color: color),
);

enum _Source {
  talk("Talk"),
  library("Library");

  const _Source(this.label);

  final String label;
}

class _Group {
  const _Group(this.source, this.title, this.track, this.sounds);

  final _Source source;
  final String title;

  /// The track its sounds play on, or null for sounds that play nowhere.
  final ClipTrack? track;
  final List<StudioSound> sounds;

  String get id => "${source.name}:$title";

  String get label => audioTitle(title);
}

/// One row of the list: a sound in a group. The same sound in another
/// group, such as a talk's sound the library holds too, is another row.
typedef _Entry = ({_Group group, StudioSound sound});

extension on _Entry {
  String get id => "${group.id}:${sound.hash}";
}

extension on ClipTrack {
  ClipTrack get orNarration => onePerKey ? ClipTrack.narration : this;
}

extension on Iterable<StudioSound> {
  List<StudioSound> get byName => [...this]
    ..sort((a, b) {
      final names = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return names != 0 ? names : a.hash.compareTo(b.hash);
    });
}

/// The studio's audio browser: the talk's audio and the folder's sound
/// library in groups that fold, with a search over both. It is made for a
/// panel 240 to 320 wide and fills the size it is given.
///
/// A click chooses a sound, which says nothing to the inspector: what is
/// chosen here is the browser's own. The play button of a sound auditions
/// it, or stops it ([StudioEditing.audition]). A sound goes to the
/// timeline by a drag, as a [Draggable] whose data is its [StudioSound]
/// for the timeline to accept, or at the playhead
/// ([StudioEditing.insert]): with the button its row shows under the mouse,
/// on the track of the button below the list, which its menu changes, or on a track of the menu a secondary click
/// opens. A search goes on to Freesound's CC0 sounds once the typing pauses
/// ([FreesoundResults]); a result is added to the sound library, which every
/// talk of the folder shares. Once a sound is placed the keys are the
/// studio's again: the focus goes to the [Focus] around the browser.
///
/// It draws again only when the studio's audio, clips or audition change,
/// not while the playhead moves.
///
/// | Key | Action |
/// | --- | --- |
/// | Up, Down | Choose the sound above or below |
/// | Enter | Add the chosen sound at the playhead |
/// | Down in the search | Move to the list |
/// | Enter in the search | Search Freesound from Library at once, else move to the list |
/// | Escape in the search | Clear the search, then leave it |
class StudioBrowser extends StatefulWidget {
  /// Creates the browser of [studio]; [onImport] asks for audio files to
  /// add to the talk.
  const StudioBrowser({
    required this.studio,
    required this.onImport,
    this.freesound = platformFreesound,
    this.ideas = systemSoundIdeas,
    super.key,
  });

  /// The studio whose audio it shows.
  final StudioController studio;

  /// Asks for audio files to add to the talk.
  final VoidCallback onImport;

  /// What the Freesound search runs over, or null to offer none, as on the
  /// web. Nothing is asked of it until the presenter types a search.
  final FreesoundTransport? freesound;

  /// Names sounds for words that say what happens on a slide.
  final SoundIdeas ideas;

  @override
  State<StudioBrowser> createState() => _StudioBrowserState();
}

class _StudioBrowserState extends State<StudioBrowser> {
  final _query = TextEditingController();
  final _searchFocus = FocusNode(debugLabel: "studio browser search");
  final _listFocus = FocusNode(debugLabel: "studio browser list");
  final _sourceEditor = GlobalKey<_SourceEditorState>();
  final _chosenRow = GlobalKey(debugLabel: "studio browser chosen");
  final _folded = <String>{};
  _Source _source = _Source.talk;
  String? _chosenId;

  /// The Freesound result at hand, which is no sound to choose until saved.
  int? _hitId;
  late bool _editingSource;
  bool _dockFolded = false;
  bool _docked = true;
  ClipTrack? _track;

  late StudioLayer _layer;
  late List<StudioSound> _assets;
  String? _auditioning;
  late bool _tries = _studio.triesSounds;
  late Map<String, ClipTrack> _playedOn;
  late Map<_Source, List<_Group>> _all;
  Widget? _tree;
  FreesoundFinder? _finder;

  StudioController get _studio => widget.studio;

  @override
  void initState() {
    super.initState();
    _read();
    _studio.addListener(_onStudio);
    _query.addListener(_onQuery);
    _listFocus.addListener(_redraw);
    _finder = _finderOf()?..addListener(_redraw);
  }

  void _onQuery() {
    _finder?.type(_query.text);
    _redraw();
  }

  FreesoundFinder? _finderOf() {
    final transport = widget.freesound;
    final session = _studio.session;
    final read = session.readAudio;
    if (transport == null || read == null) return null;
    return FreesoundFinder(
      Freesound(transport, read),
      ideas: widget.ideas,
      onAdd: (sound, path) =>
          session.file.addToLibrary(sound, path, group: Freesound.group),
      player: switch ((session.previewFile, session.previewStream)) {
        (final file?, final stream?) => (
          play: (path, from, length, sound) => _hear(
            sound,
            length,
            (gain, talk) => file(path, from, length, gain, talk),
          ),
          stream: (bytes, length, sound) => _hear(
            sound,
            length,
            (gain, talk) => stream(bytes, length, gain, talk),
          ),
          stop: () async {
            _tried = false;
            if (_studio.trying) return _studio.endTry();
            await session.audio.stop();
          },
          peaks: session.filePeaks ?? (_, _) async => null,
        ),
        _ => null,
      },
    );
  }

  /// Whether a result of Freesound is heard with the slide.
  bool _tried = false;

  /// Lets [start] play a result of Freesound at the level [sound] would play
  /// at once placed, with the slide when the studio tries sounds and else
  /// alone. Gives how long it still takes to sound.
  Future<Duration> _hear(
    StudioSound? sound,
    Duration length,
    Future<void> Function(double gain, StudioBackdrop? talk) start,
  ) async {
    if (_studio.recording) {
      throw const FreesoundFailure("Stop recording to listen");
    }
    if (_studio.playing) _studio.togglePlay();
    _studio.stopPreview();
    final gain = sound == null ? 0.0 : _studio.previewLevel(sound);
    if (_studio.triesSounds) {
      return _studio.tryWith(length, (talk) {
        _tried = true;
        return start(gain, talk);
      });
    }
    await start(gain, null);
    return Duration.zero;
  }

  @override
  void didUpdateWidget(StudioBrowser old) {
    super.didUpdateWidget(old);
    if (old.studio == widget.studio) return;
    old.studio.removeListener(_onStudio);
    widget.studio.addListener(_onStudio);
    _finder?.dispose();
    _finder = _finderOf()
      ?..addListener(_redraw)
      ..type(_query.text);
    _read();
    _tree = null;
  }

  @override
  void reassemble() {
    super.reassemble();
    _tree = null;
  }

  @override
  void dispose() {
    _studio.removeListener(_onStudio);
    _finder?.dispose();
    _query.dispose();
    _searchFocus.dispose();
    _listFocus.dispose();
    super.dispose();
  }

  void _redraw([VoidCallback? change]) => setState(() {
    change?.call();
    _tree = null;
  });

  void _onStudio() {
    if (_tried && !_studio.trying) {
      _tried = false;
      _finder?.playedOver();
    }
    if (!_tried && !_studio.trying && _studio.playing || _studio.listening) {
      _finder?.playedOver();
    }
    if (_tries != _studio.triesSounds) {
      _redraw(() => _tries = _studio.triesSounds);
    }
    final auditioning = _studio.auditioning?.hash;
    final same =
        identical(_studio.layer.library, _layer.library) &&
        listEquals(_studio.layer.clips, _layer.clips) &&
        listEquals(_studio.assets, _assets);
    final editing = _studio.waveform != null;
    if (same && auditioning == _auditioning && editing == _editingSource) {
      return;
    }
    _editingSource = editing;
    _redraw(same ? () => _auditioning = auditioning : _read);
  }

  void _read() {
    _editingSource = _studio.waveform != null;
    _layer = _studio.layer;
    _assets = _studio.assets;
    _auditioning = _studio.auditioning?.hash;
    _playedOn = {};
    for (final track in browserTracks) {
      for (final clip in _layer.clips) {
        final hash = clip.sound.hash;
        if (clip.track != track || hash == null) continue;
        _playedOn.putIfAbsent(hash, () => track);
      }
    }
    final library = _layer.library;
    final grouped = {
      for (final group in library.groups.values)
        for (final sound in group) sound.hash,
    };
    final groups = [
      for (final track in browserTracks)
        _Group(
          _Source.talk,
          track.label,
          track,
          _assets.where((sound) => _playedOn[sound.hash] == track).byName,
        ),
      _Group(
        _Source.talk,
        "Unused",
        null,
        _assets.where((sound) => !_playedOn.containsKey(sound.hash)).byName,
      ),
      for (final name in library.groups.keys.toList()..sort())
        _Group(
          _Source.library,
          name,
          ClipTrack.sound,
          library.groupOf(name).byName,
        ),
      _Group(
        _Source.library,
        "Ungrouped",
        ClipTrack.sound,
        library.sounds.values
            .where((sound) => !grouped.contains(sound.hash))
            .byName,
      ),
    ];
    _all = {
      for (final source in _Source.values)
        source: [
          for (final group in groups)
            if (group.source == source && group.sounds.isNotEmpty) group,
        ],
    };
  }

  String get _search => _query.text.trim().toLowerCase();

  /// The groups the list shows: those of the tab, or with a search those
  /// of every source that hold a match.
  List<_Group> get _groups {
    final search = _search;
    if (search.isEmpty) return _all[_source]!;
    final added = _added;
    return [
      for (final group in _all.values.expand((groups) => groups))
        if (group.sounds
                .where(
                  (sound) =>
                      !(group.source == _Source.library &&
                          added.contains(sound)) &&
                      (sound.name.toLowerCase().contains(search) ||
                          audioTitle(
                            sound.name,
                          ).toLowerCase().contains(search)),
                )
                .toList()
            case final found when found.isNotEmpty)
          _Group(group.source, group.title, group.track, found),
      if (added.isNotEmpty) _addedGroup(added),
    ];
  }

  /// The sounds of the library that the Freesound results on show became,
  /// which are rows among those results instead of in their own group.
  List<StudioSound> get _added {
    final finder = _finder;
    if (finder == null || _search.isEmpty) return const [];
    return [for (final hit in finder.hits) ?_soundOf(hit)];
  }

  StudioSound? _soundOf(FreesoundHit hit) => _layer.library.sounds.values
      .where((sound) => sound.source == hit.source)
      .firstOrNull;

  static const _results = "Freesound results";

  _Group _addedGroup(List<StudioSound> sounds) =>
      _Group(_Source.library, _results, ClipTrack.sound, sounds);

  bool _open(_Group group) => _search.isNotEmpty || !_folded.contains(group.id);

  List<_Entry> _listed(List<_Group> groups) => [
    for (final group in groups)
      if (_open(group))
        for (final sound in group.sounds) (group: group, sound: sound),
  ];

  _Entry? _chosenOf(List<_Group> groups) {
    for (final entry in _listed(groups)) {
      if (entry.id == _chosenId) return entry;
    }
    return null;
  }

  ClipTrack _trackOf(_Entry entry) =>
      _track ??
      (_playedOn[entry.sound.hash] ?? entry.group.track ?? ClipTrack.sound)
          .orNarration;

  Future<void> _media() async {
    unawaited(_finder?.silence());
    final tries = _studio.triesSounds;
    _studio.triesSounds = false;
    final hash = await showDialog<String>(
      context: context,
      barrierColor: const Color(0xED090B10),
      builder: (_) => _Media(
        studio: _studio,
        initial: _chosenOf(_groups)?.sound.hash,
        words: _query.text.trim(),
        finderOf: _finderOf,
      ),
    );
    if (!mounted) return;
    _studio.triesSounds = tries;
    unawaited(_finder?.reloadKey());
    if (_studio.auditioning != null) _studio.stopPreview();
    _redraw();
    if (hash == null) return;
    _query.clear();
    for (final source in _Source.values) {
      for (final entry in _listedAll(_all[source]!)) {
        if (entry.sound.hash != hash) continue;
        _redraw(() {
          _source = source;
          _folded.remove(entry.group.id);
          _chosenId = null;
        });
        _choose(entry);
        return;
      }
    }
  }

  Iterable<_Entry> _listedAll(List<_Group> groups) sync* {
    for (final group in groups) {
      for (final sound in group.sounds) {
        yield (group: group, sound: sound);
      }
    }
  }

  void _mark(_Entry entry) {
    if (_chosenId == entry.id) return;
    _redraw(() {
      _chosenId = entry.id;
      _hitId = null;
      _track = null;
    });
    _reveal();
  }

  /// Scrolls the row at hand clear of the edges of the list, and of the
  /// heading that stays above it.
  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final row = _chosenRow.currentContext;
    if (row == null) return;
    final position = Scrollable.of(row).position;
    final box = row.findRenderObject()! as RenderBox;
    final offset = _offsetOf(row);
    if (offset == null) return;
    final top = offset - position.pixels;
    final editor = _docked ? null : _sourceEditor.currentContext;
    final below = editor == null ? 0.0 : editor.size!.height + _Fading.edge;
    final bottom = top + box.size.height + below + _Fading.edge;
    final down = max(0.0, bottom - position.viewportDimension);
    final by = min(down, _docked ? top - _GroupView.heading : top);
    if (by == 0) return;
    final to = position.pixels + by;
    position.jumpTo(
      (_docked && by > 0 ? _clearOf(to, offset) : to).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
  });

  /// The first offset from [to] on at which the heading that stays above the
  /// list cuts no row, up to where the row at [last] stands under it.
  double _clearOf(double to, double last) {
    var clear = last - _GroupView.heading;
    void visit(Element element) {
      if (element.widget is! _SoundRow) return element.visitChildren(visit);
      final at = _offsetOf(element);
      if (at == null || at - _GroupView.heading < to) return;
      clear = min(clear, at - _GroupView.heading);
    }

    context.visitChildElements(visit);
    return clear;
  }

  /// How far [row] is from the start of the list, seen or not.
  static double? _offsetOf(BuildContext row) {
    final group = row
        .findAncestorRenderObjectOfType<RenderSliverToBoxAdapter>();
    final box = row.findRenderObject();
    if (group == null || box is! RenderBox) return null;
    return group.constraints.precedingScrollExtent +
        box.localToGlobal(Offset.zero, ancestor: group.child).dy;
  }

  FreesoundHit? get _hit {
    final finder = _finder;
    if (finder == null || _search.isEmpty) return null;
    return finder.hits
        .where((hit) => hit.id == _hitId && _soundOf(hit) == null)
        .firstOrNull;
  }

  void _take(FreesoundHit hit) {
    if (_hitId == hit.id) return;
    _redraw(() {
      _hitId = hit.id;
      _chosenId = null;
      _track = null;
    });
    _reveal();
  }

  void _listenTo(FreesoundHit hit, {Duration? from}) {
    _take(hit);
    _finder?.listen(hit, from: from);
  }

  void _jumpTo(FreesoundHit hit, Duration from) => _listenTo(hit, from: from);

  /// Places [entry] from its own row, which it then is the chosen one of.
  void _insertRow(_Entry entry) {
    _mark(entry);
    _insert(entry, _trackOf(entry));
  }

  void _insertHit(FreesoundHit hit) {
    _take(hit);
    unawaited(_saveAndInsert(hit, _track ?? ClipTrack.sound));
  }

  /// Saves [hit] to the library and puts it on [track] at the playhead.
  Future<void> _saveAndInsert(FreesoundHit hit, ClipTrack track) async {
    final sound = await _add(hit);
    if (!mounted || sound == null) return;
    _insert((group: _addedGroup([sound]), sound: sound), track);
  }

  void _choose(_Entry entry) {
    _listFocus.requestFocus();
    _mark(entry);
  }

  /// Searches Freesound for [words], as the search field then says.
  void _searchFreesound(String words) {
    if (_query.text.trim() != words) _query.text = words;
    _searchFocus.requestFocus();
    unawaited(_finder?.search(words));
  }

  /// Adds [hit] to the library and chooses it, ready to be placed.
  Future<StudioSound?> _add(FreesoundHit hit) async {
    final sound = await _finder?.add(hit);
    if (!mounted || sound == null) return null;
    _redraw(_read);
    final entry = (group: _addedGroup([sound]), sound: sound);
    if (_added.contains(sound)) _choose(entry);
    return sound;
  }

  void _submit() {
    final words = _query.text.trim();
    final finder = _finder;
    if (finder != null &&
        _source == _Source.library &&
        words.isNotEmpty &&
        (finder.words != words || finder.problem != null)) {
      return _searchFreesound(words);
    }
    _toList();
  }

  void _step(int by) {
    final listed = _listed(_groups);
    if (listed.isEmpty) return;
    final at = listed.indexWhere((entry) => entry.id == _chosenId);
    final next = at < 0 ? (by > 0 ? 0 : listed.length - 1) : at + by;
    _choose(listed[next.clamp(0, listed.length - 1)]);
  }

  void _toList() {
    final groups = _groups;
    final entry = _chosenOf(groups) ?? _listed(groups).firstOrNull;
    if (entry != null) _choose(entry);
  }

  /// Gives the keys back to what is around the browser, the studio.
  void _toStudio() {
    final around = Focus.maybeOf(context, createDependency: false);
    if (around != null) return around.requestFocus();
    FocusManager.instance.primaryFocus?.unfocus();
  }

  void _insert(_Entry entry, ClipTrack track) {
    if (_editingSource) return;
    _studio.insert(entry.sound, track, _studio.playhead);
    _toStudio();
  }

  KeyEventResult _onListKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || !node.hasPrimaryFocus) {
      return KeyEventResult.ignored;
    }
    final editor = _sourceEditor.currentState;
    final keys = HardwareKeyboard.instance;
    if (editor != null && !keys.isMetaPressed && !keys.isControlPressed) {
      switch (event.logicalKey) {
        case LogicalKeyboardKey.keyI || LogicalKeyboardKey.keyO:
          if (keys.isAltPressed) {
            editor.clear();
          } else {
            editor.mark(start: event.logicalKey == LogicalKeyboardKey.keyI);
          }
          return KeyEventResult.handled;
        case LogicalKeyboardKey.escape:
          if (editor.cancelDrag()) return KeyEventResult.handled;
          _toStudio();
          return KeyEventResult.handled;
        default:
          break;
      }
    }
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowUp:
        _step(-1);
      case LogicalKeyboardKey.arrowDown:
        _step(1);
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter:
        final entry = _chosenOf(_groups);
        if (entry != null && event is KeyDownEvent) {
          _insert(entry, _trackOf(entry));
        }
      case LogicalKeyboardKey.backspace || LogicalKeyboardKey.delete:
        break;
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  KeyEventResult _onSearchKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.escape:
        _query.text.isEmpty ? _toStudio() : _query.clear();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowDown:
        _toList();
        return KeyEventResult.handled;
    }
    final keys = HardwareKeyboard.instance;
    final shortcut = keys.isControlPressed || keys.isMetaPressed;
    final edits =
        event.character != null ||
        event.logicalKey == LogicalKeyboardKey.backspace ||
        event.logicalKey == LogicalKeyboardKey.delete;
    return edits && !shortcut
        ? KeyEventResult.skipRemainingHandlers
        : KeyEventResult.ignored;
  }

  Future<void> _menu(_Entry entry, Offset at) async {
    _choose(entry);
    final picked = await showMenu<({ClipTrack? track})>(
      context: context,
      color: _field,
      shape: _menuShape,
      position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy),
      items: [
        PopupMenuItem(
          key: const ValueKey("browser:menu:audition"),
          value: (track: null),
          child: _MenuLine(
            icon: _auditioning == entry.sound.hash
                ? Icons.stop_rounded
                : Icons.play_arrow_rounded,
            color: _iris,
            label: _auditioning == entry.sound.hash ? "Stop" : "Audition",
          ),
        ),
        if (!_editingSource) const PopupMenuDivider(color: _line),
        if (!_editingSource)
          for (final track in insertTracks)
            PopupMenuItem(
              key: ValueKey("browser:menu:${track.name}"),
              value: (track: track),
              child: _MenuLine(
                icon: track.icon,
                color: track.tint,
                label: "Insert in ${track.label} at playhead",
              ),
            ),
      ],
    );
    if (!mounted || picked == null) return;
    final track = picked.track;
    if (track == null) return _studio.audition(entry.sound);
    _insert(entry, track);
  }

  @override
  Widget build(BuildContext context) => _tree ??= _draw();

  /// Below this height the source editor stands in the list under its sound,
  /// as the list would have no room above it.
  static const _roomy = 460.0;

  Widget _draw() => Material(
    key: const ValueKey("browser"),
    color: _panel,
    child: LayoutBuilder(
      builder: (context, size) =>
          _body(docked: _docked = size.maxHeight >= _roomy),
    ),
  );

  Widget _editorOf(StudioSound sound, {_Dock? dock}) => _SourceEditor(
    key: _sourceEditor,
    studio: _studio,
    sound: sound,
    onChanged: _redraw,
    onFocus: _listFocus.requestFocus,
    dock: dock,
  );

  Widget _body({required bool docked}) {
    final groups = _groups;
    final chosen = _chosenOf(groups);
    final hit = _hit;
    void fold() => _redraw(() => _dockFolded = !_dockFolded);
    final searching = _search.isNotEmpty;
    final finder = _finder;
    final offersFreesound =
        finder != null &&
        (searching || (_source == _Source.library && groups.isEmpty));
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFF101318),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: Row(
                      children: [
                        for (final source in _Source.values)
                          Expanded(
                            child: _Tab(
                              key: ValueKey("browser:tab:${source.name}"),
                              label: source.label,
                              on: source == _source,
                              onTap: () {
                                _query.clear();
                                _redraw(() => _source = source);
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _ToolButton(
                key: const ValueKey("browser:try"),
                message: _tries
                    ? "Hear sounds alone"
                    : "Hear sounds with the slide",
                icon: Icons.slideshow_rounded,
                on: _tries,
                onTap: () => _studio.triesSounds = !_tries,
              ),
              const SizedBox(width: 6),
              _ToolButton(
                key: const ValueKey("browser:import"),
                message: "Import audio into the talk",
                icon: Icons.file_download_outlined,
                onTap: () {
                  _redraw(() => _source = _Source.talk);
                  widget.onImport();
                },
              ),
              const SizedBox(width: 6),
              _ToolButton(
                key: const ValueKey("browser:media"),
                message: "Open Media",
                icon: Icons.open_in_full_rounded,
                onTap: _media,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: _onSearchKey,
            child: TextField(
              key: const ValueKey("browser:search"),
              controller: _query,
              focusNode: _searchFocus,
              style: 13.0.chrome(),
              cursorColor: _iris,
              onEditingComplete: () {},
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: const Color(0xFF101318),
                hintText: finder != null
                    ? "Search audio and Freesound"
                    : "Search audio",
                suffixIconConstraints: const BoxConstraints(
                  minWidth: 34,
                  minHeight: 36,
                ),
                suffixIcon: searching
                    ? Tooltip(
                        message: "Clear search",
                        child: _IconAction(
                          icon: Icons.close_rounded,
                          color: _soft,
                          size: 15,
                          onTap: _query.clear,
                        ),
                      )
                    : null,
                hintStyle: 13.0.chrome(weight: 450, color: _soft),
                hintMaxLines: 1,
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: _soft,
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 36,
                  minHeight: 36,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 10,
                ),
                border: _fieldEdge(_line),
                enabledBorder: _fieldEdge(_line),
                focusedBorder: _fieldEdge(_iris),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Focus(
              focusNode: _listFocus,
              onKeyEvent: _onListKey,
              child: groups.isEmpty && !offersFreesound
                  ? _Empty(
                      message: searching
                          ? "No matches"
                          : switch (_source) {
                              _Source.talk => "Drop audio here",
                              _Source.library => "No shared sounds yet",
                            },
                      onImport: searching || _source == _Source.library
                          ? null
                          : () => widget.onImport(),
                    )
                  : _Fading(
                      slivers: [
                        for (final (index, group)
                            in groups
                                .where((group) => group.title != _results)
                                .indexed)
                          _GroupView(
                            key: ValueKey("browser:group:${group.id}"),
                            title: searching
                                ? "${group.source.label}: ${group.label}"
                                : group.label,
                            track: group.track,
                            count: group.sounds.length,
                            open: _open(group),
                            first: index == 0,
                            pinned: docked,
                            apart: group.track == null,
                            onToggle: searching
                                ? null
                                : () => _redraw(() {
                                    if (!_folded.remove(group.id)) {
                                      _folded.add(group.id);
                                    }
                                  }),
                            children: [
                              for (final sound in group.sounds)
                                _row((
                                  group: group,
                                  sound: sound,
                                ), docked: docked),
                            ],
                          ),
                        if (offersFreesound)
                          SliverToBoxAdapter(
                            child: FreesoundResults(
                              finder: finder,
                              onListen: _listenTo,
                              onJump: _jumpTo,
                              onInsert: _editingSource ? null : _insertHit,
                              active: hit,
                              activeKey: _chosenRow,
                              waves: !docked,
                              query: _query.text.trim(),
                              onSearch: _searchFreesound,
                              onAdd: _add,
                              added: (hit) => switch (_soundOf(hit)) {
                                null => null,
                                final sound => _row((
                                  group: _addedGroup([sound]),
                                  sound: sound,
                                ), docked: docked),
                              },
                            ),
                          ),
                      ],
                    ),
            ),
          ),
          if (chosen != null && !_editingSource) ...[
            const SizedBox(height: 10),
            if (docked && chosen.sound.length >= 1.ms) ...[
              _editorOf(
                chosen.sound,
                dock: (folded: _dockFolded, onFold: fold),
              ),
              const SizedBox(height: 8),
            ],
            _InsertBar(
              label: "Insert at playhead",
              track: _trackOf(chosen),
              onInsert: () => _insert(chosen, _trackOf(chosen)),
              onTrack: (track) => _redraw(() => _track = track),
            ),
          ],
          if (hit != null && finder != null && !_editingSource) ...[
            const SizedBox(height: 10),
            if (docked) ...[
              FreesoundDock(
                hit: hit,
                finder: finder,
                onListen: () => _listenTo(hit),
                onJump: _jumpTo,
                folded: _dockFolded,
                onFold: fold,
              ),
              const SizedBox(height: 8),
            ],
            _InsertBar(
              label: "Save and insert",
              track: _track ?? ClipTrack.sound,
              onInsert: finder.busy
                  ? null
                  : () => _saveAndInsert(hit, _track ?? ClipTrack.sound),
              onTrack: (track) => _redraw(() => _track = track),
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(_Entry entry, {required bool docked}) {
    final sound = entry.sound;
    final chosen = _editingSource
        ? entry.sound.hash == _studio.waveform?.sound.hash
        : entry.id == _chosenId;
    final marks = _studio.sourceRange(sound);
    final row = _SoundRow(
      key: ValueKey("browser:sound:${sound.hash}"),
      rowKey: chosen && !_editingSource ? _chosenRow : null,
      markedLength: marks == null ? null : marks.end - marks.start,
      sound: sound,
      chosen: chosen,
      focused: _listFocus.hasFocus,
      playedOn: _playedOn[sound.hash],
      showsTrack: entry.group.source == _Source.library,
      auditioning: _auditioning == sound.hash,
      onChoose: () => _choose(entry),
      onDragStarted: () => _mark(entry),
      onDropped: _toStudio,
      onAudition: () => _studio.audition(sound),
      onMenu: (at) => _menu(entry, at),
      onInsert: _editingSource ? null : () => _insertRow(entry),
      added: entry.group.title == _results,
    );
    if (docked || !chosen || _editingSource || sound.length < 1.ms) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row,
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: _editorOf(sound),
        ),
      ],
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.label,
    required this.on,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: on,
    child: Material(
      color: on ? const Color(0xFF323543) : Colors.transparent,
      borderRadius: BorderRadius.circular(7),
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        canRequestFocus: false,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: 13.0.chrome(
              weight: on ? 600 : 500,
              color: on ? ChromeColors.text : _soft,
            ),
          ),
        ),
      ),
    ),
  );
}

class _IconAction extends StatelessWidget {
  const _IconAction({
    required this.icon,
    required this.color,
    required this.onTap,
    required this.size,
  });

  final IconData icon;
  final Color color;
  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(5),
      child: InkWell(
        borderRadius: BorderRadius.circular(5),
        canRequestFocus: false,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Icon(icon, size: size, color: color),
        ),
      ),
    );
  }
}

/// A list that scrolls and fades out at its bottom edge.
class _Fading extends StatelessWidget {
  const _Fading({required this.slivers});

  final List<Widget> slivers;

  /// How far a row at hand keeps from the edges of the list.
  static const edge = 6.0;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      CustomScrollView(
        scrollCacheExtent: const ScrollCacheExtent.pixels(100000),
        slivers: [
          ...slivers,
          const SliverToBoxAdapter(child: SizedBox(height: edge)),
        ],
      ),
      const Align(
        alignment: Alignment.bottomCenter,
        child: IgnorePointer(
          child: SizedBox(
            height: edge,
            width: double.infinity,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x00191C23), _panel],
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.message,
    required this.icon,
    required this.onTap,
    this.on = false,
    super.key,
  });

  final String message;
  final IconData icon;
  final VoidCallback onTap;

  /// Whether what it switches is on.
  final bool on;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: message,
    child: Material(
      color: _button,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        canRequestFocus: false,
        onTap: onTap,
        child: SizedBox.square(
          dimension: 36,
          child: Icon(icon, size: 17, color: on ? _iris : ChromeColors.text),
        ),
      ),
    ),
  );
}

class _GroupView extends StatelessWidget {
  const _GroupView({
    required this.title,
    required this.count,
    required this.open,
    required this.track,
    required this.first,
    required this.pinned,
    required this.apart,
    required this.onToggle,
    required this.children,
    super.key,
  });

  /// How high its heading is.
  static const heading = 28.0;

  final String title;
  final int count;
  final bool open;
  final ClipTrack? track;
  final bool first;

  /// Whether its heading stays while its sounds scroll.
  final bool pinned;

  /// Whether a line sets it apart from the groups above.
  final bool apart;
  final VoidCallback? onToggle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final header = Material(
      color: _panel,
      child: Semantics(
        button: true,
        expanded: open,
        child: InkWell(
          borderRadius: BorderRadius.circular(4),
          canRequestFocus: false,
          onTap: onToggle,
          child: Container(
            height: heading,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                AnimatedRotation(
                  turns: open ? 0.25 : 0,
                  duration: 120.ms,
                  child: const Icon(
                    Icons.chevron_right_rounded,
                    size: 14,
                    color: _soft,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  track?.icon ?? Icons.folder_outlined,
                  size: 15,
                  color: track?.tint ?? _iris,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: 12.0.chrome(color: _soft),
                  ),
                ),
                Text(
                  "$count",
                  style: 11.0.chrome(color: const Color(0xFF969EB0)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return SliverMainAxisGroup(
      slivers: [
        if (apart && !first)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(8, 8, 8, 5),
              child: Divider(height: 1, thickness: 1, color: _line),
            ),
          )
        else if (!first)
          const SliverToBoxAdapter(child: SizedBox(height: 3)),
        if (pinned)
          PinnedHeaderSliver(child: header)
        else
          SliverToBoxAdapter(child: header),
        if (open)
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [...children, const SizedBox(height: 2)],
            ),
          ),
      ],
    );
  }
}

class _SoundRow extends StatelessWidget {
  const _SoundRow({
    required this.sound,
    required this.chosen,
    required this.focused,
    required this.playedOn,
    required this.auditioning,
    required this.onChoose,
    required this.onDragStarted,
    required this.onDropped,
    required this.onAudition,
    required this.onMenu,
    required this.onInsert,
    required this.rowKey,
    required this.markedLength,
    required this.added,
    required this.showsTrack,
    super.key,
  });

  /// Whether it stands among search results it was added from.
  final bool added;

  /// Whether it marks the track it plays on, which its group already says
  /// in the talk.
  final bool showsTrack;

  final StudioSound sound;
  final bool chosen;
  final bool focused;
  final ClipTrack? playedOn;
  final bool auditioning;
  final VoidCallback onChoose;
  final VoidCallback onDragStarted;
  final VoidCallback onDropped;
  final VoidCallback onAudition;
  final ValueChanged<Offset> onMenu;
  final VoidCallback? onInsert;
  final GlobalKey? rowKey;
  final Duration? markedLength;

  @override
  Widget build(BuildContext context) {
    final track = playedOn;
    return Draggable<StudioSound>(
      data: sound,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      onDragStarted: onDragStarted,
      onDragCompleted: onDropped,
      feedback: _DragChip(
        sound: sound,
        track: track ?? ClipTrack.sound,
        length: markedLength ?? sound.length,
      ),
      child: Semantics(
        key: rowKey,
        button: true,
        selected: chosen,
        label: "${sound.name}, ${sound.length.browserLabel}",
        child: GestureDetector(
          onSecondaryTapUp: (details) => onMenu(details.globalPosition),
          child: SoundTile(
            title: audioTitle(sound.name),
            length: sound.length.listLabel,
            detail: sound.author,
            playback: auditioning
                ? SoundPlayback.sounding
                : SoundPlayback.silent,
            playKey: ValueKey("browser:audition:${sound.hash}"),
            onPlay: onAudition,
            onTap: onChoose,
            selected: chosen,
            focused: focused,
            cursor: SystemMouseCursors.grab,
            trailing: _mark(track),
            insert: switch (onInsert) {
              null => null,
              final insert => SoundInsert(
                key: ValueKey("browser:insert:${sound.hash}"),
                message: "Insert at playhead",
                onTap: insert,
              ),
            },
          ),
        ),
      ),
    );
  }

  Widget? _mark(ClipTrack? track) {
    if (track != null && showsTrack && !added) {
      return Semantics(
        key: ValueKey("browser:used:${sound.hash}"),
        label: "On the ${track.label} track",
        child: Icon(track.icon, size: 16, color: track.tint),
      );
    }
    if (!added) return null;
    return Semantics(
      label: "In Library",
      child: const SizedBox.square(
        dimension: 32,
        child: Icon(
          Icons.bookmark_added_rounded,
          size: 18,
          color: Color(0xFF7FD6A8),
        ),
      ),
    );
  }
}

class _DragChip extends StatelessWidget {
  const _DragChip({
    required this.sound,
    required this.track,
    required this.length,
  });
  final Duration length;

  final StudioSound sound;
  final ClipTrack track;

  @override
  Widget build(BuildContext context) {
    return Transform.translate(
      offset: const Offset(8, 8),
      child: Material(
        color: _chosen,
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
          side: const BorderSide(color: _iris),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(track.icon, size: 14, color: track.tint),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 180),
                child: Text(
                  sound.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: 12.0.chrome(),
                ),
              ),
              const SizedBox(width: 6),
              Text(length.browserLabel, style: 11.0.chrome(color: _soft)),
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuLine extends StatelessWidget {
  const _MenuLine({
    required this.icon,
    required this.color,
    required this.label,
  });

  final IconData icon;
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 8),
        Text(label, style: 13.0.chrome()),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.message, required this.onImport});

  final String message;
  final VoidCallback? onImport;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      key: const ValueKey("browser:empty"),
      child: Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 12),
        decoration: BoxDecoration(
          color: const Color(0xFF15181E),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: _line),
        ),
        child: Column(
          children: [
            Icon(
              onImport == null
                  ? Icons.library_music_outlined
                  : Icons.graphic_eq_rounded,
              size: 26,
              color: _iris,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: 13.0.chrome(
                color: ChromeColors.text,
                weight: 600,
                height: 1.4,
              ),
            ),
            if (onImport != null) ...[
              const SizedBox(height: 16),
              Material(
                color: _iris,
                borderRadius: BorderRadius.circular(6),
                child: InkWell(
                  key: const ValueKey("browser:empty:import"),
                  borderRadius: BorderRadius.circular(6),
                  canRequestFocus: false,
                  onTap: onImport,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    child: Text(
                      "Import audio",
                      style: 13.0.chrome(color: _panel, weight: 650),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InsertBar extends StatelessWidget {
  const _InsertBar({
    required this.label,
    required this.track,
    required this.onInsert,
    required this.onTrack,
  });

  final ClipTrack track;
  final String label;
  final VoidCallback? onInsert;
  final ValueChanged<ClipTrack> onTrack;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, size) {
        final roomy = size.maxWidth >= 260;
        return Row(
          spacing: 6,
          children: [
            Expanded(
              child: Material(
                color: _iris,
                borderRadius: BorderRadius.circular(9),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: const ValueKey("browser:insert"),
                  canRequestFocus: false,
                  onTap: onInsert,
                  child: SizedBox(
                    height: 40,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label,
                            style: 13.0.chrome(weight: 600, color: _panel),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Material(
              color: _button,
              borderRadius: BorderRadius.circular(9),
              clipBehavior: Clip.antiAlias,
              child: PopupMenuButton<ClipTrack>(
                key: const ValueKey("browser:track"),
                tooltip: "Choose the track",
                padding: EdgeInsets.zero,
                color: _field,
                shape: _menuShape,
                onSelected: onTrack,
                itemBuilder: (_) => [
                  for (final option in insertTracks)
                    PopupMenuItem(
                      key: ValueKey("browser:track:${option.name}"),
                      value: option,
                      child: _MenuLine(
                        icon: option.icon,
                        color: option.tint,
                        label: option == track
                            ? "${option.label} (now)"
                            : option.label,
                      ),
                    ),
                ],
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.fromLTRB(10, 0, 6, 0),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (roomy) ...[
                        Icon(track.icon, size: 15, color: track.tint),
                        const SizedBox(width: 6),
                      ],
                      Text("To ${track.label}", style: 13.0.chrome()),
                      const Icon(
                        Icons.expand_more_rounded,
                        size: 16,
                        color: _soft,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
