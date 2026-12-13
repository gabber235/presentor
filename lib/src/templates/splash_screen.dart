import "dart:math" as math;

import "package:clock/clock.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// The opening slide of a deck: a colored panel with a big [title], the
/// [subtitle], today's date and the [authors], next to a [TileWall] with an
/// optional [artwork] in its round window.
class SplashScreenSlide extends Slide {
  /// Creates the opening slide of a deck called [title].
  const SplashScreenSlide({
    required this.id,
    required this.title,
    required this.subtitle,
    this.authors = const [],
    this.artwork,
  });

  @override
  final String id;

  /// The name of the talk.
  final String title;

  /// The line below the title.
  final String subtitle;

  /// The names shown under the date, if any.
  final List<String> authors;

  @override
  String get label => title;

  /// A widget shown in the window of the tile wall, or nothing when `null`.
  final Widget? artwork;

  @override
  bool get hasFooter => false;

  @override
  Iterable<Performer> animation(AnimationRef ref) =>
      ref.stage("splash", (ref) => const []);

  @override
  Widget build(BuildContext context) {
    return SplashScreen(
      title: title,
      subtitle: subtitle,
      authors: authors,
      artwork: artwork,
    );
  }
}

/// The layout of a [SplashScreenSlide].
class SplashScreen extends HookWidget {
  /// Creates the layout of an opening slide.
  const SplashScreen({
    required this.title,
    required this.subtitle,
    this.authors = const [],
    this.artwork,
    super.key,
  });

  /// The name of the talk.
  final String title;

  /// The line below the title.
  final String subtitle;

  /// The names shown under the date, if any.
  final List<String> authors;

  /// A widget shown in the window of the tile wall, or nothing when `null`.
  final Widget? artwork;

  @override
  Widget build(BuildContext context) {
    final date = useMemoized(() => clock.now().dayMonthYear);
    final tokens = context.slide;
    final spacing = tokens.spacing;
    const white = Colors.white;
    final soft = white.withValues(alpha: 0.85);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ColoredBox(
            color: tokens.shapes.first,
            child: Padding(
              padding: spacing.page.copyWith(right: spacing.xl),
              child: LayoutBuilder(
                builder: (context, constraints) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Spacer(flex: 3),
                    // Non breaking hyphens keep words such as "IP-Adressen"
                    // whole.
                    Text(
                      title.replaceAll("-", "\u2011"),
                      style: tokens.display
                          .copyWith(color: white)
                          .fittingWordsOf(title, constraints.maxWidth),
                    ),
                    SizedBox(height: spacing.lg),
                    Text(
                      subtitle,
                      style: tokens.subtitle.copyWith(color: soft),
                    ),
                    const Spacer(flex: 4),
                    Text(date, style: tokens.caption.copyWith(color: soft)),
                    if (authors.isNotEmpty)
                      Text(
                        authors.join(", "),
                        style: tokens.caption.copyWith(color: soft),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        FittedBox(child: TileWall(title, window: artwork)),
      ],
    );
  }
}

extension on TextStyle {
  /// This style, made smaller when needed so the widest word of [text]
  /// fits in [width] and no word breaks in the middle.
  TextStyle fittingWordsOf(String text, double width) {
    final fontSize = this.fontSize;
    if (fontSize == null || !width.isFinite) return this;
    var widest = 0.0;
    for (final word in text.split(RegExp(r"\s+"))) {
      final painter = TextPainter(
        text: TextSpan(text: word, style: this),
        textDirection: TextDirection.ltr,
      )..layout();
      widest = math.max(widest, painter.width);
      painter.dispose();
    }
    if (widest <= width) return this;
    // A little slack, since the paragraph rounds its width differently.
    return copyWith(fontSize: fontSize * width / widest * 0.98);
  }
}

extension on DateTime {
  /// The date as day/month/year, such as `05/01/2026`.
  String get dayMonthYear {
    String twoDigits(int value) => value.toString().padLeft(2, "0");
    return "${twoDigits(day)}/${twoDigits(month)}/$year";
  }
}
