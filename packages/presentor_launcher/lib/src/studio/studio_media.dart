part of "studio_browser.dart";

/// One row of Media: a sound of the talk or the library, or a result of the
/// Freesound search that is in neither.
typedef _Item = ({StudioSound? sound, FreesoundHit? hit});

class _Media extends StatefulWidget {
  const _Media({
    required this.studio,
    required this.words,
    required this.finderOf,
    this.initial,
  });
  final StudioController studio;
  final String? initial;

  /// What it searches for when it opens.
  final String words;

  /// Makes its own Freesound search, or gives null where there is none.
  final FreesoundFinder? Function() finderOf;
  @override
  State<_Media> createState() => _MediaState();
}

class _MediaState extends State<_Media> {
  StudioController get studio => widget.studio;
  String get root => studio.session.file.folders.library;
  final profiles = <String, MediaProfile>{};
  final labels = <String, MediaLabels>{};
  final failed = <String>{};
  final checked = <String>{};
  late final search = TextEditingController(text: widget.words);
  final searchFocus = FocusNode(debugLabel: "studio media search");
  late final FreesoundFinder? finder = widget.finderOf();
  late Set<String> local;
  late SoundLibrary library;
  late Map<String, StudioSound> sounds;
  late List<StudioSound> sorted;
  late Map<String, Set<String>> suggestions;
  late Map<String, Set<String>> memberships;
  late Map<String, Set<ClipTrack>> tracks;

  void _read() {
    local = {for (final s in studio.assets) s.hash};
    library = studio.layer.library;
    sounds = {...library.sounds, for (final s in studio.assets) s.hash: s};
    sorted = sounds.values.byName;
    suggestions = {for (final s in sorted) s.hash: mediaWords(s.name)};
    memberships = _memberships();
    tracks = _tracks();
  }

  Map<String, Set<String>> _memberships() {
    final groups = <String, Set<String>>{};
    for (final g in library.groups.entries) {
      for (final s in g.value) {
        (groups[s.hash] ??= {}).add(g.key);
      }
    }
    return groups;
  }

  Map<String, Set<ClipTrack>> _tracks() {
    final used = <String, Set<ClipTrack>>{for (final h in sounds.keys) h: {}};
    for (final p in studio.timeline.clips) {
      used[p.sound.hash]?.add(p.clip.track);
    }
    return used;
  }

  late String? current = widget.initial ?? sorted.firstOrNull?.hash;

  /// The Freesound result at hand, over [current].
  int? hitId;
  static const _online = "Freesound";
  String filter = "All";
  String? similar;
  String? tag;
  final unavailable = <String>{};
  bool busy = false;
  int done = 0;
  String? error;
  final focus = FocusNode();
  final editor = GlobalKey<_SourceEditorState>();

  @override
  void initState() {
    super.initState();
    _read();
    studio.addListener(_previewChanged);
    finder?.addListener(_found);
    if (widget.words.isNotEmpty) unawaited(finder?.search(widget.words));
    _load();
  }

  void _found() => setState(() {});

  /// Whether what is typed is searched for on Freesound too.
  bool get asksOnline =>
      finder != null &&
      similar == null &&
      tag == null &&
      (filter == _online || filter == "All");

  bool get showsOnline =>
      asksOnline &&
      !selecting &&
      (filter == _online || search.text.trim().isNotEmpty);

  void _typed() {
    setState(() {});
    finder?.type(asksOnline ? search.text : "");
  }

  StudioSound? _soundOf(FreesoundHit hit) => library.sounds.values
      .where((sound) => sound.source == hit.source)
      .firstOrNull;

  /// What the search found on Freesound, a result that was saved as the sound
  /// it became.
  List<_Item> get online => [
    if (showsOnline)
      for (final hit in finder!.hits)
        switch (_soundOf(hit)) {
          null => (sound: null, hit: hit),
          final sound => (sound: sound, hit: null),
        },
  ];

  bool _isCurrent(_Item item) =>
      hitId == null ? item.sound?.hash == current : item.hit?.id == hitId;

  void _choose(_Item item) {
    focus.requestFocus();
    setState(() {
      hitId = item.hit?.id;
      current = item.sound?.hash ?? current;
    });
  }

  void _play(_Item item, {Duration? from}) {
    _choose(item);
    if (item.sound case final sound?) {
      return studio.audition(sound, from: from);
    }
    if (item.hit case final hit?) finder?.listen(hit, from: from);
  }

  /// Saves [hit] to the library and chooses the sound it became.
  Future<StudioSound?> _keep(FreesoundHit hit) async {
    final sound = await finder?.add(hit);
    if (!mounted || sound == null) return null;
    setState(() {
      _read();
      hitId = null;
      current = sound.hash;
    });
    unawaited(_label(sound.hash).then((_) => _index(sound)));
    return sound;
  }

  Future<void> _keepAndInsert(FreesoundHit hit, ClipTrack track) async {
    final sound = await _keep(hit);
    if (!mounted || sound == null) return;
    studio.insert(sound, track, studio.playhead);
    Navigator.pop(context);
  }

  String? playing;
  void _previewChanged() {
    if (studio.playing || studio.listening) finder?.playedOver();
    final next = studio.auditioning?.hash;
    if (next != playing) setState(() => playing = next);
  }

  @override
  void dispose() {
    studio.removeListener(_previewChanged);
    finder?.dispose();
    scroll.dispose();
    searchFocus.dispose();
    focus.dispose();
    search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    for (final h in sounds.keys) {
      if (!mounted) return;
      await _label(h);
    }
    if (!mounted) return;
    setState(() {});
    for (final s in sounds.values) {
      if (!mounted) return;
      await _index(s);
    }
  }

