import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/style.dart";
import "package:starlink/sky/tile_planet.dart";
import "package:starlink/sky/title_controls.dart";
import "package:starlink/sky/title_planet.dart";

/// Seconds of sky time, which every moving part of the planet follows.
final skyTime = ClockSignal(debugLabel: "sky_time");

/// Scene 1: the paper's title over a slowly turning tile planet.
class TitleSlide extends Slide {
  const TitleSlide();

  @override
  String get id => "TitleSlide";

  @override
  String get label => "Title";

  /// Its loops play on between clicks while the presenter talks.
  @override
  bool get movesWhileWaiting => true;

  @override
  bool get hasFooter => false;

  @override
  List<StudioControl> get controls => titleControls;

  @override
  Iterable<Script> script(AnimationRef ref) sync* {
    yield ref.stage("title", (ref) sync* {
      ref.plan(const Duration(seconds: 12));
      ref.say("Today's paper is Dissecting the Starlink.");
      ref.set(skyTime.speed, ref.read(skySpeed));
    });
  }

  @override
  Widget build(BuildContext context) => const _Title();
}

class _Title extends ConsumerWidget {
  const _Title();

  @override
  Widget build(BuildContext context, WidgetRef ref) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = constraints.maxWidth / skyCanvas.width;
      final place = ref.watch(titlePlace) * scale;
      return Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: TitlePlanetPainter(
                time: ref.watch(skyTime) + ref.watch(skyStart),
                look: SkyLook.of(context),
                sun: titleSun(ref),
              ),
            ),
          ),
          Positioned(
            left: place.dx,
            top: place.dy,
            width: (textRight - 134) * scale,
            child: const TitleWords(),
          ),
        ],
      );
    },
  );
}

/// The title's words, which scene 2 also shows as they lift away.
class TitleWords extends ConsumerWidget {
  const TitleWords({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slide = context.slide;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "SIGCOMM '26 · PAPER TALK",
          style: slide.label.copyWith(
            color: slide.shape(0),
            letterSpacing: 1.6,
            fontWeight: FontWeight.w700,
          ),
        ),
        SizedBox(height: slide.spacing.md),
        Text(ref.watch(titleText), style: slide.display.copyWith(height: 1.02)),
        SizedBox(height: slide.spacing.md),
        Text(
          "Queuing and flow dynamics in the Starlink network",
          style: slide.subtitle.copyWith(color: slide.muted),
        ),
        SizedBox(height: slide.spacing.lg),
        Text(authorsLine(ref.watch(titleAuthors)), style: slide.body),
        if (ref.watch(titleCredit)) ...[
          SizedBox(height: slide.spacing.xl),
          Text(
            "Made with Presentor",
            style: slide.code.copyWith(color: slide.muted),
          ),
        ],
      ],
    );
  }
}
