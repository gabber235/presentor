import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/deck_list.dart";
import "package:presentor_launcher/src/deck_stage.dart";
import "package:presentor_launcher/src/handouts.dart";
import "package:presentor_launcher/src/opening/stored_picture.dart";
import "package:presentor_launcher/src/picker_chrome.dart";
import "package:presentor_launcher/src/slide_thumbnail.dart";
import "package:presentor_launcher/src/style_choice.dart";
import "package:presentor_launcher/src/style_file.dart";
import "package:presentor_launcher/src/style_picker.dart";

/// Lists every deck on the left, grouped and searchable, and previews the
/// selected deck on a stage on the right with a filmstrip of its slides.
///
/// In the list, up and down move through decks and group headers, page up
/// and page down (what clickers send) step through decks only, left and
/// right collapse and expand groups, and right on a deck moves into the
/// filmstrip. In the filmstrip, left and right (or page up and down) pick a
/// slide, where page up and down continue into the previous and next deck,
/// down moves into the stages of that slide, and up or Escape go back to the
/// list. In the stage row, left and right (or page up and down) pick
/// a stage and up or Escape go back to the filmstrip. Enter, Space or F5
/// start the selected deck at the selected slide and stage; `/`, Cmd+F or
/// Ctrl+F search.
class DeckPicker extends StatefulWidget {
  /// Creates a picker over [decks].
  const DeckPicker({
    required this.decks,
    required this.onStart,
    this.talksFolder,
    this.talkFolders = const {},
    this.pictures = const {},
    super.key,
  });

  /// Every deck the picker lists.
  final List<Deck> decks;

  /// Called with the selected deck and slide when the presenter starts it.
  final ValueChanged<DeckSelection> onStart;

  /// The root of the talks folder, where the style picker saves the folder
  /// style, or `null` when the launcher does not know it. Without it the
  /// style picker shows what to paste instead.
  final String? talksFolder;

  /// Source folders where individual talks may override the folder style.
  final Map<Deck, String> talkFolders;

  /// The picture each talk with 3D opens with, which the list shows too.
  final Map<Deck, StoredPicture> pictures;

  @override
  State<DeckPicker> createState() => _DeckPickerState();
}

class _DeckPickerState extends State<DeckPicker> {
  late final _stills = SlideStills(openings: widget.pictures);
  final _search = TextEditingController();
  final _searchFocus = FocusNode(debugLabel: "deck search");
  final _listFocus = FocusNode(debugLabel: "deck list");
  final _filmstripFocus = FocusNode(debugLabel: "filmstrip");
  final _stageFocus = FocusNode(debugLabel: "stages");
  final _rowKeys = <Object, GlobalKey>{};
  final _collapsed = <String>{};

  late DeckSelection _selection = DeckSelection(widget.decks.first);
  DeckSelection? _beforeSearch;

  /// Whether the handout is being exported, which takes the place of the
  /// stage.
  var _exporting = false;

  /// Whether the style picker takes the place of the stage.
  var _styling = false;
  late Object _cursor = _selection.deck;

  List<DeckListEntry> get _entries =>
      widget.decks.listing(query: _search.text, collapsed: _collapsed);

  @override
  void initState() {
    super.initState();
    for (final node in [
      _searchFocus,
      _listFocus,
      _filmstripFocus,
      _stageFocus,
    ]) {
      node.addListener(_refresh);
    }
  }

  @override
  void dispose() {
    _stills.dispose();
    _search.dispose();
    _searchFocus.dispose();
    _listFocus.dispose();
    _filmstripFocus.dispose();
    _stageFocus.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {});

  /// The decks the search keeps, whether or not their group is collapsed.
  Iterable<Deck> get _searchResults => widget.decks
      .listing(query: _search.text)
      .whereType<DeckEntry>()
      .map((entry) => entry.deck);

  void _start() {
    if (_searchResults.isEmpty || _exporting || _styling) return;
    widget.onStart(_selection);
  }

