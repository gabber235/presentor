import "dart:async";

import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/freesound_finder.dart";
import "package:presentor_launcher/src/studio/studio_freesound.dart";
import "package:presentor_launcher/src/studio/studio_sound_tile.dart";
import "package:presentor_launcher/src/studio/studio_time.dart";

const _well = Color(0xFF101318);
const _raised = Color(0xFF2A2E38);
const _panel = Color(0xFF191C23);
const _soft = Color(0xFFA3ABBC);
const _iris = StudioColors.accent;
const _problem = Color(0xFFFFBDAE);

/// Plays a result of a search from a time in it.
typedef FreesoundJump = void Function(FreesoundHit hit, Duration from);

/// What a search can start from while nothing is typed.
const _ideas = ["whoosh", "click", "pop", "notification", "typing", "applause"];

/// The part of the audio browser that searches Freesound, below what the
/// search found in the talk and the library: the results of [finder] for
/// [query], each to hear and to add.
///
/// Without [lists] it leaves the results themselves to what is around it, and
/// says only how the search goes. Without a [query] it offers words to start from, through [onSearch].
/// Words that were not searched for yet wait for a press on its button, as
/// nothing is sent before that. Without a key it asks for one in place. A result [added] draws is shown
/// as that widget instead, such as the row of the sound it became.
class FreesoundResults extends StatefulWidget {
  /// Shows [finder] for the words in [query].
  const FreesoundResults({
    required this.finder,
    required this.query,
    required this.onSearch,
    required this.onAdd,
    required this.added,
    required this.onListen,
    this.onJump,
    this.onInsert,
    this.active,
    this.activeKey,
    this.waves = true,
    this.lists = true,
    this.searchFocus,
    super.key,
  });

  /// The search it shows.
  final FreesoundFinder finder;

  /// The words in the browser's search field.
  final String query;

  /// Searches for the given words.
  final ValueChanged<String> onSearch;

  /// Adds a result.
  final ValueChanged<FreesoundHit> onAdd;

  /// Plays or stops a result, or null where none can be heard.
  final ValueChanged<FreesoundHit> onListen;

  /// Plays a result from a time in it.
  final FreesoundJump? onJump;

  /// Adds a result and places it, or null while nothing can be placed.
  final ValueChanged<FreesoundHit>? onInsert;

  /// The result at hand, or null.
  final FreesoundHit? active;

  /// The key of the row of [active], to scroll to.
  final GlobalKey? activeKey;

  /// Whether it lists the results.
  final bool lists;

  /// The focus of the button that searches, to reach it with the keyboard.
  final FocusNode? searchFocus;

  /// Whether a row draws its waveform while it is heard.
  final bool waves;

  /// The widget of a result that was added already, or null for any other.
  final Widget? Function(FreesoundHit hit) added;

  @override
  State<FreesoundResults> createState() => _FreesoundResultsState();
}

class _FreesoundResultsState extends State<FreesoundResults> {
  final _key = TextEditingController();
  bool _editing = false;

  FreesoundFinder get _finder => widget.finder;

  @override
  void initState() {
    super.initState();
    unawaited(_finder.readKey());
  }

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _saveKey() async {
    final saved = await _finder.saveKey(_key.text);
    if (!mounted || !saved) return;
    _key.clear();
    setState(() => _editing = false);
  }

  Future<void> _removeKey() async {
    final removed = await _finder.removeKey();
    if (mounted && removed) setState(() => _editing = false);
  }