  Future<void> _label(String h) async {
    try {
      labels[h] = await readLabels(root, h);
    } on Object {
      failed.add(h);
    }
  }

  Future<void> _index(StudioSound s) async {
    final folder = local.contains(s.hash)
        ? studio.session.file.folders.talk
        : root;
    if (s.length <= 60.seconds) {
      try {
        profiles[s.hash] = await indexAudio(root, s.hash, "$folder/${s.file}");
      } on Object {
        unavailable.add(s.hash);
      }
    }
    if (mounted) setState(() => done++);
  }

  Set<String> kinds(String h) => memberships[h] ?? const {};
  Set<String> tags(String h) => labels[h]?.tags ?? suggestions[h]!;
  String location(String h) => local.contains(h)
      ? library.sounds.containsKey(h)
            ? "Talk + Library"
            : "Talk"
      : "Library";
  List<StudioSound> get visible {
    final all = similar == null
        ? sorted
        : [for (final h in profiles[similar]!.nearest(profiles)) sounds[h]!];
    final query = search.text.toLowerCase().trim().split(RegExp(r"\s+"));
    final result = all.where((s) {
      final h = s.hash;
      if (tag != null && !tags(h).contains(tag)) return false;
      final collections = labels[h]?.collections ?? <String>{};
      final match = switch (filter) {
        "All" => true,
        _online => false,
        "Talk" => local.contains(h),
        "Library" => library.sounds.containsKey(h),
        "Unused" => tracks[h]!.isEmpty,
        "Untagged" => tags(h).isEmpty,
        _ => collections.contains(filter.substring(2)),
      };
      if (!match || search.text.trim().isEmpty) return match;
      final words = [
        s.name,
        ...tags(h),
        ...?profiles[h]?.descriptors,
        ...kinds(h),
        ...collections,
        ...tracks[h]!.map((t) => t.label),
      ].join(" ").toLowerCase();
      return query.every(words.contains);
    }).toList();
    if (similar != null) return result;
    if (order != "Recording") {
      result.sort((a, b) {
        final comparison = order == "Length"
            ? a.length.compareTo(b.length)
            : (tracks[a.hash]!.firstOrNull?.label ?? "~").compareTo(
                tracks[b.hash]!.firstOrNull?.label ?? "~",
              );
        return comparison != 0 ? comparison : a.name.compareTo(b.name);
      });
    }
    return descending ? result.reversed.toList() : result;
  }

