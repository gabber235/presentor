import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/presentation/take_scores.dart";

/// A slide of [deck] as a take shows it: at [stage] and [time], with the
/// [scores] of that moment. Everything else is as [Deck.buildSlide] draws it,
/// with secrets hidden unless a [SecretMode] around it shows them.
class TakeSlide extends StatelessWidget {
  /// Shows the slide at index [slide].
  const TakeSlide({
    required this.deck,
    required this.slide,
    required this.stage,
    required this.time,
    required this.playthrough,
    required this.scores,
    this.celebrations = const [],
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

  /// The scores to show.
  final Scores scores;

  /// Celebrations sampled at the playhead, already corrected and retimed.
  final List<TakeCelebration> celebrations;

  /// See [SlideAtStage.slice].
  final Duration? slice;

  @override
  Widget build(BuildContext context) {
    final still = SlideAtStage(
      slides: deck.slides,
      index: slide,
      stage: stage,
      time: time,
      playthrough: playthrough,
      title: deck.title,
      slice: slice,
    );
    final picture = Stack(
      fit: StackFit.expand,
      children: [
        still,
        for (final (:celebration, :progress) in celebrations)
          IgnorePointer(
            key: ValueKey(celebration.award),
            child: Builder(
              builder: (context) {
                final animation = AlwaysStoppedAnimation(progress);
                return deck.celebration?.call(
                      context,
                      celebration,
                      animation,
                    ) ??
                    PlayerCelebration(
                      celebration: celebration,
                      progress: animation,
                    );
              },
            ),
          ),
      ],
    );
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
            child: ScoresScope(
              scores: scores,
              recordedProgress: {
                for (final item in celebrations)
                  ?item.celebration.award: item.progress,
              },
              child: LiveMode(
                enabled: false,
                child: deck.secrets
                    ? shown
                    : SecretMode(hidden: false, child: shown),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
