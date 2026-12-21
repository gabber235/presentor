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
    return all.where((s) {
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

  Widget _list(List<StudioSound> rows, String? selectedHash) {
    if (rows.isEmpty) {
      return Center(
        child: Text(
          sounds.isEmpty
              ? "Import audio in Studio to get started."
              : "No matching sources",
          style: 13.0.chrome(color: _soft),
        ),
      );
    }
    return ListView.builder(
      key: ValueKey((filter, similar, tag, search.text)),
      itemCount: rows.length,
      itemBuilder: (context, index) {
        final s = rows[index];
        final h = s.hash;
        final selected = h == selectedHash;
        final words = tags(h);
        return Material(
          color: selected ? _chosen : Colors.transparent,
          child: InkWell(
            key: ValueKey("media:row:$h"),
            onTap: () => setState(() => current = h),
            child: SizedBox(
              height: 58,
              child: Row(
                children: [
                  Checkbox(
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
                  IconButton(
                    tooltip: "Preview ${s.name}",
                    icon: Icon(
                      studio.auditioning?.hash == h
                          ? Icons.stop_rounded
                          : Icons.play_arrow_rounded,
                      color: _iris,
                      size: 19,
                    ),
                    onPressed: () {
                      studio.audition(s);
                      setState(() => current = h);
                    },
                  ),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.name,
                          style: 14.0.chrome(weight: 600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          [
                            location(h),
                            if (words.isNotEmpty)
                              words.join(" · ")
                            else
                              "Untagged",
                          ].join("   /   "),
                          style: 12.0.chrome(color: _soft),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (MediaQuery.sizeOf(context).width >= 960)
                    SizedBox(
                      width: 122,
                      child: Text(
                        tracks[h]!.isEmpty
                            ? "Unused"
                            : tracks[h]!.map((t) => t.label).join(", "),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: 12.0.chrome(
                          color: tracks[h]!.isEmpty ? _soft : _iris,
                        ),
                      ),
                    ),
                  SizedBox(
                    width: 56,
                    child: Text(
                      s.length.browserLabel,
                      textAlign: TextAlign.end,
                      style: 12.0.chrome(color: _soft),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _details(StudioSound s) {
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
    Widget line(String text) => Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 3),
      child: Text(text, style: 12.0.chrome(color: _soft)),
    );
    Widget take(String name, MediaRange r) => _action(name, () {
      studio.markSource(s, r.start.ms, r.end.ms);
      setState(() {});
    }, active: range?.start == r.start.ms && range?.end == r.end.ms);
    return ListView(
      key: ValueKey(h),
      padding: const EdgeInsets.all(14),
      children: [
        Text(s.name, style: 16.0.chrome(weight: 600)),
        line(
          [
            location(h),
            s.length.browserLabel,
            if (tracks[h]!.isEmpty)
              "Unused"
            else
              ...tracks[h]!.map((t) => t.label),
          ].join("  ·  "),
        ),
        if (p != null && p.descriptors.isNotEmpty)
          line(p.descriptors.join(" · ")),
        if (groups.isNotEmpty) line("Automatic cues   ${groups.join(', ')}"),
        const SizedBox(height: 12),
        if (s.length >= 1.ms)
          _SourceEditor(
            key: editor,
            studio: studio,
            sound: s,
            onChanged: () => setState(() {}),
            onFocus: focus.requestFocus,
          ),
        Wrap(
          spacing: 4,
          children: [
            _action(
              "Show in sidebar",
              () => Navigator.pop(context, h),
              active: true,
            ),
            if (p != null && p.features.isNotEmpty)
              _action(
                "Find similar",
                () => setState(() {
                  tag = null;
                  similar = h;
                  filter = "All";
                  search.clear();
                }),
              ),
          ],
        ),
        if (unavailable.contains(h))
          line("Analysis unavailable · check this file and FFmpeg"),
        if (s.length > 60.seconds) line("Long recording · manual ranges only"),
        if (regions.isNotEmpty) ...[
          line("Suggested takes"),
          Wrap(
            children: [
              for (final (i, r) in regions.indexed) take("Take ${i + 1}", r),
            ],
          ),
        ],
        if (range != null || (l?.saved.isNotEmpty ?? false)) ...[
          line("Saved ranges"),
          for (final e
              in l?.saved.entries ?? const <MapEntry<String, MediaRange>>[])
            Row(
              children: [
                Flexible(child: take(e.key, e.value)),
                IconButton(
                  tooltip: "Remove range",
                  icon: const Icon(Icons.close, size: 15, color: _soft),
                  onPressed: !canEdit
                      ? null
                      : () => _save(
                          {h},
                          (_, old) => MediaLabels(
                            tags: old.tags,
                            collections: old.collections,
                            saved: {...old.saved}..remove(e.key),
                          ),
                        ),
                ),
              ],
            ),
          if (range != null)
            Align(
              alignment: Alignment.centerLeft,
              child: _action(
                "Save selection…",
                !canEdit
                    ? null
                    : () async {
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
                      },
              ),
            ),
        ],
        const Divider(color: _line),
        if (failed.contains(h)) line("Cannot read metadata. Editing disabled."),
        line(l?.tags == null ? "Suggested tags" : "Tags"),
        Text(
          tags(h).isEmpty ? "None" : tags(h).join("   ·   "),
          style: 13.0.chrome(),
        ),
        Wrap(
          children: [
            _action("Edit tags", canEdit ? () => _edit({h}) : null),
            if (l?.tags != null)
              _action(
                "Reset suggestions",
                !canEdit
                    ? null
                    : () => _save(
                        {h},
                        (_, old) => MediaLabels(
                          collections: old.collections,
                          saved: old.saved,
                        ),
                      ),
              ),
          ],
        ),
        line("Collections"),
        if (l != null && l.collections.isNotEmpty)
          Text(l.collections.join("   ·   "), style: 13.0.chrome()),
        Align(
          alignment: Alignment.centerLeft,
          child: _action(
            "Edit collections",
            canEdit ? () => _edit({h}, collections: true) : null,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = visible;
    final s =
        rows.where((r) => r.hash == current).firstOrNull ?? rows.firstOrNull;
    final filters = {
      "All",
      "Talk",
      "Library",
      "Unused",
      "Untagged",
      for (final l in labels.values)
        for (final c in l.collections) "★ $c",
    };
    return Dialog(
      backgroundColor: _panel,
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120, maxHeight: 780),
        child: Focus(
          focusNode: focus,
          onKeyEvent: (_, e) {
            if (!focus.hasPrimaryFocus || e is! KeyDownEvent) {
              return KeyEventResult.ignored;
            }
            if (e.logicalKey == LogicalKeyboardKey.keyI ||
                e.logicalKey == LogicalKeyboardKey.keyO) {
              editor.currentState?.mark(
                start: e.logicalKey == LogicalKeyboardKey.keyI,
              );
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 8, 6),
                child: Row(
                  children: [
                    Text("Media", style: 20.0.chrome(weight: 600)),
                    const SizedBox(width: 16),
                    Expanded(
                      child: TextField(
                        textAlignVertical: TextAlignVertical.center,
                        controller: search,
                        onChanged: (_) => setState(() {}),
                        style: 14.0.chrome(),
                        decoration: InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          hintText: "Search audio, tags or collections",
                          hintStyle: 14.0.chrome(color: _soft),
                          prefixIcon: const Icon(
                            Icons.search,
                            color: _soft,
                            size: 19,
                          ),
                        ),
                      ),
                    ),
                    Text(
                      done < sounds.length
                          ? "Indexing $done/${sounds.length}"
                          : "${rows.length} sources",
                      style: 12.0.chrome(color: _soft),
                    ),
                    IconButton(
                      tooltip: "Close Media",
                      icon: const Icon(Icons.close, color: _soft),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    if (checked.isNotEmpty) ...[
                      _action(
                        "Clear ${checked.length}",
                        () => setState(checked.clear),
                      ),
                      _action(
                        "Add tags",
                        busy ? null : () => _edit({...checked}),
                        active: true,
                      ),
                      _action(
                        "Add to collection",
                        busy
                            ? null
                            : () => _edit({...checked}, collections: true),
                      ),
                    ] else if (similar != null)
                      _action(
                        "Similar to ${sounds[similar]!.name}    ×",
                        () => setState(() => similar = null),
                        active: true,
                      )
                    else ...[
                      for (final f in filters)
                        _action(
                          f,
                          () => setState(() => filter = f),
                          active: f == filter,
                        ),
                      if (tag != null)
                        _action(
                          "$tag   ×",
                          () => setState(() => tag = null),
                          active: true,
                        )
                      else
                        PopupMenuButton<String>(
                          tooltip: "Browse tags",
                          color: _field,
                          onSelected: (value) => setState(() => tag = value),
                          itemBuilder: (_) {
                            final counts = <String, int>{};
                            for (final source in rows) {
                              for (final t in tags(source.hash)) {
                                counts[t] = (counts[t] ?? 0) + 1;
                              }
                            }
                            return [
                              if (counts.isEmpty)
                                PopupMenuItem<String>(
                                  enabled: false,
                                  child: Text(
                                    "No tags here",
                                    style: 13.0.chrome(color: _soft),
                                  ),
                                ),
                              for (final t in counts.keys.toList()..sort())
                                PopupMenuItem<String>(
                                  value: t,
                                  height: 36,
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(t, style: 13.0.chrome()),
                                      ),
                                      Text(
                                        "${counts[t]}",
                                        style: 12.0.chrome(color: _soft),
                                      ),
                                    ],
                                  ),
                                ),
                            ];
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Row(
                              children: [
                                Text("Tags", style: 13.0.chrome(color: _soft)),
                                const Icon(
                                  Icons.expand_more,
                                  size: 17,
                                  color: _soft,
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              if (error != null) Text(error!, style: 12.0.chrome(color: _soft)),
              const Divider(color: _line, height: 16),
              Expanded(
                child: LayoutBuilder(
                  builder: (_, size) {
                    if (s == null) return _list(rows, null);
                    if (size.maxWidth < 640) {
                      return Column(
                        children: [
                          Expanded(child: _list(rows, s.hash)),
                          Expanded(child: _details(s)),
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: _list(rows, s.hash)),
                        const VerticalDivider(color: _line, width: 1),
                        SizedBox(
                          width: size.maxWidth < 800 ? 300 : 350,
                          child: _details(s),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
