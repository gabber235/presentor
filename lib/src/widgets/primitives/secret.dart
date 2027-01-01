import "dart:math" as math;
import "dart:ui" as ui;

import "package:flutter/rendering.dart";
import "package:flutter/scheduler.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/widgets/primitives/stand_in.dart";

/// Whether the secrets ([Secret]) below [child] show their stand-in.
///
/// A [Presentation] of a deck with [Deck.secrets] puts one above its slides
/// that follows its [SecretSwitch], hidden every time the app starts. A
/// deck without secrets puts one that shows them. Without any mode above
/// it, such as in a still or a golden test, a secret is hidden.
class SecretMode extends InheritedWidget {
  /// Hides or shows the secrets below [child], with the [control] the
  /// presenter flips them with, if any.
  const SecretMode({
    required this.hidden,
    required super.child,
    this.control,
    super.key,
  });

  /// Whether the secrets below show their stand-in.
  final bool hidden;

  /// The switch the presenter hides and reveals the secrets with, held by
  /// the [Presentation] of a deck with [Deck.secrets]; `null` elsewhere.
  final SecretSwitch? control;

  /// Whether secrets at [context] are hidden; `true` without a [SecretMode]
  /// above it. The caller rebuilds when it changes, so a slide can show a
  /// text of its own in place of an answer:
  ///
  /// ```dart
  /// Text(SecretMode.hiddenOf(context) ? "The answer" : "Paris")
  /// ```
  static bool hiddenOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SecretMode>()?.hidden ?? true;

  /// The [control] of the closest mode around [context], without depending
  /// on it, or `null` when the secrets there cannot be flipped.
  static SecretSwitch? switchOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SecretMode>()?.control;

  @override
  bool updateShouldNotify(SecretMode oldWidget) =>
      hidden != oldWidget.hidden || control != oldWidget.control;
}

/// Whether the secrets of a running deck are hidden: `true` from the start,
/// so a presenter who must not see them yet can run the deck to feel its
/// flow. The presenter reveals them with Shift + H, pressed twice.
class SecretSwitch extends ValueNotifier<bool> {
  /// Creates a switch with the secrets hidden.
  SecretSwitch() : super(true);

  /// Whether the secrets are hidden.
  bool get hidden => value;

  /// Shows every secret.
  void reveal() => value = false;

  /// Hides every secret again.
  void hide() => value = true;
}

/// How a [Secret] looks while it is hidden.
enum SecretLook {
  /// A neutral block the size of the content, for anything drawn.
  block,

  /// Neutral words in the place of the real ones, for text such as an
  /// answer, so the slide can be judged as the audience will see it.
  words,

  /// The content blurred so heavily that only its colours and shape are
  /// left, for pictures, faces and videos.
  blur,
}

/// Content the presenter must not see yet, such as a photo or the answer to
/// a question: while secrets are hidden ([SecretMode]), a stand-in takes its
/// place. Text gets neutral words, anything else a block or a blur with a
/// small lock mark.
///
/// The stand-in keeps the size of [child], so the slide keeps its layout,
/// and [child] stays built underneath, so a video plays on and the content
/// shows at once when the secrets are revealed.
///
/// ```dart
/// Secret.text("Paris", style: theme.display)
/// Secret.image(AssetImage("photos/team.jpg"))
/// ```
///
/// An answer that comes up later leaves nothing on the slide before that
/// when its cover follows the same signal ([shown]):
///
/// ```dart
/// Secret.text("Paris", shown: ref.watch(answer))
/// Secret(
///   shown: ref.watch(answer),
///   child: Badge(shown: ref.watch(answer)),
/// )
/// ```
class Secret extends StatelessWidget {
  /// Hides [child] behind a neutral block.
  const Secret({required this.child, this.shown = 1, super.key})
    : look = SecretLook.block;

  /// Hides [child] behind a heavy blur of itself, as for a picture.
  const Secret.blurred({required this.child, this.shown = 1, super.key})
    : look = SecretLook.blur;

