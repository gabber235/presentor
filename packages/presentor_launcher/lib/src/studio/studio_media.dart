part of "studio_browser.dart";

class _Media extends StatefulWidget {
  const _Media({required this.studio, this.initial});
  final StudioController studio;
  final String? initial;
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
  final search = TextEditingController();
  late final local = {for (final s in studio.assets) s.hash};
  late final library = studio.layer.library;
  late final sounds = {
    ...library.sounds,
    for (final s in studio.assets) s.hash: s,
  };
  late final sorted = sounds.values.byName;
  late final suggestions = {for (final s in sorted) s.hash: mediaWords(s.name)};
  late final memberships = _memberships();
  late final tracks = _tracks();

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
    studio.addListener(_previewChanged);
    _load();
  }

  String? playing;
  void _previewChanged() {
    final next = studio.auditioning?.hash;
    if (next != playing) setState(() => playing = next);
  }

  @override
  void dispose() {
    studio.removeListener(_previewChanged);
    scroll.dispose();
    focus.dispose();
    search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    for (final h in sounds.keys) {
      if (!mounted) return;
      try {
        labels[h] = await readLabels(root, h);
      } on Object {
        failed.add(h);
      }
    }
    if (!mounted) return;
    setState(() {});
    for (final s in sounds.values) {
      if (!mounted) return;
      final folder = local.contains(s.hash)
          ? studio.session.file.folders.talk
          : root;
      if (s.length <= 60.seconds) {
        try {
          profiles[s.hash] = await indexAudio(
            root,
            s.hash,
            "$folder/${s.file}",
          );
        } on Object {
          unavailable.add(s.hash);
        }
      }
      if (!mounted) return;
      setState(() => done++);
    }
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

  void _browse(String name, {String? word}) => setState(() {
    filter = name;
    tag = word;
    similar = null;
    search.clear();
    focus.requestFocus();
  });

  Widget _nav(
    String name,
    IconData icon,
    int count, {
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
                if (word == null || count > 1)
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
          _nav(
            "Unused",
            Icons.layers_clear_outlined,
            tracks.values.where((t) => t.isEmpty).length,
          ),
          if (collections.isNotEmpty) heading("Collections"),
          for (final c in collections.keys.toList()..sort())
            _nav("★ $c", Icons.folder_outlined, collections[c]!, title: c),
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
                    controller: search,
                    onChanged: (_) => setState(() {}),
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
                      hintText: "Search audio, tags or collections",
                      hintStyle: 13.0.chrome(color: _soft),
                      suffixIcon: search.text.isEmpty
                          ? null
                          : _tool(
                              "Clear search",
                              Icons.close,
                              () => setState(search.clear),
                            ),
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

  Widget _list(List<StudioSound> rows, String? selectedHash) {
    if (rows.isEmpty) {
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
    final wave = MediaQuery.sizeOf(context).width >= 660;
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

    Widget columns({
      required Widget name,
      required Widget preview,
      required Widget track,
      required Widget length,
    }) => Row(
      children: [
        Expanded(flex: 5, child: name),
        if (wave)
          Expanded(
            flex: 4,
            child: Padding(
              padding: const EdgeInsets.only(right: 24),
              child: preview,
            ),
          ),
        if (wave) SizedBox(width: 104, child: track),
        SizedBox(
          width: 64,
          child: Align(alignment: Alignment.centerRight, child: length),
        ),
        const SizedBox(width: 20),
      ],
    );
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(selecting ? 112 : 68, 4, 0, 10),
          child: columns(
            name: title("Recording"),
            preview: title("Waveform"),
            track: title("Track"),
            length: title("Length"),
          ),
        ),
        const Divider(height: 1, color: _line),
        Expanded(
          child: LayoutBuilder(
            builder: (_, box) => Scrollbar(
              controller: scroll,
              thumbVisibility: true,
              thickness: 4,
              child: ListView.builder(
                controller: scroll,
                key: ValueKey((
                  filter,
                  similar,
                  tag,
                  search.text,
                  order,
                  descending,
                )),
                itemExtent: _rowHeight(box.maxHeight),
                itemCount: rows.length,
                itemBuilder: (context, index) {
                  final s = rows[index];
                  final h = s.hash;
                  final selected = h == selectedHash;
                  final mark = studio.sourceRange(s);
                  final track = tracks[h]!.firstOrNull;
                  final color = track?.tint ?? const Color(0xFFD4C9FF);
                  final active = studio.auditioning?.hash == h;
                  void choose() {
                    focus.requestFocus();
                    setState(() => current = h);
                  }

                  return Material(
                    color: selected ? _chosen : Colors.transparent,
                    child: InkWell(
                      key: ValueKey("media:row:$h"),
                      onTap: choose,
                      child: Row(
                        children: [
                          Container(
                            width: 3,
                            color: selected ? _iris : Colors.transparent,
                          ),
                          const SizedBox(width: 7),
                          if (selecting)
                            SizedBox(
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
                          IconButton(
                            tooltip: "Preview ${s.name}",
                            icon: Icon(
                              active
                                  ? Icons.stop_rounded
                                  : Icons.play_arrow_rounded,
                              size: 19,
                              color: selected || active ? _iris : _soft,
                            ),
                            onPressed: () {
                              choose();
                              studio.audition(s);
                            },
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: columns(
                              name: Padding(
                                padding: const EdgeInsets.only(right: 12),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      s.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: 14.0.chrome(weight: 600),
                                    ),
                                    const SizedBox(height: 2),
                                    Row(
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
                                            margin: const EdgeInsets.symmetric(
                                              horizontal: 9,
                                            ),
                                          ),
                                          Flexible(
                                            flex: 3,
                                            child: Text(
                                              tags(h).join("  ·  "),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: 12.0.chrome(
                                                color: _soft,
                                                weight: 400,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              preview: SizedBox(
                                height: 28,
                                child: FutureBuilder(
                                  key: ValueKey(h),
                                  future: previews.putIfAbsent(
                                    h,
                                    () => studio.sourcePeaks(s),
                                  ),
                                  builder: (_, snapshot) {
                                    final data = snapshot.data;
                                    if (data == null || data.isEmpty) {
                                      return const Divider(color: _line);
                                    }
                                    final bounds = mark == null && !selected
                                        ? _audible.putIfAbsent(
                                            h,
                                            () => _bounds(data),
                                          )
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
                                                            s
                                                                .length
                                                                .inMicroseconds),
                                              ),
                                              child: DecoratedBox(
                                                decoration: BoxDecoration(
                                                  color: color.withValues(
                                                    alpha: .17,
                                                  ),
                                                  border: Border.symmetric(
                                                    vertical: BorderSide(
                                                      color: color,
                                                    ),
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
                              ),
                              track: Text(
                                track == null
                                    ? "Unused"
                                    : tracks[h]!.map((t) => t.label).join(", "),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: 13.0.chrome(
                                  color: track == null
                                      ? const Color(0xFFBBC1CF)
                                      : color,
                                ),
                              ),
                              length: Text(
                                s.length.browserLabel,
                                style: 13.0.chrome(color: _soft),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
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
    void findSimilar() => setState(() {
      tag = null;
      similar = h;
      filter = "All";
      search.clear();
    });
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
    final insert = Material(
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
              onTap: studio.recording
                  ? null
                  : () {
                      studio.insert(s, track, studio.playhead);
                      Navigator.pop(context);
                    },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 10,
                ),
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
            onSelected: (t) => setState(() => destinations[h] = t),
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
    final wave = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            IconButton.outlined(
              tooltip: "Play selection",
              style: IconButton.styleFrom(
                shape: const CircleBorder(),
                side: const BorderSide(color: _iris),
                foregroundColor: _iris,
              ),
              onPressed: () => studio.audition(s),
              icon: Icon(
                playing ? Icons.stop_rounded : Icons.play_arrow_rounded,
              ),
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
    return DecoratedBox(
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
  }

  @override
  Widget build(BuildContext context) {
    final rows = visible;
    final s =
        rows.where((r) => r.hash == current).firstOrNull ?? rows.firstOrNull;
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
            if (!focus.hasPrimaryFocus || s == null || e is KeyUpEvent) {
              return KeyEventResult.ignored;
            }
            final key = e.logicalKey;
            if (key == LogicalKeyboardKey.space) {
              if (e is KeyDownEvent) studio.audition(s);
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
                  (rows.indexOf(s) +
                          (key == LogicalKeyboardKey.arrowDown ? 1 : -1))
                      .clamp(0, rows.length - 1);
              setState(() => current = rows[index].hash);
              if (scroll.hasClients) {
                final extent = _rowHeight(scroll.position.viewportDimension);
                final top = index * extent;
                final bottom = top + extent - scroll.position.viewportDimension;
                if (top < scroll.offset) {
                  scroll.jumpTo(top);
                } else if (bottom > scroll.offset) {
                  scroll.jumpTo(bottom);
                }
              }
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
                              Expanded(child: _list(rows, s?.hash)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (s != null) ...[
                    const Divider(height: 1, color: _line),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: size.maxHeight * .55,
                      ),
                      child: SingleChildScrollView(child: _details(s, wide)),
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