  Widget _title() => Row(
    children: [
      const Icon(Icons.public_rounded, size: 15, color: _iris),
      const SizedBox(width: 6),
      Text("Freesound", style: 12.0.chrome(color: _soft)),
      const SizedBox(width: 7),
      Text("CC0", style: 11.0.chrome(weight: 450, color: _soft)),
      const SizedBox(width: 10),
      if (_finder.keyed && _finder.searching)
        const _Spinner(key: ValueKey("freesound:searching")),
      const Spacer(),
      if (_editing && _finder.keyed)
        InkWell(
          key: const ValueKey("freesound:key:close"),
          borderRadius: BorderRadius.circular(8),
          canRequestFocus: false,
          onTap: () => setState(() => _editing = false),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Text("Close", style: 12.0.chrome(color: _soft)),
          ),
        )
      else if (_finder.keyed)
        _options(),
    ],
  );

  Widget _options() => PopupMenuButton<FreesoundLength?>(
    key: const ValueKey("freesound:options"),
    enabled: !_finder.busy,
    tooltip: "",
    padding: EdgeInsets.zero,
    color: const Color(0xFF262A33),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(10)),
      side: BorderSide(color: Color(0xFF32353F)),
    ),
    itemBuilder: (_) => [
      for (final length in FreesoundLength.values)
        PopupMenuItem(
          key: ValueKey("freesound:length:${length.name}"),
          height: 40,
          onTap: () => _finder.limit(length),
          child: Row(
            children: [
              Expanded(child: Text(length.label, style: 13.0.chrome())),
              if (length == _finder.length)
                const Icon(Icons.check_rounded, size: 16, color: _iris),
            ],
          ),
        ),
      if (_finder.storesKey) ...[
        const PopupMenuDivider(color: Color(0xFF3A3E4A)),
        PopupMenuItem(
          key: const ValueKey("freesound:key:edit"),
          height: 40,
          onTap: () => setState(() => _editing = true),
          child: Text("API key", style: 13.0.chrome()),
        ),
      ],
    ],
    child: Padding(
      padding: const EdgeInsets.fromLTRB(8, 7, 6, 7),
      child: Row(
        children: [
          Text(
            _finder.length.label,
            style: 12.0.chrome(
              color: _finder.length == FreesoundLength.any ? _soft : _iris,
            ),
          ),
          const SizedBox(width: 2),
          const Icon(Icons.expand_more_rounded, size: 16, color: _soft),
        ],
      ),
    ),
  );

  Widget _keyEditor() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: SelectableText(
          [
            if (!_finder.keyed) "Get a free key at freesound.org/apiv2/apply\n",
            "What you search for is sent to freesound.org with this key, "
                "for non-commercial use.",
          ].join("\n"),
          key: const ValueKey("freesound:about"),
          style: 12.0.chrome(color: _soft, height: 1.4),
        ),
      ),
      if (_finder.storesKey) ...[
        CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.enter): _saveKey,
            const SingleActivator(LogicalKeyboardKey.numpadEnter): _saveKey,
          },
          child: TextField(
            key: const ValueKey("freesound:key"),
            controller: _key,
            enabled: !_finder.busy,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
            autofillHints: null,
            style: 13.0.chrome(),
            cursorColor: _iris,
            onSubmitted: (_) => _saveKey(),
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: _well,
              hintText: "Freesound API key",
              hintStyle: 13.0.chrome(color: _soft),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          spacing: 8,
          children: [
            if (_finder.usesSavedKey)
              _Chip(
                label: "Remove key",
                onTap: _finder.busy ? null : _removeKey,
              ),
            _Chip(
              label: "Save key",
              strong: true,
              onTap: _finder.busy ? null : _saveKey,
            ),
          ],
        ),
      ],
      if (_finder.keyProblem case final problem?) _said(problem, _problem),
    ],
  );

  Widget _said(String text, Color color) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Text(
      text,
      key: const ValueKey("freesound:status"),
      style: 12.0.chrome(color: color, height: 1.4),
    ),
  );

  Widget _starts() => Padding(
    padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("Find a sound", style: 15.0.chrome(weight: 600)),
        const SizedBox(height: 4),
        Text(
          "Type a sound, or what happens on the slide, then press Search.",
          style: 12.0.chrome(weight: 450, color: _soft, height: 1.45),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final words in _ideas)
              _Chip(
                label: words,
                onTap: _finder.busy ? null : () => widget.onSearch(words),
              ),
          ],
        ),
      ],
    ),
  );

  Widget _ask() => Padding(
    padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
    child: Align(
      alignment: Alignment.centerLeft,
      child: _Chip(
        key: const ValueKey("freesound:search"),
        label: "Search Freesound for “${widget.query}”",
        leading: Icons.search_rounded,
        focus: widget.searchFocus,
        onTap: _finder.busy ? null : () => widget.onSearch(widget.query),
      ),
    ),
  );

  /// The words to search for next, or the result whose likes are on show.
  Widget _narrowed() {
    final liked = _finder.liked;
    if (liked == null && _finder.ideas.isEmpty) return const SizedBox();
    final free = !_finder.busy;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 10),
      child: Wrap(
        key: const ValueKey("freesound:ideas"),
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (liked == null)
            Text("Or search for", style: 12.0.chrome(color: _soft)),
          if (liked != null)
            _Chip(
              key: const ValueKey("freesound:liked"),
              label: "Like ${audioTitle(liked.name)}",
              icon: Icons.close_rounded,
              strong: true,
              small: true,
              onTap: free ? () => _finder.like(null) : null,
            )
          else
            for (final idea in _finder.ideas)
              _Chip(
                key: ValueKey("freesound:idea:$idea"),
                label: idea,
                strong: idea == _finder.idea,
                small: true,
                onTap: free
                    ? () => _finder.choose(idea == _finder.idea ? null : idea)
                    : null,
              ),
        ],
      ),
    );
  }

  List<Widget> _found() {
    if (widget.query.isEmpty) return [_starts()];
    if (_finder.awaits(widget.query)) return [_ask()];
    final none = _finder.hits.isEmpty && _finder.problem == null;
    if (none && _finder.searching) {
      return const [
        _Skeleton(120),
        _Skeleton(90),
        _Skeleton(140),
        _Skeleton(104),
      ];
    }
    return [
      _narrowed(),
      if (_finder.problem case final problem?) _said(problem, _problem),
      if (none && _finder.words != null)
        _said("Nothing found. Try fewer words.", _soft),
      for (final hit in widget.lists ? _finder.hits : const <FreesoundHit>[])
        widget.added(hit) ??
            KeyedSubtree(
              key: hit == widget.active ? widget.activeKey : null,
              child: _HitRow(
                key: ValueKey("freesound:hit:${hit.id}"),
                hit: hit,
                finder: _finder,
                active: hit == widget.active,
                waves: widget.waves,
                onListen: () => widget.onListen(hit),
                onAdd: () => widget.onAdd(hit),
                onJump: widget.onJump,
                onInsert: switch (widget.onInsert) {
                  null => null,
                  final insert => () => insert(hit),
                },
              ),
            ),
    ];
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _finder,
    builder: (context, _) => Padding(
      key: const ValueKey("browser:freesound"),
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: SizedBox(height: 32, child: _title()),
          ),
          const SizedBox(height: 4),
          if (!_finder.keyed && _finder.readingKey)
            const Center(child: _Spinner())
          else if (!_finder.keyed || _editing)
            _keyEditor()
          else
            ..._found(),
        ],
      ),
    ),
  );
}

