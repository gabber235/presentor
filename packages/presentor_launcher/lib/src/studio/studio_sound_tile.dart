import "dart:math";

import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/studio/studio_time.dart";

const _raised = Color(0xFF2A2E38);
const _soft = Color(0xFFA3ABBC);
const _iris = StudioColors.accent;
const _ink = Color(0xFF191C23);
const _hover = Color(0xFF22252E);

/// Whether a [SoundTile] is silent, waits for its audio or sounds.
enum SoundPlayback {
  /// Nothing plays.
  silent,

  /// It was asked to play and its audio is not there yet.
  loading,

  /// It sounds.
  sounding,
}

/// One sound in the studio's audio browser: a play button, its [title] over
/// what else is worth knowing ([detail]), its [length], and [trailing], such
/// as a button that saves it. Its height stays the same while it plays and
/// while it is chosen, so that the rows below it stay under the mouse.
///
/// With [insert] a button to place the sound takes the spot of its length
/// while the mouse is over the row.
class SoundTile extends StatefulWidget {
  /// Creates the row of a sound.
  const SoundTile({
    required this.title,
    required this.length,
    required this.playback,
    required this.playKey,
    required this.onPlay,
    required this.onTap,
    this.detail,
    this.selected = false,
    this.focused = false,
    this.lengthColor = const Color(0xFFC9CFDB),
    this.cursor = SystemMouseCursors.click,
    this.trailing,
    this.wave,
    this.insert,
    super.key,
  });

  /// The name of the sound.
  final String title;

  /// How long it lasts, written out.
  final String length;

  /// The color of [length], such as that of a marked part.
  final Color lengthColor;

  /// What the second line says, such as who made it.
  final String? detail;

  /// Whether it plays.
  final SoundPlayback playback;

  /// The key of the play button, or null for a row without one.
  final Key? playKey;

  /// Plays or stops it, or null while it cannot be heard.
  final VoidCallback? onPlay;

  /// What a press of the row does.
  final VoidCallback? onTap;

  /// Whether it is the chosen row.
  final bool selected;

  /// Whether the keys act on the chosen row.
  final bool focused;

  /// The mouse cursor over the row.
  final MouseCursor cursor;

  /// What stands at the end of the row.
  final Widget? trailing;

  /// What the second line shows beside [detail], such as the waveform while
  /// it plays.
  final Widget? wave;

  /// The button that places the sound, or null while it cannot be placed.
  final SoundInsert? insert;

  @override
  State<SoundTile> createState() => _SoundTileState();

  Widget? get _second => switch ((_detail, wave)) {
    (null, final wave) => wave,
    (final detail, null) => detail,
    (final detail?, final wave?) => Row(
      children: [
        Expanded(child: detail),
        const SizedBox(width: 8),
        SizedBox(width: 64, child: wave),
      ],
    ),
  };

  Widget? get _detail => switch (detail) {
    null => null,
    final detail => Text(
      detail,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: 12.0.chrome(weight: 450, color: _soft),
    ),
  };
}

class _SoundTileState extends State<SoundTile> {
  bool _hovered = false;

