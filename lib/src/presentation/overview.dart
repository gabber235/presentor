import "dart:math";

import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A grid with a thumbnail of every slide, to pick the slide to go to.
///
/// Each thumbnail shows its slide at the last stage with [SlideAtStage],
/// with live content ([LiveOnly]) replaced by its placeholder and tickers
/// muted, so heavy slides stay cheap. Thumbnails are built only while they
/// are scrolled into view.
///
/// | Key | Action |
/// | --- | --- |
/// | Arrows, Page Up, Page Down, Home, End | Move the selection |
/// | Digits | Select the slide with that number |
/// | Enter or Space | Go to the selected slide |
/// | Escape or O | Close the overview |
///
/// A tap on a thumbnail goes to its slide. The overview builds every slide
/// it shows, so the presentation must not build the same slides while it is
/// open, since slides may hold global keys.
class SlideOverview extends StatefulWidget {
  /// Creates an overview of [slides].
  const SlideOverview({
    required this.slides,
    required this.current,
    required this.canvasSize,
    required this.onSelected,
    required this.onClosed,
    this.title,
    super.key,
  });

  /// The slides of the deck.
  final List<Slide> slides;

  /// The name of the deck, shown above the slides.
  final String? title;

  /// The index of the slide being presented, selected when the overview
  /// opens.
  final int current;

  /// The size each slide is laid out at before it is scaled down.
  final Size canvasSize;

  /// Called with the index of the slide to go to.
  final ValueChanged<int> onSelected;

  /// Called when the overview closes without picking a slide.
  final VoidCallback onClosed;

  @override
  State<SlideOverview> createState() => _SlideOverviewState();
}

const _spacing = 28.0;
const _margin = 48.0;
const _labelHeight = 34.0;

/// Room below the grid, so the last row clears the presenter dock.
const _bottomRoom = 120.0;

/// About how wide a thumbnail is, in logical pixels.
const _thumbnailWidth = 380.0;

class _SlideOverviewState extends State<SlideOverview> {
  late int _selected = widget.current.clamp(0, widget.slides.length - 1);
  var _typed = "";
  var _columns = 1;
  var _rowExtent = 0.0;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _reveal(animate: false),
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _select(int index) {
    final selected = index.clamp(0, widget.slides.length - 1);
    if (selected == _selected) return;
    setState(() => _selected = selected);
    _reveal();
  }