class _Spinner extends StatelessWidget {
  const _Spinner({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.square(
    dimension: 14,
    child: CircularProgressIndicator(strokeWidth: 2, color: _iris),
  );
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.onTap,
    this.strong = false,
    this.small = false,
    this.icon,
    this.leading,
    this.focus,
    super.key,
  });

  final bool small;
  final IconData? icon;
  final IconData? leading;

  /// Lets the keyboard reach it and press it with Enter.
  final FocusNode? focus;
  final String label;
  final VoidCallback? onTap;
  final bool strong;

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      if (onTap case final press? when focus != null) ...{
        const SingleActivator(LogicalKeyboardKey.enter): press,
        const SingleActivator(LogicalKeyboardKey.numpadEnter): press,
        const SingleActivator(LogicalKeyboardKey.space): press,
      },
    },
    child: _button(),
  );

  Widget _button() => Material(
    color: strong ? _iris : _raised,
    borderRadius: BorderRadius.circular(8),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      canRequestFocus: focus != null,
      focusNode: focus,
      focusColor: _iris.withValues(alpha: .3),
      onTap: onTap,
      child: Padding(
        padding: small
            ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
            : const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leading case final leading?) ...[
              Icon(leading, size: 16, color: strong ? _panel : _iris),
              const SizedBox(width: 7),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: 13.0.chrome(
                  weight: strong ? 600 : 500,
                  color: strong ? _panel : ChromeColors.text,
                ),
              ),
            ),
            if (icon case final icon?) ...[
              const SizedBox(width: 5),
              Icon(icon, size: 15, color: strong ? _panel : _soft),
            ],
          ],
        ),
      ),
    ),
  );
}

