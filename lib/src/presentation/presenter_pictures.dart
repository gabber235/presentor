part of "presenter_view.dart";

/// "Now" with what the audience sees: a dot in its color and, unless they
/// see the slide as presented, what they see instead.
class _NowLabel extends StatelessWidget {
  const _NowLabel({required this.audience, required this.style});

  final AudienceView audience;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        AnimatedContainer(
          duration: 200.ms,
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: audience._dot,
            shape: BoxShape.circle,
            border: Border.all(color: ChromeColors.muted, width: 0.5),
          ),
        ),
        const SizedBox(width: 8),
        Text("Now", style: style.copyWith(color: ChromeColors.text)),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            audience.label.replaceFirst("Audience", "audience"),
            style: style,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

/// The slide as the audience sees it ([PresenterLivePicture]) with a bar
/// that fills while the step animates, and the next step
/// ([PresenterNextPicture]) with how long the slide has been shown. Give it
/// a bounded size.
class PresenterNowAndNext extends StatelessWidget {
  /// Creates the two pictures.
  const PresenterNowAndNext({super.key});

  @override
  Widget build(BuildContext context) {
    final PresenterScene(
      :presentor,
      :audience,
      :canvasSize,
      :slide,
      :step,
      :next,
    ) = PresenterScene.of(
      context,
    );
    final aspectRatio = canvasSize.aspectRatio;
    final nextLabel = switch (next) {
      null => "End of the presentation",
      PresentationPosition(slide: final after) when after == slide =>
        "Next step",
      _ => "Next slide",
    };
    final label = 15.0.chrome(color: ChromeColors.muted, weight: 400);
    return LayoutBuilder(
      builder: (context, constraints) {
        final nowWidth = min(
          constraints.maxWidth,
          constraints.maxHeight * 0.5 * aspectRatio,
        );
        const labelHeight = 15 * 1.25 + 8;
        final nextHeight =
            constraints.maxHeight -
            2 * labelHeight -
            nowWidth / aspectRatio -
            18 -
            20;
        final nextWidth = max(
          0.0,
          min(nowWidth - 120, nextHeight * aspectRatio),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _NowLabel(audience: audience, style: label),
            const SizedBox(height: 8),
            SizedBox(width: nowWidth, child: const PresenterLivePicture()),
            const SizedBox(height: 10),
            SizedBox(
              width: nowWidth,
              child: _ReadyBar(presentor: presentor, step: step),
            ),
            const Spacer(),
            Text(nextLabel, style: label),
            const SizedBox(height: 8),
            SizedBox(
              width: nowWidth,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  SizedBox(
                    width: nextWidth,
                    child: const PresenterNextPicture(),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Align(
                      alignment: Alignment.bottomRight,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: _SlideTime(presentor: presentor),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SlideTime extends HookWidget {
  const _SlideTime({required this.presentor});

  final Presentor presentor;

  @override
  Widget build(BuildContext context) {
    final clock = presentor.talkClock;
    final seconds = useState(clock.slideTime.inSeconds);
    useTicker((_) => seconds.value = clock.slideTime.inSeconds);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          Duration(seconds: seconds.value).clockLabel,
          style: 28.0.chrome(weight: 600, height: 1),
        ),
        const SizedBox(height: 4),
        Text(
          "on this slide",
          style: 14.0.chrome(color: ChromeColors.muted, weight: 400),
        ),
      ],
    );
  }
}

/// Fills while the current step animates, and turns green once it waits for
/// the next press.
///
/// It is cut into one segment per note the step says while it animates, so
/// the presenter sees the moment each next note is due.
class _ReadyBar extends HookWidget {
  const _ReadyBar({required this.presentor, required this.step});

  final Presentor presentor;
  final ScriptStep step;

  @override
  Widget build(BuildContext context) {
    final duration = step.duration;
    double played() => presentor.hasEnded || duration <= Duration.zero
        ? 1
        : (presentor.stageTime.inMicroseconds / duration.inMicroseconds).clamp(
            0,
            1,
          );

    final progress = useState(played());
    useTicker((_) => progress.value = played());
    final cuts = {
      for (final note in step.notes)
        if (note.at > Duration.zero && note.at < duration)
          note.at.inMicroseconds / duration.inMicroseconds,
    }.toList()..sort();
    final ready = progress.value >= 1;
    return Semantics(
      label: ready ? "Step has played" : "Step is playing",
      excludeSemantics: true,
      child: SizedBox(
        height: 10,
        width: double.infinity,
        child: CustomPaint(
          painter: _ReadyBarPainter(progress: progress.value, cuts: cuts),
        ),
      ),
    );
  }
}

class _ReadyBarPainter extends CustomPainter {
  _ReadyBarPainter({required this.progress, required this.cuts});

  /// How far the step has played, from 0 to 1.
  final double progress;

  /// Where the notes said while the step animates fall, from 0 to 1.
  final List<double> cuts;

  static const _gap = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    final ready = progress >= 1;
    final fill = Paint()..color = ready ? _live : ChromeColors.accentLight;
    final track = Paint()..color = ChromeColors.line;
    final bounds = [0.0, ...cuts, 1.0];
    for (var index = 0; index < bounds.length - 1; index++) {
      final from = bounds[index] * size.width + (index == 0 ? 0 : _gap / 2);
      final to =
          bounds[index + 1] * size.width -
          (index == bounds.length - 2 ? 0 : _gap / 2);
      if (to <= from) continue;
      final radius = Radius.circular(size.height / 2);
      final segment = RRect.fromLTRBR(from, 0, to, size.height, radius);
      canvas.drawRRect(segment, track);
      final filled = (progress * size.width).clamp(from, to);
      if (filled <= from) continue;
      canvas
        ..save()
        ..clipRRect(segment)
        ..drawRect(Rect.fromLTRB(from, 0, filled, size.height), fill)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ReadyBarPainter oldDelegate) =>
      oldDelegate.progress != progress || !listEquals(oldDelegate.cuts, cuts);
}

/// The slides as the audience sees them right now, animations, drawings,
/// laser and blank screen included, scaled down to fit.
///
/// It takes input like the slides do: the slides themselves, the pen and the
/// laser, and a tap on a blank screen lifts it.
class PresenterLivePicture extends StatelessWidget {
  /// Creates the live picture.
  const PresenterLivePicture({super.key});

  @override
  Widget build(BuildContext context) {
    final PresenterScene(
      :presentor,
      :slide,
      :canvasSize,
      :title,
      :audience,
      :ink,
    ) = PresenterScene.of(
      context,
    );
    return AspectRatio(
      aspectRatio: canvasSize.aspectRatio,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: ChromeColors.line),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SlideMirror(
            child: DesignCanvas(
              designSize: canvasSize,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  PresentedSlides(presentor: presentor, title: title),
                  if (ink != null)
                    InkLayer(ink: ink, slide: slide, tool: audience.tool),
                  if (audience.blank case final color?)
                    GestureDetector(
                      onTap: () =>
                          Actions.maybeInvoke(context, const ShowSlides()),
                      child: ColoredBox(
                        key: const ValueKey("presenter_blank"),
                        color: color,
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

/// The step after this one as it looks once it has played, or a flag at the
/// end of the deck. It gives nothing away: see [SpoilerSafe].
class PresenterNextPicture extends StatelessWidget {
  /// Creates the picture.
  const PresenterNextPicture({super.key});

  @override
  Widget build(BuildContext context) {
    final PresenterScene(:presentor, :next, :canvasSize, :title) =
        PresenterScene.of(context);
    if (next == null) return _EndCard(canvasSize.aspectRatio);
    return AspectRatio(
      aspectRatio: canvasSize.aspectRatio,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: ChromeColors.line),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SlidePicture(
            key: ValueKey(next.slide),
            slides: presentor.slides,
            index: next.slide,
            stage: next.stage,
            canvasSize: canvasSize,
            title: title,
          ),
        ),
      ),
    );
  }
}

class _EndCard extends StatelessWidget {
  const _EndCard(this.aspectRatio);

  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: aspectRatio,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: ChromeColors.raised,
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Center(
          child: Icon(
            Icons.flag_rounded,
            size: 40,
            color: ChromeColors.muted,
            semanticLabel: "No more slides",
          ),
        ),
      ),
    );
  }
}