  Future<String?> _ask(String title, String initial) async {
    var value = initial;
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: _panel,
        title: Text(title, style: 16.0.chrome(weight: 600)),
        content: TextFormField(
          initialValue: initial,
          autofocus: true,
          style: 14.0.chrome(),
          onChanged: (v) => value = v,
          onFieldSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, value),
            child: const Text("Save"),
          ),
        ],
      ),
    );
  }

  Future<void> _save(
    Set<String> ids,
    MediaLabels Function(String, MediaLabels) change,
  ) async {
    if (busy || !mounted) return;
    setState(() => busy = true);
    try {
      for (final h in ids) {
        final old = labels[h];
        if (old == null) throw StateError("Metadata unavailable");
        final updated = change(h, old);
        await writeLabels(root, h, updated);
        labels[h] = updated;
      }
    } on Object {
      error =
          "Could not save all changes. Check permissions in the sounds folder.";
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          if (tag != null && !sounds.keys.any((h) => tags(h).contains(tag))) {
            tag = null;
          }
          if (filter.startsWith("★ ") &&
              !labels.values.any(
                (l) => l.collections.contains(filter.substring(2)),
              )) {
            filter = "All";
          }
        });
      }
    }
  }

  Future<void> _edit(Set<String> ids, {bool collections = false}) async {
    final batch = ids.length > 1;
    final first = ids.first;
    final initial = collections ? labels[first]!.collections : tags(first);
    final name = collections ? "collections" : "tags";
    final answer = await _ask(
      "${batch ? 'Add' : 'Edit'} $name · comma separated",
      batch ? "" : initial.join(", "),
    );
    if (answer == null || !mounted) return;
    final words = answer
        .split(",")
        .map((v) => v.trim())
        .where((v) => v.isNotEmpty)
        .toSet();
    await _save(
      ids,
      (h, l) => MediaLabels(
        tags: collections ? l.tags : {if (batch) ...tags(h), ...words},
        collections: collections
            ? {if (batch) ...l.collections, ...words}
            : l.collections,
        saved: l.saved,
      ),
    );
  }

  Widget _action(String title, VoidCallback? run, {bool active = false}) =>
      TextButton(
        style: TextButton.styleFrom(
          backgroundColor: active ? _chosen : null,
          foregroundColor: active ? _iris : _soft,
          disabledForegroundColor: _line,
          minimumSize: const Size(0, 32),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        onPressed: run,
        child: Text(
          title,
          style: TextStyle(
            fontFamily: ibmPlexSansFamily,
            fontSize: 13,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      );

  final _audible = <String, (double, double)>{};

  (double, double) _bounds(List<double> data) {
    final a = data.indexWhere((v) => v > .025);
    if (a < 0) return (0, 1);
    final b = data.lastIndexWhere((v) => v > .025);
    return (a / data.length, (b + 1) / data.length);
  }

  String order = "Recording";
  bool descending = false;
  double _rowHeight(double height) {
    if (height < 100) return 54;
    final count = (height / 54).round();
    return (height / count).clamp(48.0, 66.0);
  }

  bool selecting = false;
  bool allTags = false;
  final destinations = <String, ClipTrack>{};

  final scroll = ScrollController();
  final previews = <String, Future<List<double>?>>{};
  static const _ink = Color(0xFF13161C);
  static const _surface = Color(0xFF1E222B);

  void _browse(String name, {String? word}) {
    filter = name;
    tag = word;
    similar = null;
    if (name == _online) {
      searchFocus.requestFocus();
    } else {
      search.clear();
      focus.requestFocus();
    }
    _typed();
  }

  Widget _nav(
    String name,
    IconData icon,
    int? count, {
    String? title,
    String? word,
  }) {
    final active = similar == null && filter == name && word == tag;
    return Padding(
      padding: const EdgeInsets.only(bottom: 1),
      child: Material(
        borderRadius: BorderRadius.circular(7),
        color: active ? _chosen : Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(7),
          onTap: () => _browse(name, word: word),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Row(
              children: [
                Icon(icon, size: 17, color: active ? _iris : _soft),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title ?? name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: 13.0.chrome(
                      color: active ? _iris : ChromeColors.text,
                      weight: active ? 600 : 450,
                    ),
                  ),
                ),
                if (count != null && (word == null || count > 1))
                  Text(
                    "$count",
                    style: 12.0.chrome(color: active ? _iris : _soft),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _rail() {
    final counts = <String, int>{};
    final collections = <String, int>{};
    for (final h in sounds.keys) {
      for (final t in tags(h)) {
        counts[t] = (counts[t] ?? 0) + 1;
      }
      for (final c in labels[h]?.collections ?? const <String>{}) {
        collections[c] = (collections[c] ?? 0) + 1;
      }
    }
    final words = counts.keys.toList()..sort();
    Widget heading(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(10, 21, 0, 9),
      child: Text(title, style: 12.0.chrome(color: _soft, weight: 600)),
    );
    return ColoredBox(
      color: _ink,
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 5, 0, 22),
            child: Row(
              children: [
                const Icon(
                  Icons.library_music_outlined,
                  color: _iris,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Text("Media", style: 21.0.chrome(weight: 600)),
              ],
            ),
          ),
          _nav(
            "All",
            Icons.graphic_eq_rounded,
            sounds.length,
            title: "All audio",
          ),
          _nav(
            "Talk",
            Icons.slideshow_rounded,
            local.length,
            title: "This talk",
          ),
          _nav(
            "Library",
            Icons.folder_open_rounded,
            library.sounds.length,
            title: "Library",
          ),
          if (finder != null) _nav(_online, Icons.public_rounded, null),
          _nav(
            "Unused",
            Icons.layers_clear_outlined,
            tracks.values.where((t) => t.isEmpty).length,
          ),
          if (collections.isNotEmpty) heading("Collections"),
          for (final c in collections.keys.toList()..sort())
            _nav("★ $c", Icons.folder_outlined, collections[c], title: c),
          heading("Tags"),
          _nav(
            "Untagged",
            Icons.label_off_outlined,
            sounds.keys.where((h) => tags(h).isEmpty).length,
          ),
          for (final t in allTags ? words : {...words.take(3), ?tag})
            _nav("All", Icons.tag, counts[t] ?? 0, title: t, word: t),
          if (words.length > 3)
            Align(
              alignment: Alignment.centerLeft,
              child: _action(
                allTags ? "Show fewer tags" : "Show all ${words.length} tags",
                () => setState(() => allTags = !allTags),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tool(String title, IconData icon, VoidCallback? run) => IconButton(
    tooltip: title,
    icon: Icon(icon, size: 19),
    color: _soft,
    disabledColor: _line,
    onPressed: run,
  );

  Widget _toolbar(bool wide, int count) => SizedBox(
    height: 62,
    child: Row(
      children: [
        if (!wide)
          PopupMenuButton<String>(
            tooltip: "Browse media",
            icon: const Icon(Icons.menu, color: _soft),
            color: _surface,
            onSelected: (name) => name.startsWith("#")
                ? _browse("All", word: name.substring(1))
                : _browse(name),
            itemBuilder: (_) => [
              for (final name in {
                "All",
                "Talk",
                "Library",
                if (finder != null) _online,
                "Unused",
                "Untagged",
                for (final l in labels.values)
                  for (final c in l.collections) "★ $c",
                for (final h in sounds.keys)
                  for (final t in tags(h)) "#$t",
              })
                PopupMenuItem(
                  value: name,
                  child: Text(name, style: 14.0.chrome()),
                ),
            ],
          ),
        if (wide) const SizedBox(width: 20),
        if (!wide && (filter != "All" || tag != null))
          Flexible(
            child: _action(
              "${tag ?? filter} ×",
              () => _browse("All"),
              active: true,
            ),
          ),
        if (selecting) ...[
          Expanded(
            child: Text("${checked.length} selected", style: 14.0.chrome()),
          ),
          _action(
            "Add tags",
            checked.isEmpty || busy ? null : () => _edit({...checked}),
          ),
          _action(
            "Add to collection",
            checked.isEmpty || busy
                ? null
                : () => _edit({...checked}, collections: true),
          ),
        ] else if (similar != null)
          Expanded(
            child: Row(
              children: [
                _tool(
                  "Back to all audio",
                  Icons.arrow_back_rounded,
                  () => _browse("All"),
                ),
                Expanded(
                  child: Text(
                    "Similar to ${sounds[similar]!.name}",
                    overflow: TextOverflow.ellipsis,
                    style: 16.0.chrome(weight: 600),
                  ),
                ),
              ],
            ),
          )
        else ...[
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 430),
                child: SizedBox(
                  height: 36,
                  child: TextField(
                    key: const ValueKey("media:search"),
                    controller: search,
                    focusNode: searchFocus,
                    onChanged: (_) => _typed(),
                    onEditingComplete: () {},
                    onSubmitted: (words) {
                      if (asksOnline) unawaited(finder?.search(words));
                    },
                    style: 14.0.chrome(),
                    textAlignVertical: TextAlignVertical.center,
                    decoration: InputDecoration(
                      isDense: true,
                      filled: true,
                      fillColor: _ink,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: EdgeInsets.zero,
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        size: 19,
                        color: _soft,
                      ),
                      hintText: filter == _online
                          ? "Search Freesound"
                          : finder == null
                          ? "Search audio, tags or collections"
                          : "Search audio, tags or Freesound",
                      hintStyle: 13.0.chrome(color: _soft),
                      suffixIcon: search.text.isEmpty
                          ? null
                          : _tool("Clear search", Icons.close, () {
                              search.clear();
                              _typed();
                            }),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          if (wide && search.text.isNotEmpty)
            Text(
              "$count ${count == 1 ? 'source' : 'sources'}",
              style: 12.0.chrome(color: _soft),
            ),
        ],
        const SizedBox(width: 10),
        if (filter != _online)
          _action(
            selecting ? "Done" : "Select",
            () => setState(() {
              selecting = !selecting;
              checked.clear();
            }),
            active: selecting,
          ),
        _tool("Close Media", Icons.close_rounded, () => Navigator.pop(context)),
        const SizedBox(width: 8),
      ],
    ),
  );

  final onlineHead = GlobalKey();

  /// Scrolls the row at [index], of which [mine] stand above the Freesound
  /// results, into view.
  void _reveal(int index, int mine) {
    if (!scroll.hasClients) return;
    final height = scroll.position.viewportDimension;
    final extent = _rowHeight(height);
    final head = index < mine
        ? 0.0
        : onlineHead.currentContext?.size?.height ?? 0.0;
    final top = index * extent + head;
    final bottom = top + extent - height;
    if (top < scroll.offset) {
      scroll.jumpTo(top);
    } else if (bottom > scroll.offset) {
      scroll.jumpTo(min(bottom, scroll.position.maxScrollExtent));
    }
  }

  bool get _roomy => MediaQuery.sizeOf(context).width >= 660;

  Widget _columns({
    required Widget name,
    required Widget preview,
    required Widget track,
    required Widget length,
  }) => Row(
    children: [
      Expanded(flex: 5, child: name),
      if (_roomy)
        Expanded(
          flex: 4,
          child: Padding(
            padding: const EdgeInsets.only(right: 24),
            child: preview,
          ),
        ),
      if (_roomy) SizedBox(width: 104, child: track),
      SizedBox(
        width: 64,
        child: Align(alignment: Alignment.centerRight, child: length),
      ),
      const SizedBox(width: 20),
    ],
  );

  /// The frame of a row: its play button, its name over [detail], and the
  /// other columns.
  Widget _row({
    required Key key,
    required _Item item,
    required bool selected,
    required String name,
    required SoundPlayback playback,
    required Widget detail,
    required Widget preview,
    required Widget track,
    required Duration length,
    Widget? check,
  }) => Material(
    color: selected ? _chosen : Colors.transparent,
    child: InkWell(
      key: key,
      onTap: () => _choose(item),
      child: Row(
        children: [
          Container(width: 3, color: selected ? _iris : Colors.transparent),
          const SizedBox(width: 7),
          ?check,
          IconButton(
            tooltip: "Preview $name",
            icon: _playIcon(
              playback,
              selected || playback != SoundPlayback.silent ? _iris : _soft,
            ),
            onPressed: () => _play(item),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _columns(
              name: Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: 14.0.chrome(weight: 600),
                    ),
                    const SizedBox(height: 2),
                    detail,
                  ],
                ),
              ),
              preview: SizedBox(height: 28, child: preview),
              track: track,
              length: Text(
                length.browserLabel,
                style: 13.0.chrome(color: _soft),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  static Widget _playIcon(SoundPlayback playback, [Color? color]) =>
      switch (playback) {
        SoundPlayback.silent => Icon(
          Icons.play_arrow_rounded,
          size: 19,
          color: color,
        ),
        SoundPlayback.loading => const SizedBox.square(
          dimension: 15,
          child: CircularProgressIndicator(strokeWidth: 2, color: _iris),
        ),
        SoundPlayback.sounding => Icon(
          Icons.stop_rounded,
          size: 19,
          color: color,
        ),
      };

  static const _unused = Color(0xFFD4C9FF);

  Widget _hitRow(FreesoundHit hit, bool selected) {
    final adding = finder!.adding == hit.id;
    return _row(
      key: ValueKey("media:hit:${hit.id}"),
      item: (sound: null, hit: hit),
      selected: selected,
      name: audioTitle(hit.name),
      playback: finder!.playbackOf(hit),
      detail: Text(
        hit.author,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: 12.0.chrome(color: _soft),
      ),
      preview: FutureBuilder(
        key: ValueKey(hit.id),
        future: finder!.waveOf(hit),
        builder: (_, drawn) => switch (drawn.data) {
          null => const Divider(color: _line),
          final peaks => Stack(
            fit: StackFit.expand,
            children: [
              Center(
                child: Container(
                  height: 1,
                  color: _unused.withValues(alpha: .25),
                ),
              ),
              CustomPaint(
                painter: StudioWavePainter(
                  color: _unused,
                  strokeWidth: 1.55,
                  peaks: peaks,
                  from: 0,
                  to: 1,
                ),
              ),
            ],
          ),
        },
      ),
      track: Align(
        alignment: Alignment.centerLeft,
        child: Tooltip(
          message: "Save to Library",
          child: InkWell(
            key: ValueKey("media:save:${hit.id}"),
            borderRadius: BorderRadius.circular(7),
            canRequestFocus: false,
            onTap: finder!.busy ? null : () => _keep(hit),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 7, 10, 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.bookmark_add_outlined,
                    size: 17,
                    color: _iris,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    adding ? "Saving" : "Save",
                    style: 13.0.chrome(color: _iris),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      length: hit.length,
    );
  }

  Widget _list(List<StudioSound> rows, List<_Item> online, _Item? chosen) {
    if (rows.isEmpty && !showsOnline) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.library_music_outlined, size: 34, color: _soft),
            const SizedBox(height: 12),
            Text(
              sounds.isEmpty
                  ? "Import audio in Studio to get started."
                  : "No matching recordings",
              style: 15.0.chrome(),
            ),
            if (sounds.isNotEmpty)
              _action("Show all audio", () => _browse("All")),
          ],
        ),
      );
    }
    Widget title(String name) {
      final label = Text(name, style: 12.0.chrome(color: _soft));
      if (name == "Waveform" || similar != null) return label;
      return Align(
        alignment: name == "Length"
            ? Alignment.centerRight
            : Alignment.centerLeft,
        child: InkWell(
          onTap: () => setState(() {
            descending = order == name && !descending;
            order = name;
          }),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(child: label),
              if (order == name)
                Icon(
                  descending
                      ? Icons.arrow_downward_rounded
                      : Icons.arrow_upward_rounded,
                  size: 14,
                  color: _iris,
                ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(selecting ? 112 : 68, 4, 0, 10),
          child: _columns(
            name: title("Recording"),
            preview: title("Waveform"),
            track: title("Track"),
            length: title("Length"),
          ),
        ),
        const Divider(height: 1, color: _line),
        Expanded(
          child: LayoutBuilder(
            builder: (_, box) {
              final extent = _rowHeight(box.maxHeight);
              return Scrollbar(
                controller: scroll,
                thumbVisibility: true,
                thickness: 4,
                child: CustomScrollView(
                  controller: scroll,
                  key: ValueKey((
                    filter,
                    similar,
                    tag,
                    search.text,
                    order,
                    descending,
                  )),
                  slivers: [
                    SliverFixedExtentList.builder(
                      itemExtent: extent,
                      itemCount: rows.length,
                      itemBuilder: (_, index) => _soundRow(
                        rows[index],
                        rows[index].hash == chosen?.sound?.hash,
                      ),
                    ),
                    if (showsOnline)
                      SliverToBoxAdapter(
                        child: Padding(
                          key: onlineHead,
                          padding: const EdgeInsets.fromLTRB(12, 6, 20, 0),
                          child: FreesoundResults(
                            finder: finder!,
                            query: search.text.trim(),
                            lists: false,
                            onSearch: (words) {
                              search.text = words;
                              setState(() {});
                              unawaited(finder!.search(words));
                            },
                            onListen: (_) {},
                            onAdd: (_) {},
                            added: (_) => null,
                          ),
                        ),
                      ),
                    SliverFixedExtentList.builder(
                      itemExtent: extent,
                      itemCount: online.length,
                      itemBuilder: (_, index) => switch (online[index]) {
                        (:final sound?, hit: _) => _soundRow(
                          sound,
                          sound.hash == chosen?.sound?.hash,
                        ),
                        (sound: _, :final hit?) => _hitRow(
                          hit,
                          hit.id == chosen?.hit?.id,
                        ),
                        _ => const SizedBox(),
                      },
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _soundRow(StudioSound s, bool selected) {
    final h = s.hash;
    final mark = studio.sourceRange(s);
    final track = tracks[h]!.firstOrNull;
    final color = track?.tint ?? _unused;
    return _row(
      key: ValueKey("media:row:$h"),
      item: (sound: s, hit: null),
      selected: selected,
      name: s.name,
      playback: studio.auditioning?.hash == h
          ? SoundPlayback.sounding
          : SoundPlayback.silent,
      length: s.length,
      check: !selecting
          ? null
          : SizedBox(
              width: 44,
              child: Checkbox(
                value: checked.contains(h),
                activeColor: _iris,
                checkColor: _panel,
                side: const BorderSide(color: _soft),
                onChanged: busy || labels[h] == null
                    ? null
                    : (v) => setState(() {
                        if (v ?? false) {
                          checked.add(h);
                        } else {
                          checked.remove(h);
                        }
                      }),
              ),
            ),
      detail: Row(
        children: [
          Icon(
            local.contains(h)
                ? Icons.slideshow_rounded
                : Icons.folder_open_rounded,
            size: 13,
            color: _soft,
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              location(h),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: 12.0.chrome(color: _soft),
            ),
          ),
          if (tags(h).isNotEmpty) ...[
            Container(
              height: 11,
              width: 1,
              color: const Color(0xFF515563),
              margin: const EdgeInsets.symmetric(horizontal: 9),
            ),
            Flexible(
              flex: 3,
              child: Text(
                tags(h).join("  ·  "),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: 12.0.chrome(color: _soft, weight: 400),
              ),
            ),
          ],
        ],
      ),
      preview: FutureBuilder(
        key: ValueKey(h),
        future: previews.putIfAbsent(h, () => studio.sourcePeaks(s)),
        builder: (_, snapshot) {
          final data = snapshot.data;
          if (data == null || data.isEmpty) {
            return const Divider(color: _line);
          }
          final bounds = mark == null && !selected
              ? _audible.putIfAbsent(h, () => _bounds(data))
              : (0.0, 1.0);
          return Stack(
            fit: StackFit.expand,
            children: [
              Center(
                child: Container(
                  height: 1,
                  color: color.withValues(alpha: .14),
                ),
              ),
              if (mark != null)
                LayoutBuilder(
                  builder: (_, box) => Padding(
                    padding: EdgeInsets.only(
                      left:
                          box.maxWidth *
                          mark.start.inMicroseconds /
                          s.length.inMicroseconds,
                      right:
                          box.maxWidth *
                          (1 -
                              mark.end.inMicroseconds /
                                  s.length.inMicroseconds),
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: .17),
                        border: Border.symmetric(
                          vertical: BorderSide(color: color),
                        ),
                      ),
                    ),
                  ),
                ),
              CustomPaint(
                painter: StudioWavePainter(
                  color: color,
                  strokeWidth: 1.55,
                  peaks: data,
                  from: bounds.$1,
                  to: bounds.$2,
                ),
              ),
            ],
          );
        },
      ),
      track: Text(
        track == null ? "Unused" : tracks[h]!.map((t) => t.label).join(", "),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: 13.0.chrome(
          color: track == null ? const Color(0xFFBBC1CF) : color,
        ),
      ),
    );
  }

  Widget _details(StudioSound s, bool wide) {
    final h = s.hash;
    final l = labels[h];
    final p = profiles[h];
    final range = studio.sourceRange(s);
    final canEdit = l != null && !busy;
    final protected =
        tracks[h]!.any((t) => t != ClipTrack.sound && t != ClipTrack.pick) ||
        tags(
          h,
        ).any({"music", "voice", "speech", "narration", "dialogue"}.contains);
    final regions = protected ? const <MediaRange>[] : p?.ranges ?? [];
    final groups = kinds(h);
    final playing = studio.auditioning?.hash == h;
    Widget take(String name, MediaRange r) => _action(name, () {
      studio.markSource(s, r.start.ms, r.end.ms);
      focus.requestFocus();
      setState(() {});
    }, active: range?.start == r.start.ms && range?.end == r.end.ms);
    Future<void> save() async {
      if (l == null || range == null) return;
      final name = (await _ask(
        "Name this range",
        "Take ${l.saved.length + 1}",
      ))?.trim();
      if (name == null || name.isEmpty || !mounted) return;
      await _save(
        {h},
        (_, old) => MediaLabels(
          tags: old.tags,
          collections: old.collections,
          saved: {
            ...old.saved,
            name: (
              start: range.start.inMilliseconds,
              end: range.end.inMilliseconds,
            ),
          },
        ),
      );
    }

    final track =
        destinations[h] ??
        tracks[h]!.where(insertTracks.contains).firstOrNull ??
        (tracks[h]!.contains(ClipTrack.voice)
            ? ClipTrack.narration
            : ClipTrack.sound);
    void findSimilar() {
      tag = null;
      similar = h;
      filter = "All";
      search.clear();
      _typed();
    }

    final more = PopupMenuButton<String>(
      tooltip: "Recording options",
      icon: const Icon(Icons.more_horiz, color: _soft),
      color: _field,
      shape: _menuShape,
      onSelected: (action) {
        switch (action) {
          case "Edit tags":
            _edit({h});
          case "Edit collections":
            _edit({h}, collections: true);
          case "Reset suggestions":
            _save(
              {h},
              (_, old) =>
                  MediaLabels(collections: old.collections, saved: old.saved),
            );
          case "Show in sidebar":
            Navigator.pop(context, h);
          case "Find similar":
            findSimilar();
        }
      },
      itemBuilder: (_) => [
        for (final action in [
          "Show in sidebar",
          if (p != null && p.features.isNotEmpty) "Find similar",
          if (canEdit) ...[
            "Edit tags",
            "Edit collections",
            if (l.tags != null) "Reset suggestions",
          ],
        ])
          PopupMenuItem(
            value: action,
            height: 38,
            child: Text(action, style: 13.0.chrome()),
          ),
      ],
    );
    final title = Row(
      children: [
        Expanded(
          child: Text(
            s.name,
            style: 19.0.chrome(weight: 600),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        more,
      ],
    );
    final cue = Text(
      groups.isEmpty
          ? "${location(h)}   ${s.length.browserLabel}"
          : "Auto sound   /   ${groups.join(', ')}",
      style: 12.0.chrome(color: _soft),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        title,
        const SizedBox(height: 8),
        cue,
        const SizedBox(height: 16),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final word in tags(h))
              Material(
                color: _button,
                borderRadius: BorderRadius.circular(6),
                child: InkWell(
                  onTap: () => _browse("All", word: word),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(9, 5, 5, 5),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            word,
                            style: 12.0.chrome(),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          tooltip: "Remove $word",
                          style: IconButton.styleFrom(
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            minimumSize: Size.zero,
                            maximumSize: const Size(25, 28),
                          ),
                          constraints: const BoxConstraints.tightFor(
                            width: 26,
                            height: 28,
                          ),
                          padding: EdgeInsets.zero,
                          icon: const Icon(Icons.close, size: 13, color: _soft),
                          onPressed: !canEdit
                              ? null
                              : () => _save(
                                  {h},
                                  (_, old) => MediaLabels(
                                    tags: {...tags(h)}..remove(word),
                                    collections: old.collections,
                                    saved: old.saved,
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Tooltip(
              message: "Edit tags",
              child: wide || tags(h).isEmpty
                  ? _action("+ Tag", canEdit ? () => _edit({h}) : null)
                  : SizedBox.square(
                      dimension: 28,
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        onPressed: canEdit ? () => _edit({h}) : null,
                        icon: const Icon(Icons.add, size: 17, color: _iris),
                      ),
                    ),
            ),
          ],
        ),
        if (l != null && l.collections.isNotEmpty)
          Text(l.collections.join(", "), style: 12.0.chrome(color: _soft)),
        if (failed.contains(h))
          Text("Cannot read metadata", style: 12.0.chrome(color: _soft)),
        if (unavailable.contains(h))
          Text("Analysis unavailable", style: 12.0.chrome(color: _soft)),
      ],
    );
    final insert = _insertButton(
      track,
      onInsert: () {
        studio.insert(s, track, studio.playhead);
        Navigator.pop(context);
      },
      onTrack: (t) => setState(() => destinations[h] = t),
    );
    final wave = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            _playButton(
              playing ? SoundPlayback.sounding : SoundPlayback.silent,
              () => studio.audition(s),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    if (l?.saved.isNotEmpty != true && wide)
                      Text(
                        range == null ? "Full recording" : "Preview selection",
                        style: 13.0.chrome(color: _soft),
                      ),

                    for (final e
                        in l?.saved.entries ??
                            const <MapEntry<String, MediaRange>>[]) ...[
                      take(e.key, e.value),
                      _tool(
                        "Remove range",
                        Icons.close,
                        canEdit
                            ? () => _save(
                                {h},
                                (_, old) => MediaLabels(
                                  tags: old.tags,
                                  collections: old.collections,
                                  saved: {...old.saved}..remove(e.key),
                                ),
                              )
                            : null,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (range != null)
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFF57596C)),
                  foregroundColor: _iris,
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(7),
                  ),
                ),
                onPressed: canEdit ? save : null,
                icon: const Icon(Icons.bookmark_border_rounded, size: 16),
                label: Text("Save range", style: 13.0.chrome(color: _iris)),
              ),
            const SizedBox(width: 8),
            insert,
          ],
        ),
        const SizedBox(height: 8),
        if (regions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(7, 0, 7, 5),
            child: LayoutBuilder(
              builder: (_, box) {
                double left(MediaRange r) =>
                    ((r.start + r.end) /
                                2 /
                                s.length.inMilliseconds *
                                box.maxWidth -
                            36)
                        .clamp(
                          0.0,
                          box.maxWidth > 72 ? box.maxWidth - 72 : 0.0,
                        );
                final spaced =
                    box.maxWidth >= 72 &&
                    List.generate(
                      regions.length - 1,
                      (i) => left(regions[i + 1]) - left(regions[i]),
                    ).every((v) => v >= 74);
                if (!spaced) {
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final (i, r) in regions.indexed)
                          take("Take ${i + 1}", r),
                      ],
                    ),
                  );
                }
                return SizedBox(
                  height: 32,
                  child: Stack(
                    children: [
                      for (final (i, r) in regions.indexed)
                        Positioned(
                          left: left(r),
                          width: 72,
                          child: take("Take ${i + 1}", r),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        if (s.length >= 1.ms)
          _SourceEditor(
            key: editor,
            studio: studio,
            sound: s,
            onChanged: () => setState(() {}),
            onFocus: focus.requestFocus,
            waveHeight: regions.isEmpty ? (wide ? 80 : 62) : (wide ? 66 : 54),
          ),
      ],
    );
    return _frame(info, wave, wide);
  }

  Widget _insertButton(
    ClipTrack track, {
    required VoidCallback? onInsert,
    required ValueChanged<ClipTrack> onTrack,
  }) => Material(
    color: _iris,
    borderRadius: BorderRadius.circular(7),
    clipBehavior: Clip.antiAlias,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: "Add to ${track.label} at the playhead",
          child: InkWell(
            key: const ValueKey("media:insert"),
            onTap: studio.recording ? null : onInsert,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
              child: Text(
                "Add to ${track.label}",
                style: 13.0.chrome(color: _ink, weight: 600),
              ),
            ),
          ),
        ),
        const SizedBox(
          width: 1,
          height: 19,
          child: ColoredBox(color: Color(0x44252439)),
        ),
        PopupMenuButton<ClipTrack>(
          tooltip: "Choose destination track",
          color: _field,
          shape: _menuShape,
          onSelected: onTrack,
          itemBuilder: (_) => [
            for (final t in insertTracks)
              PopupMenuItem(
                value: t,
                child: _MenuLine(icon: t.icon, color: t.tint, label: t.label),
              ),
          ],
          child: const Padding(
            padding: EdgeInsets.all(9),
            child: Icon(Icons.expand_more, size: 17, color: _ink),
          ),
        ),
      ],
    ),
  );

  Widget _playButton(SoundPlayback playback, VoidCallback? onTap) =>
      IconButton.outlined(
        tooltip: "Play selection",
        style: IconButton.styleFrom(
          shape: const CircleBorder(),
          side: const BorderSide(color: _iris),
          foregroundColor: _iris,
        ),
        onPressed: onTap,
        icon: _playIcon(playback),
      );

  /// The details of a Freesound result: who made it, and its waveform to
  /// listen from.
  Widget _hitDetails(FreesoundHit hit, bool wide) {
    final finder = this.finder!;
    final track = destinations[hit.source] ?? ClipTrack.sound;
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          audioTitle(hit.name),
          style: 19.0.chrome(weight: 600),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 8),
        Text(
          "${hit.length.browserLabel} by ${hit.author}",
          style: 12.0.chrome(color: _soft),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            const Icon(Icons.public_rounded, size: 15, color: _iris),
            const SizedBox(width: 6),
            Text("Freesound, CC0", style: 12.0.chrome(color: _soft)),
          ],
        ),
        const SizedBox(height: 12),
      ],
    );
    final wave = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            _playButton(
              finder.playbackOf(hit),
              finder.busy ? null : () => _play((sound: null, hit: hit)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                finder.problem ?? "",
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: 12.0.chrome(color: const Color(0xFFFFBDAE)),
              ),
            ),
            MoreLikeButton(hit: hit, finder: finder),
            _action("Save", finder.busy ? null : () => _keep(hit)),
            const SizedBox(width: 8),
            _insertButton(
              track,
              onInsert: finder.busy ? null : () => _keepAndInsert(hit, track),
              onTrack: (t) => setState(() => destinations[hit.source] = t),
            ),
          ],
        ),
        const SizedBox(height: 12),
        FreesoundWave(
          hit: hit,
          finder: finder,
          onJump: (hit, from) => _play((sound: null, hit: hit), from: from),
          height: wide ? 80 : 62,
        ),
        const SizedBox(height: 4),
        SoundRuler(hit.length),
        const SizedBox(height: 8),
      ],
    );
    return _frame(info, wave, wide);
  }

  Widget _frame(Widget info, Widget wave, bool wide) => DecoratedBox(
    decoration: const BoxDecoration(
      color: _surface,
      border: Border(left: BorderSide(color: _iris, width: 3)),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
      child: MediaQuery.sizeOf(context).width >= 750
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: wide ? 275 : 268, child: info),
                SizedBox(width: wide ? 24 : 16),
                Expanded(child: wave),
              ],
            )
          : Column(mainAxisSize: MainAxisSize.min, children: [info, wave]),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final online = this.online;
    final kept = {for (final item in online) ?item.sound?.hash};
    final mine = [
      for (final sound in visible)
        if (!kept.contains(sound.hash)) sound,
    ];
    final rows = <_Item>[
      for (final sound in mine) (sound: sound, hit: null),
      ...online,
    ];
    final chosen = rows.where(_isCurrent).firstOrNull ?? rows.firstOrNull;
    return Dialog(
      backgroundColor: _panel,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: _line),
      ),
      insetPadding: const EdgeInsets.all(18),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1160, maxHeight: 810),
        child: Focus(
          focusNode: focus,
          autofocus: true,
          onKeyEvent: (_, e) {
            if (!focus.hasPrimaryFocus || chosen == null || e is KeyUpEvent) {
              return KeyEventResult.ignored;
            }
            final key = e.logicalKey;
            if (key == LogicalKeyboardKey.space) {
              if (e is KeyDownEvent) _play(chosen);
            } else if (key == LogicalKeyboardKey.keyI ||
                key == LogicalKeyboardKey.keyO) {
              if (HardwareKeyboard.instance.isAltPressed &&
                  key == LogicalKeyboardKey.keyI) {
                editor.currentState?.clear();
              } else {
                editor.currentState?.mark(
                  start: key == LogicalKeyboardKey.keyI,
                );
              }
            } else if (key == LogicalKeyboardKey.arrowDown ||
                key == LogicalKeyboardKey.arrowUp) {
              final index =
                  (rows.indexOf(chosen) +
                          (key == LogicalKeyboardKey.arrowDown ? 1 : -1))
                      .clamp(0, rows.length - 1);
              _choose(rows[index]);
              _reveal(index, mine.length);
            } else {
              return KeyEventResult.ignored;
            }
            return KeyEventResult.handled;
          },
          child: LayoutBuilder(
            builder: (_, size) {
              final wide = size.maxWidth >= 820;
              return Column(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        if (wide) SizedBox(width: 196, child: _rail()),
                        Expanded(
                          child: Column(
                            children: [
                              _toolbar(wide, rows.length),
                              if (error != null)
                                Text(error!, style: 12.0.chrome(color: _soft)),
                              SizedBox(
                                height: 2,
                                child: done < sounds.length
                                    ? Tooltip(
                                        message:
                                            "Indexing $done of ${sounds.length}",
                                        child: LinearProgressIndicator(
                                          value: done / sounds.length,
                                          minHeight: 2,
                                          color: _iris,
                                          backgroundColor: _line,
                                        ),
                                      )
                                    : null,
                              ),
                              Expanded(child: _list(mine, online, chosen)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (chosen != null) ...[
                    const Divider(height: 1, color: _line),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: size.maxHeight * .55,
                      ),
                      child: SingleChildScrollView(
                        child: switch (chosen) {
                          (:final sound?, hit: _) => _details(sound, wide),
                          (sound: _, :final hit?) => _hitDetails(hit, wide),
                          _ => null,
                        },
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