class _HitRow extends StatelessWidget {
  const _HitRow({
    required this.hit,
    required this.finder,
    required this.active,
    required this.waves,
    required this.onListen,
    required this.onAdd,
    required this.onJump,
    required this.onInsert,
    super.key,
  });

  final FreesoundHit hit;
  final FreesoundFinder finder;
  final bool active;
  final bool waves;
  final VoidCallback onListen;
  final VoidCallback onAdd;
  final FreesoundJump? onJump;
  final VoidCallback? onInsert;

  @override
  Widget build(BuildContext context) {
    final listen = finder.busy ? null : onListen;
    return SoundTile(
      title: audioTitle(hit.name),
      length: hit.length.listLabel,
      detail: hit.author,
      playback: finder.playbackOf(hit),
      selected: active,
      playKey: finder.player == null
          ? null
          : ValueKey("freesound:play:${hit.id}"),
      onPlay: listen,
      onTap: listen,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (active || finder.listening == hit.id)
            MoreLikeButton(hit: hit, finder: finder),
          _SaveButton(
            key: ValueKey("freesound:add:${hit.id}"),
            title: hit.name,
            adding: finder.adding == hit.id,
            strong: active,
            onTap: finder.busy ? null : onAdd,
          ),
        ],
      ),
      wave: waves && finder.listening == hit.id
          ? FreesoundWave(hit: hit, finder: finder, onJump: onJump)
          : null,
      insert: switch (onInsert) {
        final insert? when !finder.busy => SoundInsert(
          key: ValueKey("freesound:insert:${hit.id}"),
          message: "Save and insert",
          onTap: insert,
        ),
        _ => null,
      },
    );
  }
}

/// The waveform of a result of [finder], filled while it is heard, which
/// plays from where it is pressed.
class FreesoundWave extends StatefulWidget {
  /// Draws [hit].
  const FreesoundWave({
    required this.hit,
    required this.finder,
    required this.onJump,
    this.height = 16,
    super.key,
  });

  /// The result.
  final FreesoundHit hit;

  /// The search it is of.
  final FreesoundFinder finder;

  /// Plays it from a time in it, or null where a press does nothing.
  final FreesoundJump? onJump;

  /// How high it is.
  final double height;

  @override
  State<FreesoundWave> createState() => _FreesoundWaveState();
}

class _FreesoundWaveState extends State<FreesoundWave> {
  /// Where the mouse is, as a fraction of the sound.
  double? _at;

  void _point(double x, double width) =>
      setState(() => _at = (x / width).clamp(0.0, 1.0));

  void _jump() {
    final at = _at;
    if (at == null || widget.finder.busy) return;
    widget.onJump?.call(widget.hit, widget.hit.length * at);
  }

