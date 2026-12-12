import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/picker_chrome.dart";
import "package:presentor_launcher/src/slide_thumbnail.dart";

/// One line in the deck list: a group header or a deck.
sealed class DeckListEntry {
  const DeckListEntry();

  /// What stays the same for this entry when the list is filtered or a group
  /// is collapsed: the deck itself, or the group name.
  Object get id;
}

/// A group header line: the group name, how many decks it holds and whether it is open.
final class GroupEntry extends DeckListEntry {
  /// Creates the header line of the group [name].
  const GroupEntry(
    this.name, {
    required this.deckCount,
    required this.expanded,
  });

  /// The group name, as set on each deck.
  final String name;

  /// How many decks in the group match the search.
  final int deckCount;

  /// Whether the group's decks are listed below it.
  final bool expanded;

  @override
  Object get id => name;
}

/// A line for one deck.
final class DeckEntry extends DeckListEntry {
  /// Creates the line for [deck].
  const DeckEntry(this.deck);

  /// The deck this line shows.
  final Deck deck;

  @override
  Object get id => deck;
}

/// Turns a list of decks into the lines of the deck list.
extension DeckListing on Iterable<Deck> {
  /// The lines of the deck list: decks without a group first, then every
  /// group in the order its first deck appears, followed by its decks unless
  /// the group is [collapsed].
  ///
  /// A non-empty [query] keeps the decks whose title, subtitle or group
  /// contains it, ignoring case, and shows every group that has a match.
  List<DeckListEntry> listing({
    String query = "",
    Set<String> collapsed = const {},
  }) {
    final search = query.trim().toLowerCase();
    bool matches(Deck deck) =>
        search.isEmpty ||
        [
          deck.title,
          deck.subtitle,
          deck.group,
        ].any((text) => text?.toLowerCase().contains(search) ?? false);

    final shown = where(matches);
    final groups = <String, List<Deck>>{};
    for (final deck in shown) {
      final group = deck.group;
      if (group != null) groups.putIfAbsent(group, () => []).add(deck);
    }
    return [
      for (final deck in shown)
        if (deck.group == null) DeckEntry(deck),
      for (final MapEntry(key: name, value: decks) in groups.entries) ...[
        GroupEntry(
          name,
          deckCount: decks.length,
          expanded: search.isNotEmpty || !collapsed.contains(name),
        ),
        if (search.isNotEmpty || !collapsed.contains(name))
          for (final deck in decks) DeckEntry(deck),
      ],
    ];
  }
}

/// The search field above the deck list.
class DeckSearchField extends StatelessWidget {
  /// Creates the search field.
  const DeckSearchField({
    required this.controller,
    required this.focusNode,
    required this.scale,
    required this.onChanged,
    required this.onSubmitted,
    super.key,
  });

  /// Holds the text typed into the field.
  final TextEditingController controller;

  /// Focus of the field, so keys like slash can jump into it.
  final FocusNode focusNode;

  /// How much to scale the field, see [PickerScale.pickerScale].
  final double scale;

  /// Called whenever the search text changes.
  final ValueChanged<String> onChanged;

  /// Called when the presenter presses Enter in the field.
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8 * scale),
      borderSide: const BorderSide(color: PickerColors.edge),
    );
    final showShortcut = !focusNode.hasFocus && controller.text.isEmpty;
    return TextField(
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      textInputAction: TextInputAction.search,
      cursorColor: PickerColors.selection,
      style: scale.plex(size: 14),
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: Colors.white,
        hintText: "Search decks",
        hintStyle: scale.plex(size: 14, color: PickerColors.muted),
        prefixIcon: Icon(
          Icons.search,
          size: 18 * scale,
          color: PickerColors.muted,
        ),
        suffixIcon: showShortcut
            ? Padding(
                padding: EdgeInsets.all(9 * scale),
                child: KeyCap(scale: scale, child: const Text("/")),
              )
            : null,
        suffixIconConstraints: const BoxConstraints(),
        contentPadding: EdgeInsets.symmetric(
          horizontal: 12 * scale,
          vertical: 11 * scale,
        ),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: BorderSide(
            color: PickerColors.selection,
            width: 2 * scale,
          ),
        ),
      ),
    );
  }
}

/// A group header that collapses or expands its decks.
class DeckGroupHeader extends StatelessWidget {
  /// Creates the header for [entry].
  const DeckGroupHeader({
    required this.entry,
    required this.scale,
    required this.atCursor,
    required this.onTap,
    super.key,
  });

  /// The group this header shows.
  final GroupEntry entry;

  /// How much to scale the header, see [PickerScale.pickerScale].
  final double scale;

  /// Whether the keyboard is on this header.
  final bool atCursor;

