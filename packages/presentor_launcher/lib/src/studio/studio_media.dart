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
  SoundSearch get index => studio.sounds;
  Map<String, MediaProfile> get profiles => index.profiles;
  Map<String, MediaLabels> get labels => index.labels;
  final checked = <String>{};
  late final search = TextEditingController(text: widget.words);
  final searchFocus = FocusNode(debugLabel: "studio media search");
  late final FreesoundFinder? finder = widget.finderOf();
  late Set<String> local;
  late SoundLibrary library;
  late Map<String, StudioSound> sounds;
  late List<StudioSound> sorted;
  late Map<String, Set<ClipTrack>> tracks;

  void _read() {
    local = {for (final s in studio.assets) s.hash};
    library = studio.layer.library;
    sounds = index.sounds;
    sorted = sounds.values.byName;
    tracks = {for (final h in sounds.keys) h: index.tracksOf(h)};
  }

  late String? current = widget.initial ?? sorted.firstOrNull?.hash;

  /// The Freesound result at hand, over [current].
  int? hitId;
  static const _online = "Freesound";
  String filter = "All";
  String? similar;
  String? tag;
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
    finder?.type(widget.words);
    _load();
  }

  void _found() => setState(() {});

  /// Whether what is typed can be searched for on Freesound too.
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

  /// What the search found on Freesound, a result that was saved as the sound
  /// it became.
  List<_Item> get online => [
    if (showsOnline)
      for (final hit in finder!.hits)
        switch (index.savedFrom(hit)) {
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
    unawaited(index.readLabelsOf(sound.hash).then((_) => _measure(sound)));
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
    await index.readLabels();
    if (!mounted) return;
    setState(() {});
    for (final s in sounds.values) {
      await _measure(s);
      if (!mounted) return;
    }
  }

  Future<void> _measure(StudioSound s) async {
    await index.measure(s);
    if (mounted) setState(() => done++);
  }

  Set<String> kinds(String h) => index.groupsOf(h);
  Set<String> tags(String h) => index.tagsOf(h);
  String location(String h) => local.contains(h)
      ? library.sounds.containsKey(h)
            ? "Talk + Library"
            : "Talk"
      : "Library";
  List<StudioSound> get visible {
    final all = similar == null
        ? sorted
        : [for (final h in profiles[similar]!.nearest(profiles)) sounds[h]!];
    final result = index.find(search.text, all).where((s) {
      final h = s.hash;
      if (tag != null && !tags(h).contains(tag)) return false;
      final collections = labels[h]?.collections ?? <String>{};
      return switch (filter) {
        "All" => true,
        _online => false,
        "Talk" => local.contains(h),
        "Library" => library.sounds.containsKey(h),
        "Unused" => tracks[h]!.isEmpty,
        "Untagged" => tags(h).isEmpty,
        _ => collections.contains(filter.substring(2)),
      };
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

  /// Asks for a text, starting with [initial], and has [onAnswer] save it.
  void _ask(
    String title,
    String initial,
    Future<void> Function(String answer) onAnswer,
  ) => unawaited(
    showDialog<void>(
      context: context,
      builder: (_) => _AskDialog(
        studio: widget.studio,
        title: title,
        initial: initial,
        onAnswer: onAnswer,
      ),
    ),
  );

  Future<void> _save(
    Set<String> ids,
    MediaLabels Function(String, MediaLabels) change,
  ) async {
    if (busy || !mounted) return;
    setState(() {
      busy = true;
      error = null;
    });
    final unsaved = <String, Object>{};
    for (final h in ids) {
      try {
        await index.label(h, (kept) => change(h, kept));
      } on Object catch (problem) {
        unsaved[h] = problem;
      }
    }
    if (!mounted) return;
    setState(() {
      busy = false;
      if (unsaved.isNotEmpty) _keepUnsaved(ids, unsaved);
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

  void _keepUnsaved(Set<String> ids, Map<String, Object> unsaved) {
    final names = [for (final h in unsaved.keys) sounds[h]!.name].join(", ");
    final saved = ids.length - unsaved.length;
    final reason = unsaved.values.any((problem) => problem is FormatException)
        ? "A labels file in the sounds folder is damaged."
        : "Check that the sounds folder can be written to.";
    error = "${saved == 0 ? "" : "Saved $saved. "}Not saved: $names. $reason";
    if (selecting) checked.retainAll(unsaved.keys);
  }

  void _edit(Set<String> ids, {bool collections = false}) {
    final batch = ids.length > 1;
    final first = ids.first;
    final initial = collections ? labels[first]!.collections : tags(first);
    final name = collections ? "collections" : "tags";
    _ask(
      "${batch ? 'Add' : 'Edit'} $name · comma separated",
      batch ? "" : initial.join(", "),
      (answer) async {
        final words = answer
            .split(",")
            .map((v) => v.trim())
            .where((v) => v.isNotEmpty)
            .toSet();
        final removed = batch ? const <String>{} : initial.difference(words);
        final added = batch ? words : words.difference(initial);
        await _save(ids, (h, kept) {
          if (collections) {
            return kept.copyWith(
              collections: {...kept.collections.difference(removed), ...added},
            );
          }
          return kept.copyWith(
            tags: {...index.tagsIn(h, kept).difference(removed), ...added},
          );
        });
      },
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
                      if (filter == _online) unawaited(finder?.search(words));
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
                          : "Search audio, tags or collections",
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
                              if (error case final error?)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    20,
                                    0,
                                    20,
                                    8,
                                  ),
                                  child: Text(
                                    error,
                                    key: const ValueKey("media:error"),
                                    style: 12.0.chrome(color: _wrong),
                                  ),
                                ),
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

  void _redraw(VoidCallback change) => setState(change);
}

/// Asks for one text. It is saved on Enter and by the button, and when the
/// studio closes around it with another text than it opened with.
class _AskDialog extends StatefulWidget {
  const _AskDialog({
    required this.studio,
    required this.title,
    required this.initial,
    required this.onAnswer,
  });

  final StudioController studio;
  final String title;
  final String initial;
  final Future<void> Function(String answer) onAnswer;

  @override
  State<_AskDialog> createState() => _AskDialogState();
}

class _AskDialogState extends State<_AskDialog> with TypedDialog {
  late final _text = TextEditingController(text: widget.initial);
  bool _isSaved = false;

  @override
  StudioController get typedFor => widget.studio;

  @override
  String get typedLabel => widget.title;

  @override
  FutureOr<void> keepTyped(String text) =>
      _isSaved || _text.text != widget.initial
      ? widget.onAnswer(_text.text)
      : null;

  void _save() {
    _isSaved = true;
    typed.keep();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: _panel,
    title: Text(widget.title, style: 16.0.chrome(weight: 600)),
    content: TextField(
      controller: _text,
      autofocus: true,
      style: 14.0.chrome(),
      onEditingComplete: () {},
      onSubmitted: (_) => _save(),
    ),
    actions: [
      TextButton(onPressed: typed.drop, child: const Text("Cancel")),
      TextButton(onPressed: _save, child: const Text("Save")),
    ],
  );
}
