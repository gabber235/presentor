part of "presenter_view.dart";

/// Every slide of the deck in a row, the current one outlined, to jump to
/// with a click. The pictures give nothing away: see [SpoilerSafe].
class PresenterSlideStrip extends HookWidget {
  /// Creates the row, 96 high.
  const PresenterSlideStrip({super.key});

  static const _thumbWidth = 118.0;
  static const _extent = _thumbWidth + 10;

  @override
  Widget build(BuildContext context) {
    final PresenterScene(:presentor, slide: current, :canvasSize, :title) =
        PresenterScene.of(context);
    final slides = presentor.slides;
    final controller = useScrollController();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    useEffect(() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!controller.hasClients) return;
        final position = controller.position;
        final target =
            (current * _extent - (position.viewportDimension - _extent) / 2)
                .clamp(0.0, position.maxScrollExtent);
        if (reduceMotion) {
          controller.jumpTo(target);
          return;
        }
        controller.animateTo(
          target,
          duration: 300.ms,
          curve: Curves.easeOutCubic,
        );
      });
      return null;
    }, [current]);

    return SizedBox(
      height: 96,
      child: ListView.builder(
        controller: controller,
        scrollDirection: Axis.horizontal,
        itemExtent: _extent,
        itemCount: slides.length,
        itemBuilder: (context, index) {
          final slide = slides[index];
          final isCurrent = index == current;
          final label = ["${index + 1}", ?slide.label].join(" ");
          return Padding(
            padding: const EdgeInsets.only(right: 10, top: 3, left: 3),
            child: Semantics(
              button: true,
              selected: isCurrent,
              label: "Go to slide $label",
              child: GestureDetector(
                onTap: () => Actions.maybeInvoke(context, GoToSlide(index)),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Flexible(
                        child: AspectRatio(
                          aspectRatio: canvasSize.aspectRatio,
                          child: DecoratedBox(
                            position: DecorationPosition.foreground,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: isCurrent
                                    ? ChromeColors.accent
                                    : ChromeColors.line,
                                width: isCurrent ? 3 : 1,
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: SlidePicture(
                                slides: slides,
                                index: index,
                                canvasSize: canvasSize,
                                title: title,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      ExcludeSemantics(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: 12.0.chrome(
                            color: isCurrent
                                ? ChromeColors.text
                                : ChromeColors.muted,
                            weight: isCurrent ? 600 : 400,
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