  /// Called when the header is tapped, to collapse or expand it.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: 10 * scale),
      child: Semantics(
        button: true,
        expanded: entry.expanded,
        child: InkWell(
          onTap: onTap,
          canRequestFocus: false,
          borderRadius: BorderRadius.circular(6 * scale),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: 8 * scale,
              vertical: 6 * scale,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6 * scale),
              border: Border.all(
                width: 2 * scale,
                color: atCursor ? PickerColors.selection : Colors.transparent,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  entry.expanded ? Icons.expand_more : Icons.chevron_right,
                  size: 20 * scale,
                  color: PickerColors.muted,
                ),
                SizedBox(width: 6 * scale),
                Expanded(
                  child: Text(
                    entry.name,
                    style: scale.plex(size: 14, weight: 620),
                  ),
                ),
                Text(
                  entry.deckCount == 1 ? "1 deck" : "${entry.deckCount} decks",
                  style: scale.plex(size: 13, color: PickerColors.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A deck in the list: its first slide, title, subtitle and slide count.
class DeckRow extends StatefulWidget {
  /// Creates the row for [deck].
  const DeckRow({
    required this.deck,
    required this.stills,
    required this.scale,
    required this.selected,
    required this.atCursor,
    required this.indented,
    required this.onTap,
    super.key,
  });

  /// The deck this row shows.
  final Deck deck;

  /// Shared stills, so the row shows a thumbnail without building the slide again.
  final SlideStills stills;

  /// How much to scale the row, see [PickerScale.pickerScale].
  final double scale;

  /// Whether this deck is shown on the stage.
  final bool selected;

  /// Whether the keyboard is on this deck.
  final bool atCursor;

  /// Whether the deck sits inside a group.
  final bool indented;

  /// Called when the row is tapped, to select the deck.
  final VoidCallback onTap;

  @override
  State<DeckRow> createState() => _DeckRowState();
}

class _DeckRowState extends State<DeckRow> {
  var _hovered = false;

  @override
  Widget build(BuildContext context) {
    final scale = widget.scale;
    final deck = widget.deck;
    final subtitle = deck.subtitle;
    final ring = 2.5 * scale;
    final ringColor = widget.atCursor
        ? PickerColors.selection
        : widget.selected
        ? PickerColors.edgeHover
        : Colors.transparent;
    return Padding(
      padding: EdgeInsets.only(left: widget.indented ? 14 * scale : 0),
      child: MergeSemantics(
        child: Semantics(
          button: true,
          selected: widget.selected,
          child: InkWell(
            onTap: widget.onTap,
            canRequestFocus: false,
            onHover: (hovered) => setState(() => _hovered = hovered),
            mouseCursor: SystemMouseCursors.click,
            borderRadius: BorderRadius.circular(8 * scale),
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              padding: EdgeInsets.all(8 * scale),
              decoration: BoxDecoration(
                color: widget.selected
                    ? PickerColors.rowSelected
                    : _hovered
                    ? PickerColors.rowHovered
                    : PickerColors.rowIdle,
                borderRadius: BorderRadius.circular(8 * scale),
              ),
              child: Row(
                children: [
                  Container(
                    width: 148 * scale,
                    padding: EdgeInsets.all(ring),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6 * scale),
                      border: Border.all(width: ring, color: ringColor),
                    ),
                    child: DecoratedBox(
                      position: DecorationPosition.foreground,
                      decoration: BoxDecoration(
                        border: Border.all(color: PickerColors.edge),
                      ),
                      child: SlideThumbnail(
                        key: ObjectKey(deck),
                        deck: deck,
                        stills: widget.stills,
                      ),
                    ),
                  ),
                  SizedBox(width: 14 * scale),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          deck.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: scale.plex(
                            size: 16,
                            weight: 600,
                            height: 1.25,
                          ),
                        ),
                        SizedBox(height: 2 * scale),
                        if (subtitle != null)
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: scale.plex(
                              size: 13,
                              color: PickerColors.muted,
                            ),
                          ),
                        Text(
                          deck.slideCountLabel,
                          style: scale.plex(
                            size: 13,
                            color: PickerColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shown instead of the list when no deck matches the search.
class NoMatchingDecks extends StatelessWidget {
  /// Creates the message for a search on [query].
  const NoMatchingDecks({required this.query, required this.scale, super.key});

  /// The search text that matched nothing.
  final String query;

  /// How much to scale the message, see [PickerScale.pickerScale].
  final double scale;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.all(12 * scale),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "No decks match \"$query\"",
            style: scale.plex(size: 15, weight: 600),
          ),
          SizedBox(height: 4 * scale),
          Text(
            "Search for a word in a deck's title, subtitle or group. "
            "Press Esc to clear the search.",
            style: scale.plex(size: 13, color: PickerColors.muted, height: 1.4),
          ),
        ],
      ),
    );
  }
}
