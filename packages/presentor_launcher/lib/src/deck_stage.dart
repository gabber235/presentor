import "dart:math";

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/picker_chrome.dart";
import "package:presentor_launcher/src/slide_thumbnail.dart";

/// A deck and the slide, and optionally the stage, picked in it.
@immutable
class DeckSelection {
  /// Selects [slide] of [deck], and [stage] of it when given.
  const DeckSelection(this.deck, {this.slide = 0, this.stage});

  /// The selected deck.
  final Deck deck;

  /// The index of the slide shown on the stage.
  final int slide;

  /// The stage of [slide] that was picked, or `null` when only the slide was
  /// picked. The preview then shows the slide with every build and the deck
  /// starts at the beginning of the slide.
  final int? stage;

  /// Where the presentation starts for this selection.
  PresentationPosition get position => PresentationPosition(slide, stage ?? 0);

  /// Which slide, and stage when one is picked, the preview shows, such as
  /// "Slide 3 of 8, stage 2 of 4". The first slide without a stage shows the
  /// number of slides instead.
  String positionLabel(SlideStills stills) {
    final stage = this.stage;
    if (slide == 0 && stage == null) return deck.slideCountLabel;
    final slideLabel = "Slide ${slide + 1} of ${deck.slides.length}";
    if (stage == null) return slideLabel;
    final stages = stills.stageCount((deck, slide));
    final stageLabel = stages == null
        ? "stage ${stage + 1}"
        : "stage ${stage + 1} of $stages";
    return "$slideLabel, $stageLabel";
  }

  @override
  bool operator ==(Object other) =>
      other is DeckSelection &&
      other.deck == deck &&
      other.slide == slide &&
      other.stage == stage;

  @override
  int get hashCode => Object.hash(deck, slide, stage);
}

/// The right side of the picker: a large live preview of the selected slide,
/// the deck details, a start button and a filmstrip of every slide.
class DeckStage extends StatelessWidget {
  /// Creates the stage for [selection].
  const DeckStage({
    required this.selection,
    required this.stills,
    required this.scale,
    required this.filmstripFocus,
    required this.onFilmstripKey,
    required this.onSelectSlide,
    required this.stageFocus,
    required this.onStageKey,
    required this.onSelectStage,
    required this.onStart,
    required this.onExport,
    this.onStyle,
    super.key,
  });

  /// The deck, slide and stage shown.
  final DeckSelection selection;

  /// Shared stills for the previews and thumbnails.
  final SlideStills stills;

  /// How much to scale the stage, see [PickerScale.pickerScale].
  final double scale;

  /// Focus of the slide filmstrip.
  final FocusNode filmstripFocus;

  /// Handles keys while the filmstrip has focus.
  final FocusOnKeyEventCallback onFilmstripKey;

  /// Called with the index of a slide picked in the filmstrip.
  final ValueChanged<int> onSelectSlide;

  /// Focus of the stage row.
  final FocusNode stageFocus;

  /// Handles keys while the stage row has focus.
  final FocusOnKeyEventCallback onStageKey;

  /// Called with the index of a stage picked in the stage row.
  final ValueChanged<int> onSelectStage;

  /// Called when the presenter starts the selected deck.
  final VoidCallback onStart;

  /// Called when the presenter asks for a handout of the deck, or `null`
  /// where handouts cannot be exported, which hides the button.
  final VoidCallback? onExport;

  /// Called when the presenter opens the style picker, or `null` to hide
  /// its button.
  final VoidCallback? onStyle;