  Widget _length() {
    final insert = _hovered ? widget.insert : null;
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: SoundInsert.size),
      child: Stack(
        alignment: Alignment.centerRight,
        children: [
          Opacity(
            opacity: insert == null ? 1 : 0,
            child: Text(
              widget.length,
              style: 12.0.chrome(weight: 450, color: widget.lengthColor),
            ),
          ),
          ?insert,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: _tile(),
  );

  Widget _tile() {
    final SoundTile(
      :title,
      :playback,
      :playKey,
      :onPlay,
      :onTap,
      :selected,
      :focused,
      :cursor,
      :trailing,
    ) = widget;
    final radius = BorderRadius.circular(10);
    final active = selected || playback != SoundPlayback.silent;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Material(
        color: active ? const Color(0xFF2B2A3C) : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: selected && focused
              ? const BorderSide(color: _iris)
              : BorderSide.none,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              borderRadius: radius,
              canRequestFocus: false,
              hoverColor: active ? Colors.transparent : _hover,
              mouseCursor: cursor,
              onTap: onTap,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                child: Row(
                  children: [
                    if (playKey case final key?) ...[
                      SoundPlayButton(
                        key: key,
                        title: title,
                        playback: playback,
                        selected: selected,
                        onTap: onPlay,
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SoundTitle(title),
                          if (widget._second case final second?) ...[
                            const SizedBox(height: 2),
                            SizedBox(height: 16, child: second),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    _length(),
                    if (trailing case final trailing?) ...[
                      const SizedBox(width: 6),
                      trailing,
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The button of a [SoundTile] that places or takes its sound.
class SoundInsert extends StatelessWidget {
  /// Creates the button, which says what it does in [message].
  const SoundInsert({
    required this.message,
    required this.onTap,
    this.icon = Icons.add_rounded,
    super.key,
  });

  /// How wide and high it is.
  static const size = 28.0;

  /// What it does.
  final String message;

  /// Places or takes the sound.
  final VoidCallback onTap;

  /// What it shows.
  final IconData icon;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: message,
    child: Material(
      color: _iris,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        canRequestFocus: false,
        onTap: onTap,
        child: SizedBox.square(
          dimension: size,
          child: Icon(icon, size: 19, color: _ink),
        ),
      ),
    ),
  );
}

/// The name of a sound on one line. Where it does not fit, the number at its
/// end stays, which is what tells the variants of a sound apart.
class SoundTitle extends StatelessWidget {
  /// Writes [title].
  const SoundTitle(this.title, {super.key});

  /// The name.
  final String title;

  static final _numbered = RegExp(r"^(.+?)( \d+)$");

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(
      context,
    ).style.merge(13.0.chrome(weight: 560));
    Widget text(String words) => Text(
      words,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    final parts = _numbered.firstMatch(title);
    if (parts == null) return text(title);
    return LayoutBuilder(
      builder: (context, size) {
        final whole = TextPainter(
          text: TextSpan(text: title, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        final fits = whole.width <= size.maxWidth;
        whole.dispose();
        if (fits) return text(title);
        return Semantics(
          label: title,
          excludeSemantics: true,
          child: Row(
            children: [
              Flexible(child: text(parts[1]!)),
              Text(parts[2]!, style: style),
            ],
          ),
        );
      },
    );
  }
}

/// The dock below the list for the sound at hand: a play button beside its
/// [title] and [detail], [actions], and [child], its waveform and what it can
/// be cut with, which [onFold] folds away.
class SoundDock extends StatelessWidget {
  /// Creates the dock of the sound called [title].
  const SoundDock({
    required this.title,
    required this.detail,
    required this.playback,
    required this.onPlay,
    required this.folded,
    required this.onFold,
    required this.child,
    this.marked = false,
    this.actions = const [],
    super.key,
  });

  /// The name of the sound.
  final String title;

  /// What stands under the name, such as its length.
  final String detail;

  /// Whether [detail] speaks of a marked part.
  final bool marked;

  /// Whether the sound plays.
  final SoundPlayback playback;

  /// Plays or stops it, or null while it cannot be heard.
  final VoidCallback? onPlay;

  /// What else can be done with it.
  final List<Widget> actions;

  /// Whether [child] is folded away.
  final bool folded;

  /// Folds [child] away or shows it again.
  final VoidCallback onFold;

  /// What shows while it is open.
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xFF14161D),
    borderRadius: BorderRadius.circular(8),
    child: Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SoundPlayButton(
                key: const ValueKey("browser:editor:play"),
                title: title,
                playback: playback,
                selected: true,
                onTap: onPlay,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SoundTitle(title),
                    const SizedBox(height: 1),
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: 12.0.chrome(
                        weight: 450,
                        color: marked ? _iris : _soft,
                      ),
                    ),
                  ],
                ),
              ),
              ...actions,
              Semantics(
                button: true,
                expanded: !folded,
                label: "Waveform",
                child: InkWell(
                  key: const ValueKey("browser:editor:fold"),
                  borderRadius: BorderRadius.circular(6),
                  canRequestFocus: false,
                  onTap: onFold,
                  child: Padding(
                    padding: const EdgeInsets.all(5),
                    child: Icon(
                      folded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 18,
                      color: _soft,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (!folded) ...[const SizedBox(height: 8), child],
        ],
      ),
    ),
  );
}

/// The round button that plays or stops the sound called [title].
class SoundPlayButton extends StatelessWidget {
  /// Creates the button; it does nothing without [onTap].
  const SoundPlayButton({
    required this.title,
    required this.playback,
    required this.selected,
    required this.onTap,
    this.size = 28,
    super.key,
  });

  /// The name of the sound.
  final String title;

  /// Whether it plays.
  final SoundPlayback playback;

  /// Whether it stands on a highlight.
  final bool selected;

  /// Plays or stops the sound.
  final VoidCallback? onTap;

  /// How wide and high it is.
  final double size;

  @override
  Widget build(BuildContext context) {
    final on = playback != SoundPlayback.silent;
    return Semantics(
      button: true,
      label: on ? "Stop $title" : "Play $title",
      child: Material(
        color: on
            ? _iris
            : selected
            ? const Color(0xFF423F5C)
            : _raised,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          canRequestFocus: false,
          onTap: onTap,
          child: SizedBox.square(
            dimension: size,
            child: switch (playback) {
              SoundPlayback.silent => const Icon(
                Icons.play_arrow_rounded,
                size: 19,
                color: ChromeColors.text,
              ),
              SoundPlayback.loading => const Padding(
                padding: EdgeInsets.all(9),
                child: CircularProgressIndicator(strokeWidth: 2, color: _ink),
              ),
              SoundPlayback.sounding => const Icon(
                Icons.stop_rounded,
                size: 18,
                color: _ink,
              ),
            },
          ),
        ),
      ),
    );
  }
}

/// The waveform of a sound that is heard, filled as it plays: [peaks] in
/// bars, or a quiet line of dots until they are read. It fills from [from] to
/// [until] of its width over [plays], once [sounding], and starts again when
/// [turn] changes.
class PlayingWave extends StatelessWidget {
  /// Draws [peaks] as they are heard.
  const PlayingWave({
    required this.peaks,
    required this.sounding,
    required this.plays,
    required this.from,
    required this.until,
    required this.turn,
    this.height = 16,
    super.key,
  });

  /// How loud each part is, from 0 to 1, or null before that is known.
  final List<double>? peaks;

  /// Whether the sound started.
  final bool sounding;

  /// How long of it plays.
  final Duration plays;

  /// The fraction of it at which it starts.
  final double from;

  /// The fraction of it at which it ends.
  final double until;

  /// Tells one start of it from the next.
  final int turn;

  /// How high it is.
  final double height;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    key: ValueKey((turn, sounding)),
    tween: Tween(begin: from, end: sounding ? until : from),
    duration: sounding ? plays : Duration.zero,
    builder: (context, at, _) => CustomPaint(
      size: Size(double.infinity, height),
      painter: _PlayingWavePainter(peaks ?? const [], at),
    ),
  );
}

class _PlayingWavePainter extends CustomPainter {
  const _PlayingWavePainter(this.peaks, this.at);

  final List<double> peaks;
  final double at;

  static const _step = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    final count = (size.width / _step).floor();
    for (var bar = 0; bar < count; bar++) {
      final peak = peaks.isEmpty
          ? 0.0
          : peaks[bar * peaks.length ~/ count].clamp(0.0, 1.0);
      final height = 2 + peak * (size.height - 2);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(bar * _step + 1.25, size.height / 2),
            width: 2.5,
            height: height,
          ),
          const Radius.circular(1.25),
        ),
        Paint()..color = bar < at * count ? _iris : const Color(0xFF5B5779),
      );
    }
  }