  /// Scrolls the row of the selected slide into view.
  void _reveal({bool animate = true}) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final top = _selected ~/ _columns * _rowExtent;
    final bottom = top + _rowExtent - _spacing;
    final viewport = position.viewportDimension;
    final target = switch (position.pixels) {
      final pixels when top < pixels => top,
      final pixels when bottom > pixels + viewport - _bottomRoom =>
        bottom - viewport + _bottomRoom,
      _ => null,
    };
    if (target == null) return;
    final offset = target.clamp(0.0, position.maxScrollExtent);
    if (!animate) return _scroll.jumpTo(offset);
    _scroll.animateTo(offset, duration: 200.ms, curve: Curves.easeOut);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    if (event.digit case final digit?) {
      _typeDigit(digit);
      return KeyEventResult.handled;
    }
    _typed = "";
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.pageUp:
        _select(_selected - 1);
      case LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.pageDown:
        _select(_selected + 1);
      case LogicalKeyboardKey.arrowUp:
        _select(_selected - _columns);
      case LogicalKeyboardKey.arrowDown:
        _select(_selected + _columns);
      case LogicalKeyboardKey.home:
        _select(0);
      case LogicalKeyboardKey.end:
        _select(widget.slides.length - 1);
      case LogicalKeyboardKey.enter ||
          LogicalKeyboardKey.numpadEnter ||
          LogicalKeyboardKey.space:
        if (event is KeyDownEvent) widget.onSelected(_selected);
      case LogicalKeyboardKey.escape || LogicalKeyboardKey.keyO:
        if (event is KeyDownEvent) widget.onClosed();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// Selects the slide whose number has been typed so far, starting a new
  /// number when the digits no longer name a slide.
  void _typeDigit(int digit) {
    final number = int.parse("$_typed$digit");
    _typed = number <= widget.slides.length ? "$number" : "$digit";
    _select(int.parse(_typed) - 1);
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.slides.length;
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: ColoredBox(
        color: ChromeColors.navy,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(_margin, 32, _margin, 20),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (widget.title case final title?) ...[
                          Flexible(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: 28.0.chrome(weight: 650, height: 1.1),
                            ),
                          ),
                          const SizedBox(width: 16),
                        ],
                        Text(
                          count == 1 ? "1 slide" : "$count slides",
                          style: 17.0.chrome(
                            weight: 400,
                            color: ChromeColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (MediaQuery.sizeOf(context).width > 800) ...[
                    const ChromeKeyHint(keys: ["←", "→"], label: "move"),
                    const SizedBox(width: 20),
                    const ChromeKeyHint(keys: ["Enter"], label: "open"),
                    const SizedBox(width: 20),
                  ],
                  TextButton.icon(
                    onPressed: widget.onClosed,
                    icon: const Icon(
                      Icons.arrow_back_rounded,
                      color: ChromeColors.text,
                    ),
                    label: Text("Back", style: 16.0.chrome(weight: 600)),
                  ),
                  const ChromeKeyCap("Esc"),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth - _margin * 2;
                  _columns = max(1, (width / _thumbnailWidth).round());
                  final tileWidth =
                      (width - _spacing * (_columns - 1)) / _columns;
                  final tileHeight =
                      (tileWidth - _ring * 2) / widget.canvasSize.aspectRatio +
                      _ring * 2 +
                      _labelHeight;
                  _rowExtent = tileHeight + _spacing;
                  return GridView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(
                      _margin,
                      0,
                      _margin,
                      _bottomRoom,
                    ),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: _columns,
                      mainAxisSpacing: _spacing,
                      crossAxisSpacing: _spacing,
                      mainAxisExtent: tileHeight,
                    ),
                    itemCount: count,
                    itemBuilder: (context, index) => _OverviewTile(
                      key: ValueKey(widget.slides[index]),
                      slides: widget.slides,
                      index: index,
                      canvasSize: widget.canvasSize,
                      selected: index == _selected,
                      current: index == widget.current,
                      onTap: () => widget.onSelected(index),
                      title: widget.title,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The width of the ring around the selected slide and the gap inside it.
const _ring = 7.0;

class _OverviewTile extends StatelessWidget {
  const _OverviewTile({
    required this.slides,
    required this.index,
    required this.canvasSize,
    required this.selected,
    required this.current,
    required this.onTap,
    this.title,
    super.key,
  });

  final List<Slide> slides;
  final int index;
  final Size canvasSize;

  /// The name of the deck, for the slide footer.
  final String? title;
  final bool selected;
  final bool current;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: current ? "Slide ${index + 1}, shown now" : "Slide ${index + 1}",
      child: GestureDetector(
        onTap: onTap,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(_ring - 3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      width: 3,
                      color: selected
                          ? ChromeColors.accent
                          : Colors.transparent,
                    ),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(7),
                        child: SlidePicture(
                          slides: slides,
                          index: index,
                          canvasSize: canvasSize,
                          title: title,
                        ),
                      ),
                      if (current)
                        Positioned(
                          left: 8,
                          top: 8,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: ChromeColors.accent,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              child: Text(
                                "Now",
                                style: 13.0.chrome(
                                  weight: 650,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              SizedBox(
                height: _labelHeight,
                child: Padding(
                  padding: const EdgeInsets.only(left: _ring + 2, top: 8),
                  child: Text(
                    "${index + 1}",
                    style: 15.0.chrome(
                      weight: selected ? 650 : 450,
                      color: selected ? ChromeColors.text : ChromeColors.muted,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A still picture of slide [index] of [slides] at [stage], laid out at [canvasSize] and
/// scaled to fit, as the overview and the presenter view show slides.
///
/// It does not animate or take input, and shows a note in place of a slide
/// that throws while it is built. In a deck with [Deck.secrets] it is
/// [SpoilerSafe]: a revealed secret stays covered here until the audience has
/// seen it, since the picture can show an answer the room has not reached
/// yet.
class SlidePicture extends StatelessWidget {
  /// Creates a still of slide [index] of [slides].
  const SlidePicture({
    required this.slides,
    required this.index,
    required this.canvasSize,
    this.stage,
    this.title,
    super.key,
  });

  /// The deck the slide is part of.
  final List<Slide> slides;

  /// The place of the slide in [slides], counting from 0.
  final int index;

  /// The size the slide is laid out at before it is scaled to fit.
  final Size canvasSize;

  /// The stage to show, or `null` for the last one, as in [SlideAtStage].
  final int? stage;

  /// The name of the deck, for the slide footer.
  final String? title;

  @override
  Widget build(BuildContext context) {
    // Inside the presentation of this deck, every picture starts from the
    // one play of the deck instead of playing it through for itself.
    final presented = Presentation.maybePresentorOf(context)?.playthrough;
    final playthrough = identical(presented?.slides, slides) ? presented : null;
    return RepaintBoundary(
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: TickerMode(
            enabled: false,
            child: SpoilerSafe(
              child: LiveMode(
                enabled: false,
                child: DesignCanvas(
                  designSize: canvasSize,
                  child: SlideAtStage(
                    slides: slides,
                    index: index,
                    stage: stage,
                    playthrough: playthrough,
                    title: title,
                    errorBuilder: (context, _) =>
                        _BrokenThumbnail(index: index),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BrokenThumbnail extends StatelessWidget {
  const _BrokenThumbnail({required this.index});

  final int index;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: ChromeColors.raised,
      child: Center(
        child: Text(
          "Slide ${index + 1} could not be shown",
          style: 48.0.chrome(color: ChromeColors.muted),
        ),
      ),
    );
  }
}

/// Reads digits from key presses, for typing a slide number.
extension SlideNumberKey on KeyEvent {
  /// The digit this key types, from the number row or the number pad, or
  /// `null` for any other key.
  int? get digit => _digits[logicalKey];
}

const _digitKeys = [
  LogicalKeyboardKey.digit0,
  LogicalKeyboardKey.digit1,
  LogicalKeyboardKey.digit2,
  LogicalKeyboardKey.digit3,
  LogicalKeyboardKey.digit4,
  LogicalKeyboardKey.digit5,
  LogicalKeyboardKey.digit6,
  LogicalKeyboardKey.digit7,
  LogicalKeyboardKey.digit8,
  LogicalKeyboardKey.digit9,
];

const _numpadKeys = [
  LogicalKeyboardKey.numpad0,
  LogicalKeyboardKey.numpad1,
  LogicalKeyboardKey.numpad2,
  LogicalKeyboardKey.numpad3,
  LogicalKeyboardKey.numpad4,
  LogicalKeyboardKey.numpad5,
  LogicalKeyboardKey.numpad6,
  LogicalKeyboardKey.numpad7,
  LogicalKeyboardKey.numpad8,
  LogicalKeyboardKey.numpad9,
];

final _digits = {
  for (final keys in [_digitKeys, _numpadKeys])
    for (final (digit, key) in keys.indexed) key: digit,
};
