import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_banner/banner_view.dart";
import "package:presentor_banner/timeline.dart";

/// The README banner: the brand mark and the name play a loop of tricks
/// between three themes, filmed with `presentor deck film`.
final presentorBannerDeck = Deck(
  title: "Presentor banner",
  group: "Examples",
  designSize: bannerSize,
  autoplay: const Autoplay(),
  plannedDuration: Duration(milliseconds: (Acts.loop * 1000).round()),
  slides: const [BannerSlide()],
);

/// The banner as one slide whose stages play its acts. Each stage moves
/// [bannerTime] along at the speed of the clock; the view draws whatever
/// that second of the loop shows, so the last frame leads into the first.
class BannerSlide extends Slide {
  const BannerSlide();

  @override
  String get label => "Banner";

  @override
  bool get hasFooter => false;

  /// The loop starts over on this same slide, so it is there at once.
  @override
  Turn turn(AnimationRef ref) => const Turn.cut();

  static const _says = [
    "The ball runs across the name.",
    "A wave changes the theme.",
    "The text steps aside and the mark breathes out.",
    "Another theme.",
    "The icon swallows the name and deals it back.",
    "Back to the first theme.",
  ];

  @override
  Iterable<Performer> animation(AnimationRef ref) sync* {
    var start = 0.0;
    for (final (index, end) in Acts.stageEnds.indexed) {
      final length = Duration(microseconds: ((end - start) * 1e6).round());
      ref
        ..plan(length)
        ..say(_says[index]);
      yield* ref(bannerTime(end, length, curve: Curves.linear));
      yield* ref.waitForInput();
      start = end;
    }
  }

  @override
  Widget build(BuildContext context) => const BannerView();
}