  @override
  Widget build(BuildContext context) {
    final deck = selection.deck;
    final subtitle = deck.subtitle;
    final position = selection.positionLabel(stills);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        48 * scale,
        36 * scale,
        48 * scale,
        24 * scale,
      ),
      child: Column(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final detailsHeight = 104 * scale;
                final previewWidth = min(
                  constraints.maxWidth,
                  (constraints.maxHeight - detailsHeight) * 16 / 9,
                );
                return Center(
                  child: SizedBox(
                    width: previewWidth,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.35),
                                blurRadius: 40 * scale,
                                offset: Offset(0, 16 * scale),
                              ),
                            ],
                          ),
                          child: SlideThumbnail(
                            key: ValueKey(selection),
                            deck: deck,
                            slide: selection.slide,
                            stage: selection.stage,
                            stills: stills,
                            live: true,
                          ),
                        ),
                        SizedBox(height: 24 * scale),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    deck.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: scale.plex(
                                      size: 28,
                                      weight: 650,
                                      height: 1.15,
                                      color: PickerColors.onStage,
                                    ),
                                  ),
                                  SizedBox(height: 6 * scale),
                                  Text(
                                    [?subtitle, position].join("   "),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: scale.plex(
                                      size: 15,
                                      color: PickerColors.onStageMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(width: 24 * scale),
                            if (onStyle case final onStyle?) ...[
                              PickerButton(
                                label: "Style",
                                kind: PickerButtonKind.secondary,
                                scale: scale,
                                onPressed: onStyle,
                              ),
                              SizedBox(width: 12 * scale),
                            ],
                            if (onExport case final onExport?) ...[
                              PickerButton(
                                label: "Export handout",
                                kind: PickerButtonKind.secondary,
                                scale: scale,
                                onPressed: onExport,
                              ),
                              SizedBox(width: 12 * scale),
                            ],
                            PickerButton(
                              label: "Start presentation",
                              scale: scale,
                              onPressed: onStart,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          SizedBox(height: 20 * scale),
          Focus(
            focusNode: filmstripFocus,
            onKeyEvent: onFilmstripKey,
            child: ListenableBuilder(
              listenable: filmstripFocus,
              builder: (context, _) => Filmstrip(
                deck: deck,
                selected: selection.slide,
                focused: filmstripFocus.hasFocus,
                stills: stills,
                scale: scale,
                onSelect: onSelectSlide,
              ),
            ),
          ),
          SizedBox(height: 8 * scale),
          Focus(
            focusNode: stageFocus,
            onKeyEvent: onStageKey,
            child: ListenableBuilder(
              listenable: stageFocus,
              builder: (context, _) => StageStrip(
                deck: deck,
                slide: selection.slide,
                selected: selection.stage,
                focused: stageFocus.hasFocus,
                stills: stills,
                scale: scale,
                onSelect: onSelectStage,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A numbered row with a thumbnail of every slide of [deck]. Thumbnails are
/// only built for the slides scrolled into view.
class Filmstrip extends StatelessWidget {
  /// Creates a filmstrip of [deck].
  const Filmstrip({
    required this.deck,
    required this.selected,
    required this.focused,
    required this.stills,
    required this.scale,
    required this.onSelect,
    super.key,
  });

  /// The deck whose slides are shown.
  final Deck deck;

  /// The index of the selected slide.
  final int selected;

  /// Whether the keyboard is in the filmstrip.
  final bool focused;

  /// Shared stills for the thumbnails.
  final SlideStills stills;

  /// How much to scale the strip, see [PickerScale.pickerScale].
  final double scale;

  /// Called with the index of the slide the presenter picks.
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return _ThumbnailStrip(
      resetKey: deck,
      count: deck.slides.length,
      selected: selected,
      focused: focused,
      itemWidth: 160 * scale,
      scale: scale,
      onSelect: onSelect,
      label: (index) => "${index + 1}",
      semanticsLabel: (index) => "Slide ${index + 1}",
      thumbnail: (index) => SlideThumbnail(
        key: ValueKey((deck, index)),
        deck: deck,
        slide: index,
        stills: stills,
      ),
    );
  }
}

/// A row with a smaller thumbnail of every stage of [slide], each a still of
/// the slide waiting at that stage.
///
/// Keeps its height while the number of stages is not known yet, so the
/// preview above does not jump.
class StageStrip extends StatelessWidget {
  /// Creates a row of the stages of [slide] in [deck].
  const StageStrip({
    required this.deck,
    required this.slide,
    required this.selected,
    required this.focused,
    required this.stills,
    required this.scale,
    required this.onSelect,
    super.key,
  });

  /// The deck the slide belongs to.
  final Deck deck;

  /// The index of the slide whose stages are shown.
  final int slide;

  /// The picked stage, or `null` when only the slide was picked.
  final int? selected;

  /// Whether the keyboard is in the stage row.
  final bool focused;

  /// Shared stills for the thumbnails.
  final SlideStills stills;

  /// How much to scale the row, see [PickerScale.pickerScale].
  final double scale;

  /// Called with the index of the stage the presenter picks.
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: stills,
      builder: (context, _) => _ThumbnailStrip(
        resetKey: (deck, slide),
        count: stills.stageCount((deck, slide)) ?? 0,
        selected: selected,
        focused: focused,
        itemWidth: 104 * scale,
        scale: scale,
        onSelect: onSelect,
        label: (index) => "Stage ${index + 1}",
        semanticsLabel: (index) => "Stage ${index + 1}",
        thumbnail: (index) => SlideThumbnail(
          key: ValueKey((deck, slide, index)),
          deck: deck,
          slide: slide,
          stage: index,
          stills: stills,
        ),
      ),
    );
  }
}

/// A horizontal row of [count] labelled thumbnails with a ring around the
/// [selected] one. Thumbnails are only built for the items scrolled into
/// view, and the row scrolls back to the start when [resetKey] changes.
class _ThumbnailStrip extends StatefulWidget {
  const _ThumbnailStrip({
    required this.resetKey,
    required this.count,
    required this.selected,
    required this.focused,
    required this.itemWidth,
    required this.scale,
    required this.onSelect,
    required this.label,
    required this.semanticsLabel,
    required this.thumbnail,
  });

  final Object resetKey;
  final int count;
  final int? selected;
  final bool focused;
  final double itemWidth;
  final double scale;
  final ValueChanged<int> onSelect;
  final String Function(int index) label;
  final String Function(int index) semanticsLabel;
  final Widget Function(int index) thumbnail;

  @override
  State<_ThumbnailStrip> createState() => _ThumbnailStripState();
}

class _ThumbnailStripState extends State<_ThumbnailStrip> {
  final _scroll = ScrollController();

  double get _gap => 12 * widget.scale;

  @override
  void didUpdateWidget(_ThumbnailStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.resetKey != widget.resetKey && _scroll.hasClients) {
      _scroll.jumpTo(0);
    }
    if (oldWidget.selected != widget.selected) _revealSelected();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _revealSelected() {
    final selected = widget.selected;
    if (selected == null || !_scroll.hasClients) return;
    final position = _scroll.position;
    final start = selected * (widget.itemWidth + _gap);
    final end = start + widget.itemWidth;
    final target = start < position.pixels
        ? start
        : end > position.pixels + position.viewportDimension
        ? end - position.viewportDimension
        : null;
    if (target == null) return;
    _scroll.animateTo(
      target.clamp(0, position.maxScrollExtent),
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scale = widget.scale;
    final ring = 2.5 * scale;
    return SizedBox(
      height: widget.itemWidth * 9 / 16 + ring * 4 + 26 * scale,
      child: ListView.separated(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        itemCount: widget.count,
        separatorBuilder: (context, _) => SizedBox(width: _gap),
        itemBuilder: (context, index) {
          final selected = index == widget.selected;
          return SizedBox(
            width: widget.itemWidth + ring * 4,
            child: Semantics(
              button: true,
              selected: selected,
              label: widget.semanticsLabel(index),
              child: GestureDetector(
                onTap: () => widget.onSelect(index),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: EdgeInsets.all(ring),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(5 * scale),
                          border: Border.all(
                            width: ring,
                            color: !selected
                                ? Colors.transparent
                                : widget.focused
                                ? PickerColors.selection
                                : PickerColors.onStageMuted,
                          ),
                        ),
                        child: widget.thumbnail(index),
                      ),
                      SizedBox(height: 4 * scale),
                      Padding(
                        padding: EdgeInsets.only(left: ring),
                        child: Text(
                          widget.label(index),
                          style: scale.plex(
                            size: 13,
                            weight: selected ? 650 : 400,
                            color: selected
                                ? PickerColors.onStage
                                : PickerColors.onStageMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The stage while the search matches no deck.
class EmptyStage extends StatelessWidget {
  /// Creates the empty stage.
  const EmptyStage({required this.scale, super.key});

  /// How much to scale the stage, see [PickerScale.pickerScale].
  final double scale;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(48 * scale),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "No deck to preview",
              style: scale.plex(
                size: 22,
                weight: 620,
                color: PickerColors.onStage,
              ),
            ),
            SizedBox(height: 8 * scale),
            Text(
              "Change the search to find a deck, or press Esc to see all decks.",
              textAlign: TextAlign.center,
              style: scale.plex(size: 15, color: PickerColors.onStageMuted),
            ),
          ],
        ),
      ),
    );
  }
}
