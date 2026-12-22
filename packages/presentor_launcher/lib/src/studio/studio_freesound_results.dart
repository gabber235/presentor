import "dart:async";

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_freesound.dart";

const _well = Color(0xFF101318);
const _raised = Color(0xFF2C303A);
const _line = Color(0xFF32353F);
const _chosen = Color(0xFF323047);
const _soft = Color(0xFFAAB1C1);
const _iris = Color(0xFFC4B8FF);
const _problem = Color(0xFFFFBDAE);

/// What a search can start from while nothing is typed.
const _ideas = ["whoosh", "click", "pop", "notification", "typing", "applause"];

/// The part of the audio browser that searches Freesound, below what the
/// search found in the talk and the library: a button that searches for
/// [query], then the results of [finder], each to hear and to add.
///
/// Without a [query] it offers words to start from, through [onSearch].
/// Without a key it asks for one in place. A result [added] draws is shown
/// as that widget instead, such as the row of the sound it became.
class FreesoundResults extends StatefulWidget {
  /// Shows [finder] for the words in [query].
  const FreesoundResults({
    required this.finder,
    required this.query,
    required this.onSearch,
    required this.onAdd,
    required this.added,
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
      const Icon(Icons.travel_explore_rounded, size: 15, color: _iris),
      const SizedBox(width: 6),
      Expanded(
        child: Tooltip(
          key: const ValueKey("freesound:about"),
          message:
              "A search sends your words and API key to freesound.org, whose "
              "API is for non-commercial use. Results are CC0 and are added "
              "as MP3 previews.",
          child: Text("Freesound", style: 12.0.chrome(weight: 600)),
        ),
      ),
      if (_finder.storesKey && _finder.keyed)
        IconButton(
          key: const ValueKey("freesound:key:edit"),
          tooltip: _finder.usesSavedKey
              ? "Change the API key saved on this device"
              : "API key ready from your environment",
          style: _iconLook(),
          iconSize: 14,
          color: _soft,
          onPressed: _finder.busy
              ? null
              : () => setState(() => _editing = !_editing),
          icon: const Icon(Icons.key_rounded),
        ),
    ],
  );

  Widget _keyEditor() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (!_finder.keyed)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: SelectableText(
            "Get a free key at freesound.org/apiv2/apply",
            style: 12.0.chrome(color: _soft, height: 1.4),
          ),
        ),
      if (_finder.storesKey) ...[
        TextField(
          key: const ValueKey("freesound:key"),
          controller: _key,
          enabled: !_finder.busy,
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          enableIMEPersonalizedLearning: false,
          autofillHints: null,
          style: 12.0.chrome(),
          cursorColor: _iris,
          onSubmitted: (_) => _saveKey(),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: _well,
            hintText: "Freesound API key",
            hintStyle: 12.0.chrome(color: _soft),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 10,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(5),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          spacing: 6,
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

  Widget _starts() => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final words in _ideas)
        _Chip(
          label: words,
          onTap: _finder.busy ? null : () => widget.onSearch(words),
        ),
    ],
  );

  List<Widget> _found() {
    if (widget.query.isEmpty) return [_starts()];
    if (_finder.words != widget.query) {
      return [
        _Chip(
          key: const ValueKey("freesound:search"),
          label: "Search for “${widget.query}”",
          strong: true,
          onTap: _finder.busy ? null : () => widget.onSearch(widget.query),
        ),
      ];
    }
    if (_finder.searching) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Center(child: _Spinner()),
        ),
      ];
    }
    return [
      if (_finder.problem case final problem?) _said(problem, _problem),
      if (_finder.hits.isEmpty && _finder.problem == null)
        _said("Nothing found", _soft),
      for (final hit in _finder.hits)
        widget.added(hit) ??
            _HitRow(
              key: ValueKey("freesound:hit:${hit.id}"),
              hit: hit,
              finder: _finder,
              onAdd: () => widget.onAdd(hit),
            ),
    ];
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _finder,
    builder: (context, _) => Padding(
      key: const ValueKey("browser:freesound"),
      padding: const EdgeInsets.fromLTRB(3, 8, 0, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: 26, child: _title()),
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

ButtonStyle _iconLook({Color? fill}) => IconButton.styleFrom(
  fixedSize: const Size.square(26),
  minimumSize: const Size.square(26),
  padding: EdgeInsets.zero,
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  backgroundColor: fill,
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
);

class _Spinner extends StatelessWidget {
  const _Spinner();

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
    super.key,
  });

  final String label;
  final VoidCallback? onTap;
  final bool strong;

  @override
  Widget build(BuildContext context) => Material(
    color: strong ? _chosen : _raised,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(6),
      side: strong ? const BorderSide(color: _line) : BorderSide.none,
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      canRequestFocus: false,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: 12.0.chrome(
            weight: 600,
            color: strong ? _iris : ChromeColors.text,
          ),
        ),
      ),
    ),
  );
}

class _HitRow extends StatelessWidget {
  const _HitRow({
    required this.hit,
    required this.finder,
    required this.onAdd,
    super.key,
  });

  final FreesoundHit hit;
  final FreesoundFinder finder;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final on = finder.listening == hit.id;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: on ? _chosen : Colors.transparent,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        children: [
          if (finder.player != null)
            IconButton(
              key: ValueKey("freesound:play:${hit.id}"),
              tooltip: on ? "Stop" : "Listen",
              style: _iconLook(),
              iconSize: 17,
              color: on ? _iris : _soft,
              onPressed: finder.busy ? null : () => finder.listen(hit),
              icon: on && finder.heard != hit.id
                  ? const _Spinner()
                  : Icon(on ? Icons.stop_rounded : Icons.play_arrow_rounded),
            ),
          const SizedBox(width: 4),
          Expanded(
            child: Tooltip(
              message: "${hit.name} by ${hit.author}",
              waitDuration: 600.ms,
              child: Text(
                hit.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: 13.0.chrome(weight: 450),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            "${(hit.length.inMilliseconds / 1000).toStringAsFixed(1)}s",
            style: 11.0.chrome(color: _soft),
          ),
          const SizedBox(width: 4),
          IconButton(
            key: ValueKey("freesound:add:${hit.id}"),
            tooltip: "Add to Library",
            style: _iconLook(),
            iconSize: 17,
            color: _iris,
            onPressed: finder.busy ? null : onAdd,
            icon: finder.adding == hit.id
                ? const _Spinner()
                : const Icon(Icons.add_rounded),
          ),
        ],
      ),
    );
  }
}
