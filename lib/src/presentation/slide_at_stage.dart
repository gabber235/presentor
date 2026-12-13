import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Shows slide [index] of [slides] the way a [Presentation] shows it at
/// [stage], without presenting it: there is no navigation, no ticker and no
/// slide transition.
///
/// Use it for anything that shows a slide other than the one being
/// presented, such as thumbnails, previews, exports and golden tests.
///
/// The slide gets its own [Signals]. From its first frame it shows the world
/// of the deck at that position, as [Presentor.jumpTo] does: the slide
/// starts from what the slides before it left behind, and plays to [stage]
/// as if next had been pressed the moment every stage came to rest, or
/// [Playthrough.hold] after it. When
/// [stage] is `null` it stops at the last stage, with every build shown and
/// before the animation that ends the slide.
///
/// With a [time], it shows [stage] that long after next was pressed for it
/// instead, mid animation, the way the [DebugHud] scrubs. When only the
/// time grows within the same stage, it plays on from the moment it showed,
/// so a film costs a frame per frame rather than a replay per frame. Use it
/// to look at a slide over time, such as for films and layout checks.
///
/// Nothing on a slide is measured into its signals, so it may show a slide
/// that is on screen elsewhere at the same time, such as the presented
/// slide.
class SlideAtStage extends StatefulWidget {
  /// Creates a view of slide [index] of [slides].
  const SlideAtStage({
    required this.slides,
    this.index = 0,
    this.stage,
    this.time,
    this.knobs = const {},
    this.timing = Timing.none,
    this.playthrough,
    this.title,
    this.onSettled,
    this.errorBuilder,
    super.key,
  }) : assert(stage == null || stage >= 0, "stage must not be negative"),
       assert(time == null || stage != null, "a time needs the stage it is in"),
       assert(
         playthrough == null || knobs.length == 0,
         "a playthrough plays with its own knobs",
       ),
       assert(
         playthrough == null || timing == Timing.none,
         "a playthrough plays with its own timing",
       );

  /// The deck the slide is part of.
  final List<Slide> slides;

  /// The place of the slide to show in [slides], counting from 0.
  final int index;

  /// The stage to show, counting from 0, or `null` for the last stage.
  final int? stage;

  /// How long after next was pressed for [stage] to show it, or `null` to
  /// show [stage] once it has animated to its end.
  final Duration? time;

  /// The values of the deck's [Knob]s, by name, in place of their
  /// fallbacks.
  final Map<String, Object?> knobs;

  /// The times of the deck's stages, beats and marks, by key, in place of
  /// the times of their code.
  final Timing timing;

  /// The play of [slides] to start from, such as the one of a presentation
  /// that shows the deck. Without it the slide starts from the play every
  /// view of these slides with [knobs] and [timing] shares
  /// ([Playthrough.shared]).
  final Playthrough? playthrough;

  /// The name of the deck, shown in the footer of its slides.
  final String? title;

  /// Called each time the slide has been played to its stage, with the
  /// number of stages of the slide, once the frame that shows it at that
  /// stage has been laid out and painted.
  final ValueChanged<int>? onSettled;

  /// Builds what to show instead of the slide when building it throws an
  /// [Exception]. Without it the exception is reported like any other build
  /// error.
  final Widget Function(BuildContext context, Exception error)? errorBuilder;

  @override
  State<SlideAtStage> createState() => _SlideAtStageState();
}

class _SlideAtStageState extends State<SlideAtStage> {
  late Playthrough _playthrough = _createPlaythrough();
  late Signals _signals = Signals(
    knobs: _playthrough.knobs,
    timing: _playthrough.timing,
  );
  late Presentor _presentor = _createPresentor();

  Playthrough _createPlaythrough() =>
      widget.playthrough ??
      Playthrough.shared(
        widget.slides,
        knobs: widget.knobs,
        timing: widget.timing,
      );

  Presentor _createPresentor() => Presentor(
    signals: _signals,
    slides: _playthrough.slides,
    playthrough: _playthrough,
    start: PresentationPosition(widget.index),
  );

  @override
  void initState() {
    super.initState();
    _settle();
  }

  @override
  void didUpdateWidget(SlideAtStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final sameDeck =
        oldWidget.playthrough == widget.playthrough &&
        listEquals(oldWidget.slides, widget.slides) &&
        mapEquals(oldWidget.knobs, widget.knobs) &&
        oldWidget.timing == widget.timing;
    if (sameDeck &&
        oldWidget.index == widget.index &&
        oldWidget.stage == widget.stage &&
        oldWidget.time == widget.time) {
      return;
    }
    if (!sameDeck) {
      _presentor.dispose();
      _playthrough = _createPlaythrough();
      _signals = Signals(
        knobs: _playthrough.knobs,
        timing: _playthrough.timing,
      );
      _presentor = _createPresentor();
    }
    _settle();
  }

  @override
  void dispose() {
    _presentor.dispose();
    super.dispose();
  }

  @override
  void reassemble() {
    super.reassemble();
    // The slides may have changed in place, so the plays of their decks
    // are played again.
    Playthrough.forgetSharedInReload();
    if (widget.playthrough != null) return;
    _presentor.dispose();
    _playthrough = _createPlaythrough();
    _signals = Signals(knobs: _playthrough.knobs, timing: _playthrough.timing);
    _presentor = _createPresentor();
    _settle();
  }

  /// Plays the deck to the stage before the slide is built, as a jump does:
  /// the world at a position is signals only, so the first frame already
  /// shows the slide at its stage.
  void _settle() {
    final stageCount = _playthrough.stageCount(widget.index);
    _presentor.jumpTo(
      PresentationPosition(widget.index, widget.stage ?? stageCount - 1),
      time: widget.time,
    );
    _signals.tick();
    final onSettled = widget.onSettled;
    if (onSettled == null) return;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (mounted) onSettled(stageCount);
      })
      ..scheduleFrame();
  }

  @override
  Widget build(BuildContext context) {
    return PresentationData(
      presentor: _presentor,
      signals: _signals,
      child: DeckWorld(title: widget.title, errorBuilder: widget.errorBuilder),
    );
  }
}