  Widget _wave() {
    final hit = widget.hit;
    final finder = widget.finder;
    final from = finder.listening == hit.id ? finder.from : Duration.zero;
    final plays = finder.heardOf(hit, from);
    final lead = finder.heard == hit.id ? finder.lead : Duration.zero;
    double part(Duration time) =>
        time.inMicroseconds / hit.length.inMicroseconds;
    return FutureBuilder(
      key: ValueKey(hit.id),
      future: finder.waveOf(hit),
      builder: (context, drawn) => PlayingWave(
        peaks: drawn.data ?? (finder.listening == hit.id ? finder.peaks : null),
        sounding: finder.heard == hit.id,
        plays: lead + plays,
        from: part(from - lead),
        until: part(from + plays),
        turn: finder.turn,
        height: widget.height,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onJump == null || widget.finder.player == null) return _wave();
    return LayoutBuilder(
      builder: (context, size) {
        final width = size.maxWidth;
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          onHover: (event) => _point(event.localPosition.dx, width),
          onExit: (_) => setState(() => _at = null),
          child: GestureDetector(
            key: ValueKey("freesound:wave:${widget.hit.id}"),
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapUp: (details) {
              _point(details.localPosition.dx, width);
              _jump();
            },
            onHorizontalDragUpdate: (details) =>
                _point(details.localPosition.dx, width),
            onHorizontalDragEnd: (_) => _jump(),
            child: SizedBox(
              height: widget.height,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _wave(),
                  if (_at case final at?)
                    Align(
                      alignment: Alignment(at * 2 - 1, 0),
                      child: const SizedBox(
                        width: 1,
                        height: double.infinity,
                        child: ColoredBox(color: ChromeColors.text),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Whether a result of a search is heard.
extension FreesoundPlayback on FreesoundFinder {
  /// How far [hit] is with being heard.
  SoundPlayback playbackOf(FreesoundHit hit) => listening != hit.id
      ? SoundPlayback.silent
      : heard == hit.id
      ? SoundPlayback.sounding
      : SoundPlayback.loading;
}

/// The dock of a result of [finder] that is not in the library yet: its
/// waveform, filled while it is heard, which plays from where it is pressed.
class FreesoundDock extends StatelessWidget {
  /// Shows [hit].
  const FreesoundDock({
    required this.hit,
    required this.finder,
    required this.onListen,
    required this.onJump,
    required this.folded,
    required this.onFold,
    super.key,
  });

  /// The result.
  final FreesoundHit hit;

  /// The search it is of.
  final FreesoundFinder finder;

  /// Plays or stops it.
  final VoidCallback onListen;

  /// Plays it from a time in it.
  final FreesoundJump onJump;

  /// Whether its waveform is folded away.
  final bool folded;

  /// Folds the waveform away or shows it again.
  final VoidCallback onFold;

  @override
  Widget build(BuildContext context) => SoundDock(
    title: audioTitle(hit.name),
    detail: "${hit.length.listLabel} by ${hit.author}",
    playback: finder.playbackOf(hit),
    onPlay: finder.busy ? null : onListen,
    folded: folded,
    onFold: onFold,
    child: Column(
      children: [
        FreesoundWave(hit: hit, finder: finder, onJump: onJump, height: 42),
        SoundRuler(hit.length),
      ],
    ),
  );
}

/// Shows the sounds that sound like [hit] in its search.
class MoreLikeButton extends StatelessWidget {
  /// The button of [hit], a result of [finder].
  const MoreLikeButton({required this.hit, required this.finder, super.key});

  /// The result.
  final FreesoundHit hit;

  /// The search it is of.
  final FreesoundFinder finder;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: "More like ${hit.name}",
    child: Tooltip(
      message: "More like this",
      excludeFromSemantics: true,
      child: InkWell(
        key: ValueKey("freesound:like:${hit.id}"),
        borderRadius: BorderRadius.circular(8),
        canRequestFocus: false,
        onTap: finder.busy ? null : () => finder.like(hit),
        child: const SizedBox.square(
          dimension: 32,
          child: Icon(Icons.manage_search_rounded, size: 19, color: _iris),
        ),
      ),
    ),
  );
}

class _SaveButton extends StatelessWidget {
  const _SaveButton({
    required this.title,
    required this.adding,
    required this.strong,
    required this.onTap,
    super.key,
  });

  final String title;
  final bool adding;
  final bool strong;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: "Save $title to Library",
    child: Tooltip(
      message: "Save to Library",
      excludeFromSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        canRequestFocus: false,
        onTap: onTap,
        child: SizedBox.square(
          dimension: 32,
          child: Center(
            child: adding
                ? const _Spinner()
                : Icon(
                    Icons.bookmark_add_outlined,
                    size: 18,
                    color: strong ? _iris : _soft,
                  ),
          ),
        ),
      ),
    ),
  );
}

class _Skeleton extends StatelessWidget {
  const _Skeleton(this.width);

  final double width;

  static const _color = Color(0xFF252831);

  static Widget _bar(double width, double height) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: _color,
      borderRadius: BorderRadius.circular(4),
    ),
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
    child: Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: const BoxDecoration(
            color: _color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _bar(width, 11),
            const SizedBox(height: 7),
            _bar(width * .6, 9),
          ],
        ),
      ],
    ),
  );
}