  /// Shows [text] as a [Text], in neutral words of the same number and size
  /// while hidden ([StandInText.standIn]). It fades in and out as [shown]
  /// says.
  Secret.text(
    String text, {
    TextStyle? style,
    TextAlign? textAlign,
    this.shown = 1,
    super.key,
  }) : look = SecretLook.words,
       child = Text(text, style: style, textAlign: textAlign);

  /// Shows [image] as an [Image] of [width] by [height] with [fit], blurred
  /// while hidden.
  Secret.image(
    ImageProvider image, {
    double? width,
    double? height,
    BoxFit fit = BoxFit.cover,
    Alignment alignment = Alignment.center,
    this.shown = 1,
    super.key,
  }) : look = SecretLook.blur,
       child = Image(
         image: image,
         width: width,
         height: height,
         fit: fit,
         alignment: alignment,
         gaplessPlayback: true,
       );

  /// The content kept secret.
  final Widget child;

  /// How the content looks while hidden.
  final SecretLook look;

  /// How far the content is on the slide: 0 not there yet, 1 in place and 2
  /// gone again, as for a [RisingText]. The cover fades along with it.
  ///
  /// A [child] draws its own way in, so give it the same value. An [Opacity]
  /// around the whole secret needs no [shown].
  final double shown;

  static double _strength(double shown) =>
      (1 - (1 - shown).abs()).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final hidden = SecretMode.hiddenOf(context);
    final strength = _strength(shown);
    final content = switch (look) {
      SecretLook.block => Opacity(opacity: hidden ? 0 : 1, child: child),
      SecretLook.words => Opacity(
        opacity: strength,
        child: StandIn(enabled: hidden, child: child),
      ),
      SecretLook.blur => _Blur(enabled: hidden, child: child),
    };
    return Semantics(
      label: hidden && strength > 0 ? "Hidden" : null,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          IgnorePointer(
            ignoring: hidden,
            child: ExcludeSemantics(excluding: hidden, child: content),
          ),
          if (hidden && look != SecretLook.words)
            Positioned.fill(
              child: Opacity(
                opacity: strength,
                child: look == SecretLook.block
                    ? const _Block()
                    : const _LockBadge(),
              ),
            ),
        ],
      ),
    );
  }
}

/// Blurs its child by a share of its own size, so a small face and a large
/// photo both lose every detail.
///
/// The child is drawn into a tiny picture, blurred there and stretched back
/// over its place. The blur therefore never depends on where the picture is
/// on the screen: one that moves, turns or fades keeps exactly the same
/// colours in every frame.
class _Blur extends SingleChildRenderObjectWidget {
  const _Blur({required this.enabled, super.child});

  final bool enabled;

  @override
  _RenderBlur createRenderObject(BuildContext context) => _RenderBlur(enabled);

  @override
  void updateRenderObject(BuildContext context, _RenderBlur renderObject) {
    renderObject.enabled = enabled;
  }
}

class _RenderBlur extends RenderProxyBox implements RenderCover {
  _RenderBlur(this._enabled);

  @override
  bool get covers => _enabled;

  @override
  bool get standInFills => child != null && !size.isEmpty;

  @override
  ({RenderParagraph paragraph, String words})? get standInWords => null;

  static const _shortSide = 32.0;
  static const _sigma = _shortSide / 5;

