import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/presentation/take_signals.dart";
import "package:presentor_timing/takes.dart";

/// Supplies frames from bundled video assets while a take is filmed.
/// A regular still or a live presentation needs no decoder.
class TakeVideoFrames extends InheritedWidget {
  /// Samples video for one picture of the film.
  const TakeVideoFrames({
    required this.at,
    required this.frame,
    required super.child,
    this.includeSecrets = false,
    super.key,
  });

  /// Time of this picture on the edited film clock.
  final Duration at;

  /// Reads a bundled asset at a position on the clip's own clock.
  final ImageProvider Function(String asset, Duration position) frame;

  /// Whether this output explicitly includes protected pictures.
  final bool includeSecrets;

  @override
  bool updateShouldNotify(TakeVideoFrames oldWidget) =>
      at != oldWidget.at ||
      frame != oldWidget.frame ||
      includeSecrets != oldWidget.includeSecrets;
}

/// A slide sampled from an edited performance, with isolated recorded state.
class TakeSlide extends StatelessWidget {
  /// Shows the slide at index [slide].
  const TakeSlide({
    required this.deck,
    required this.slide,
    required this.stage,
    required this.time,
    required this.playthrough,
    required this.resolved,
    required this.at,
    this.slice,
    super.key,
  });

  /// The deck.
  final Deck deck;

  /// The index of the slide, from 0.
  final int slide;

  /// The stage, from 0.
  final int stage;

  /// How far into the stage.
  final Duration time;

  /// The play of the deck with the times of the take.
  final Playthrough playthrough;

  /// The edited recording.
  final ResolvedTake resolved;

  /// Time on the edited output clock.
  final Duration at;

  /// See [SlideAtStage.slice].
  final Duration? slice;

  @override
  Widget build(BuildContext context) => TakeReplayScope(
    resolved: resolved,
    at: at,
    child: IgnorePointer(child: Builder(builder: _build)),
  );

  Widget _build(BuildContext context) {
    Widget picture = Builder(
      builder: (context) => SlideAtStage(
        slides: deck.slides,
        index: slide,
        stage: stage,
        time: time,
        playthrough: playthrough,
        title: deck.title,
        slice: slice,
        state: {
          ...TakeSignals.stateOf(context),
          ...PresentationContributions.stateOf(context),
        },
      ),
    );
    for (final extension in deck.extensions.reversed) {
      final child = picture;
      picture = Builder(
        builder: (context) =>
            extension.preview(context, deck: deck, child: child),
      );
    }
    final builder = deck.builder;
    final shown = builder == null
        ? picture
        : Builder(builder: (context) => builder(context, picture));
    return SizedBox.fromSize(
      size: deck.canvasSize,
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(size: deck.canvasSize),
        child: Theme(
          data: deck.themeFor(Theme.of(context).brightness),
          child: PresentorCreditScope(
            enabled: deck.credit,
            child: LiveMode(
              enabled: false,
              child: deck.secrets
                  ? shown
                  : SecretMode(hidden: false, child: shown),
            ),
          ),
        ),
      ),
    );
  }
}