  /// Keeps the stage on a deck the search still shows: when the selected
  /// deck is filtered out, the first result is selected instead.
  void _onSearchChanged(String _) {
    setState(() {
      if (_search.text.isEmpty) {
        _selection = _beforeSearch ?? _selection;
        _cursor = _selection.deck;
        _beforeSearch = null;
        return;
      }
      _beforeSearch ??= _selection;
      final results = _searchResults;
      if (results.isEmpty || results.contains(_selection.deck)) return;
      _selection = DeckSelection(results.first);
      _cursor = results.first;
    });
  }

  void _moveCursorTo(DeckListEntry entry) {
    setState(() {
      _beforeSearch = null;
      _cursor = entry.id;
      if (entry case DeckEntry(:final deck) when deck != _selection.deck) {
        _selection = DeckSelection(deck);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = _rowKeys[entry.id]?.currentContext;
      if (row == null || !row.mounted) return;
      Scrollable.ensureVisible(
        row,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        duration: const Duration(milliseconds: 120),
      );
      Scrollable.ensureVisible(
        row,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        duration: const Duration(milliseconds: 120),
      );
    });
  }

  void _step(int direction, {bool decksOnly = false}) {
    final entries = _entries;
    var index = entries.indexWhere((entry) => entry.id == _cursor);
    while (true) {
      index += direction;
      if (index < 0 || index >= entries.length) return;
      if (!decksOnly || entries[index] is DeckEntry) break;
    }
    _moveCursorTo(entries[index]);
  }

  void _setCollapsed(String group, {required bool collapsed}) {
    setState(() {
      if (collapsed) {
        _collapsed.add(group);
      } else {
        _collapsed.remove(group);
      }
      _cursor = group;
    });
  }

  void _focusSearch() => _searchFocus.requestFocus();

  void _enterResults() {
    final first = _entries.whereType<DeckEntry>().firstOrNull;
    if (first != null) _moveCursorTo(first);
    _listFocus.requestFocus();
  }

  void _leaveSearch() {
    if (_search.text.isNotEmpty) {
      _search.clear();
      _onSearchChanged(_search.text);
    }
    _listFocus.requestFocus();
  }

  void _selectSlide(int slide) {
    final deck = _selection.deck;
    setState(
      () => _selection = DeckSelection(
        deck,
        slide: slide.clamp(0, deck.slides.length - 1),
      ),
    );
  }

  /// Picks the slide [direction] steps away. Past either end of the deck,
  /// [acrossDecks] moves on to the first slide of the next listed deck or
  /// the last slide of the previous one, so a clicker can walk every deck.
  void _stepSlide(int direction, {bool acrossDecks = false}) {
    final DeckSelection(:deck, :slide) = _selection;
    final next = slide + direction;
    if (!acrossDecks || (next >= 0 && next < deck.slides.length)) {
      return _selectSlide(next);
    }

    final decks = [
      for (final entry in _entries.whereType<DeckEntry>()) entry.deck,
    ];
    final current = decks.indexOf(deck);
    final index = current + direction;
    if (current < 0 || index < 0 || index >= decks.length) return;
    final target = decks[index];
    _moveCursorTo(DeckEntry(target));
    _selectSlide(direction > 0 ? 0 : target.slides.length - 1);
  }

  KeyEventResult _onListKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final entry = _entries.where((entry) => entry.id == _cursor).firstOrNull;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.escape when _search.text.isNotEmpty:
        _leaveSearch();
      case LogicalKeyboardKey.arrowDown:
        _step(1);
      case LogicalKeyboardKey.arrowUp:
        _step(-1);
      case LogicalKeyboardKey.pageDown:
        _step(1, decksOnly: true);
      case LogicalKeyboardKey.pageUp:
        _step(-1, decksOnly: true);
      case LogicalKeyboardKey.arrowLeft:
        _collapseOrClimb(entry);
      case LogicalKeyboardKey.arrowRight:
        _expandOrEnter(entry);
      case LogicalKeyboardKey.enter ||
          LogicalKeyboardKey.numpadEnter ||
          LogicalKeyboardKey.space ||
          LogicalKeyboardKey.f5:
        switch (entry) {
          case GroupEntry(:final name, :final expanded):
            _setCollapsed(name, collapsed: expanded);
          case DeckEntry() || null:
            _start();
        }
      case LogicalKeyboardKey.slash:
        _focusSearch();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _collapseOrClimb(DeckListEntry? entry) {
    switch (entry) {
      case GroupEntry(:final name, expanded: true):
        _setCollapsed(name, collapsed: true);
      case DeckEntry(:final deck):
        final header = _entries
            .whereType<GroupEntry>()
            .where((header) => header.name == deck.group)
            .firstOrNull;
        if (header != null) _moveCursorTo(header);
      case _:
        break;
    }
  }

  void _expandOrEnter(DeckListEntry? entry) {
    switch (entry) {
      case GroupEntry(:final name, expanded: false):
        _setCollapsed(name, collapsed: false);
      case GroupEntry(expanded: true):
        _step(1);
      case DeckEntry():
        _filmstripFocus.requestFocus();
      case null:
        break;
    }
  }

  /// Picks [stage] of the selected slide, clamped to its stages. Does nothing
  /// while the number of stages is not known yet.
  void _selectStage(int stage) {
    final DeckSelection(:deck, :slide) = _selection;
    final count = _stills.stageCount((deck, slide));
    if (count == null) return;
    setState(
      () => _selection = DeckSelection(
        deck,
        slide: slide,
        stage: stage.clamp(0, count - 1),
      ),
    );
  }

  void _enterStages() {
    final DeckSelection(:deck, :slide, :stage) = _selection;
    if (_stills.stageCount((deck, slide)) == null) return;
    _selectStage(stage ?? 0);
    _stageFocus.requestFocus();
  }

  KeyEventResult _onFilmstripKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowRight:
        _stepSlide(1);
      case LogicalKeyboardKey.arrowLeft:
        _stepSlide(-1);
      case LogicalKeyboardKey.pageDown:
        _stepSlide(1, acrossDecks: true);
      case LogicalKeyboardKey.pageUp:
        _stepSlide(-1, acrossDecks: true);
      case LogicalKeyboardKey.arrowDown:
        _enterStages();
      case LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.escape:
        _listFocus.requestFocus();
      case LogicalKeyboardKey.enter ||
          LogicalKeyboardKey.numpadEnter ||
          LogicalKeyboardKey.space ||
          LogicalKeyboardKey.f5:
        _start();
      case LogicalKeyboardKey.slash:
        _focusSearch();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  KeyEventResult _onStageKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final stage = _selection.stage ?? 0;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.pageDown:
        _selectStage(stage + 1);
      case LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.pageUp:
        _selectStage(stage - 1);
      case LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.escape:
        _filmstripFocus.requestFocus();
      case LogicalKeyboardKey.enter ||
          LogicalKeyboardKey.numpadEnter ||
          LogicalKeyboardKey.space ||
          LogicalKeyboardKey.f5:
        _start();
      case LogicalKeyboardKey.slash:
        _focusSearch();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _tapDeck(Deck deck) {
    final atCursor = _cursor == deck && _selection.deck == deck;
    if (atCursor && _listFocus.hasFocus) return _start();
    _moveCursorTo(DeckEntry(deck));
    _listFocus.requestFocus();
  }

  void _tapGroup(GroupEntry group) {
    _setCollapsed(group.name, collapsed: group.expanded);
    _listFocus.requestFocus();
  }

  void _tapSlide(int slide) {
    _selectSlide(slide);
    _filmstripFocus.requestFocus();
  }

  StyleSaver? get _styleSaver {
    final folder = widget.talksFolder;
    if (folder == null || !canSaveFolderStyle) return null;
    final talk = widget.talkFolders[_selection.deck];
    return (choice) => saveStyle(folder, choice, talk: talk);
  }

  void _closeStyle() {
    setState(() => _styling = false);
    _listFocus.requestFocus();
  }

  void _tapStage(int stage) {
    _selectStage(stage);
    _stageFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, meta: true):
            _focusSearch,
        const SingleActivator(LogicalKeyboardKey.keyF, control: true):
            _focusSearch,
      },
      child: Material(
        color: PickerColors.stage,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final scale = constraints.pickerScale;
            final size = BoxConstraints(
              minWidth: 640,
              minHeight: 360 * scale,
            ).constrain(constraints.biggest);
            final listWidth = (size.width * 0.33).clamp(
              (size.width * .42).clamp(0.0, 380 * scale),
              500 * scale,
            );
            return FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox.fromSize(
                size: size,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: listWidth,
                      child: ColoredBox(
                        color: PickerColors.panel,
                        child: SafeArea(
                          right: false,
                          child: _buildPanel(scale),
                        ),
                      ),
                    ),
                    Expanded(
                      child: SafeArea(
                        left: false,
                        child: switch ((
                          _searchResults.isEmpty,
                          _exporting,
                          _styling,
                        )) {
                          (true, _, _) => EmptyStage(scale: scale),
                          (_, _, true) => StylePicker(
                            key: ValueKey(_selection.deck),
                            deck: _selection.deck,
                            slide: _selection.slide,
                            scale: scale,
                            save: _styleSaver,
                            onClosed: _closeStyle,
                          ),
                          (_, true, _) => handoutExport(
                            key: ValueKey(_selection.deck),
                            deck: _selection.deck,
                            scale: scale,
                            onClosed: () => setState(() => _exporting = false),
                          ),
                          _ => DrawingFor(
                            DrawnFor.glance,
                            child: DeckStage(
                              selection: _selection,
                              stills: _stills,
                              scale: scale,
                              filmstripFocus: _filmstripFocus,
                              onFilmstripKey: _onFilmstripKey,
                              onSelectSlide: _tapSlide,
                              stageFocus: _stageFocus,
                              onStageKey: _onStageKey,
                              onSelectStage: _tapStage,
                              onStart: _start,
                              onExport: canExportHandouts
                                  ? () => setState(() => _exporting = true)
                                  : null,
                              onStyle: () => setState(() => _styling = true),
                            ),
                          ),
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildPanel(double scale) {
    final entries = _entries;
    final listFocused = _listFocus.hasFocus;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            20 * scale,
            22 * scale,
            20 * scale,
            14 * scale,
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: PresentorMark(scale: scale),
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 16 * scale),
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.arrowDown):
                  _enterResults,
              const SingleActivator(LogicalKeyboardKey.escape): _leaveSearch,
            },
            child: DeckSearchField(
              controller: _search,
              focusNode: _searchFocus,
              scale: scale,
              onChanged: _onSearchChanged,
              onSubmitted: (_) => _enterResults(),
            ),
          ),
        ),
        SizedBox(height: 8 * scale),
        Expanded(
          child: Focus(
            focusNode: _listFocus,
            autofocus: true,
            onKeyEvent: _onListKey,
            child: entries.isEmpty
                ? NoMatchingDecks(query: _search.text.trim(), scale: scale)
                : ListView(
                    padding: EdgeInsets.symmetric(
                      horizontal: 10 * scale,
                      vertical: 4 * scale,
                    ),
                    children: [
                      for (final entry in entries)
                        KeyedSubtree(
                          key: _rowKeys.putIfAbsent(entry.id, GlobalKey.new),
                          child: switch (entry) {
                            GroupEntry() => DeckGroupHeader(
                              entry: entry,
                              scale: scale,
                              atCursor: listFocused && entry.id == _cursor,
                              onTap: () => _tapGroup(entry),
                            ),
                            DeckEntry(:final deck) => DrawingFor(
                              DrawnFor.glance,
                              child: DeckRow(
                                deck: deck,
                                stills: _stills,
                                scale: scale,
                                selected: deck == _selection.deck,
                                atCursor: listFocused && deck == _cursor,
                                indented: deck.group != null,
                                onTap: () => _tapDeck(deck),
                              ),
                            ),
                          },
                        ),
                    ],
                  ),
          ),
        ),
        Padding(
          padding: EdgeInsets.all(18 * scale),
          child: KeyHints(scale: scale),
        ),
      ],
    );
  }
}