  bool get enabled => _enabled;
  bool _enabled;
  set enabled(bool value) {
    if (value == _enabled) return;
    final wasBoundary = isRepaintBoundary;
    _enabled = value;
    if (isRepaintBoundary != wasBoundary) markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  @override
  bool get isRepaintBoundary => child != null && _enabled;

  int? _nextFrame;

  @override
  void detach() {
    _stopFollowing();
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    _stopFollowing();
    if (!_enabled) return super.paint(context, offset);
    if (child == null || size.isEmpty) return;
    final layer = OffsetLayer();
    _paintChildInto(layer);
    if (!layer.supportsRasterization()) {
      layer.dispose();
      context.canvas.drawRect(
        offset & size,
        Paint()..color = const Color(0xFF808080),
      );
      return;
    }
    final scale = _shortSide / size.shortestSide;
    final small = layer.toImageSync(Offset.zero & size, pixelRatio: scale);
    if (_showsVideo(layer)) _followVideo();
    layer.dispose();
    final blurred = _blur(small);
    small.dispose();
    context.canvas.drawImageRect(
      blurred,
      Offset.zero & Size(blurred.width * 1.0, blurred.height * 1.0),
      offset & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
    blurred.dispose();
  }

  void _paintChildInto(OffsetLayer layer) {
    final context = PaintingContext(layer, Offset.zero & size);
    super.paint(context, Offset.zero);
    // ignore: invalid_use_of_protected_member
    context.stopRecordingIfNeeded();
  }

  /// Blurs [picture], mirrored past its edges so they keep their colour.
  ui.Image _blur(ui.Image picture) {
    final area = Offset.zero & Size(picture.width * 1.0, picture.height * 1.0);
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawRect(
      area.inflate(_sigma * 4),
      Paint()
        ..shader = ui.ImageShader(
          picture,
          TileMode.mirror,
          TileMode.mirror,
          Matrix4.identity().storage,
          filterQuality: FilterQuality.low,
        )
        ..imageFilter = ui.ImageFilter.blur(sigmaX: _sigma, sigmaY: _sigma),
    );
    final recording = recorder.endRecording();
    final blurred = recording.toImageSync(picture.width, picture.height);
    recording.dispose();
    return blurred;
  }

  /// A video draws new frames without a repaint, so its blur is drawn again
  /// on every frame.
  void _followVideo() {
    _nextFrame = SchedulerBinding.instance.scheduleFrameCallback((_) {
      _nextFrame = null;
      if (attached) markNeedsPaint();
    });
  }

  void _stopFollowing() {
    final next = _nextFrame;
    if (next == null) return;
    SchedulerBinding.instance.cancelFrameCallbackWithId(next);
    _nextFrame = null;
  }

  static bool _showsVideo(ContainerLayer layer) {
    for (
      var child = layer.firstChild;
      child != null;
      child = child.nextSibling
    ) {
      if (child is TextureLayer) return true;
      if (child is ContainerLayer && _showsVideo(child)) return true;
    }
    return false;
  }
}

class _Block extends StatelessWidget {
  const _Block();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = math.min(constraints.maxWidth, constraints.maxHeight);
        return DecoratedBox(
          key: const ValueKey("secret_block"),
          decoration: BoxDecoration(
            color: colors.onSurface.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(math.min(side / 4, 12)),
          ),
          child: Center(
            child: _Lock(
              size: (side * 0.55).clamp(10, 40),
              color: colors.onSurface.withValues(alpha: 0.4),
            ),
          ),
        );
      },
    );
  }
}

class _LockBadge extends StatelessWidget {
  const _LockBadge();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = math.min(constraints.maxWidth, constraints.maxHeight);
        final badge = (side * 0.22).clamp(16.0, 64.0);
        return Center(
          child: Container(
            key: const ValueKey("secret_blur"),
            width: badge,
            height: badge,
            decoration: BoxDecoration(
              color: colors.surface.withValues(alpha: 0.85),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: _Lock(size: badge * 0.55, color: colors.onSurfaceVariant),
          ),
        );
      },
    );
  }
}

/// The lock mark of a hidden [Secret], drawn rather than taken from an icon
/// font, so it shows in stills too.
class _Lock extends StatelessWidget {
  const _Lock({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: Size.square(size), painter: _LockPainter(color));
  }
}

class _LockPainter extends CustomPainter {
  const _LockPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width;
    final height = size.height;
    final body = RRect.fromRectAndRadius(
      Rect.fromLTRB(width * 0.14, height * 0.44, width * 0.86, height * 0.96),
      Radius.circular(width * 0.12),
    );
    final arc = Rect.fromLTWH(
      width * 0.28,
      height * 0.08,
      width * 0.44,
      width * 0.44,
    );
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width * 0.12
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawPath(
        Path()
          ..moveTo(arc.left, height * 0.46)
          ..lineTo(arc.left, arc.center.dy)
          ..arcTo(arc, math.pi, math.pi, false)
          ..lineTo(arc.right, height * 0.46),
        stroke,
      )
      ..drawRRect(body, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_LockPainter oldDelegate) => color != oldDelegate.color;
}