  @override
  bool shouldRepaint(_PlayingWavePainter old) =>
      old.at != at || old.peaks != peaks;
}

/// The seconds of a sound of [length] below its waveform, a mark at each
/// round step.
class SoundRuler extends StatelessWidget {
  /// Draws the ruler of a sound that lasts [length].
  const SoundRuler(this.length, {super.key});

  /// How long the sound is.
  final Duration length;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 15,
    width: double.infinity,
    child: CustomPaint(painter: _RulerPainter(max(1, length.inMilliseconds))),
  );
}

class _RulerPainter extends CustomPainter {
  const _RulerPainter(this.length);

  /// How long the source is, in milliseconds.
  final int length;

  static const _steps = [
    50, 100, 200, 500, 1000, 2000, 5000, 10000, 15000, 30000, 60000, //
    120000, 300000, 600000,
  ];

  static String _label(int ms) => switch (ms) {
    0 => "0s",
    >= 60000 => ms.ms.browserLabel,
    _ =>
      "${(ms / 1000).toStringAsFixed(2).replaceFirst(RegExp(r"\.?0+$"), "")}s",
  };

  @override
  void paint(Canvas canvas, Size size) {
    final step = _steps.firstWhere(
      (step) => step * size.width / length >= 44,
      orElse: () => length,
    );
    final line = Paint()..color = const Color(0xFF4A4F5D);
    for (var at = 0; at <= length; at += step) {
      final x = at * size.width / length;
      canvas.drawRect(Rect.fromLTWH(x.clamp(0, size.width - 1), 2, 1, 3), line);
      final label = TextPainter(
        text: TextSpan(
          text: _label(at),
          style: 10.0.chrome(weight: 450, color: const Color(0xFF8B93A5)),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final left = at == 0 ? 0.0 : x - label.width / 2;
      if (left + label.width <= size.width) {
        label.paint(canvas, Offset(left, 5));
      }
      label.dispose();
    }
  }

  @override
  bool shouldRepaint(_RulerPainter old) => old.length != length;
}
