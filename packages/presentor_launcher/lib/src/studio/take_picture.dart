import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/takes.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";
import "package:presentor_launcher/src/studio/take_controller.dart";

/// What the audience saw at a moment of the open take of [takes], with the
/// edits: the picture Studio and its film agree on.
///
/// The slides of this app draw it while they are the recorded ones. Once the
/// talk changed, the archived code draws it ([StudioTakes.preview]) and until
/// it did this says so; the changed slides never stand in for it. Secrets
/// stay locked either way, as in the film.
class TakePicture extends StatelessWidget {
  /// Shows [takes] at [at], or at its playhead without one, with [draft] in
  /// place of its edits when given.
  const TakePicture({
    required this.takes,
    this.at,
    this.draft,
    this.brightness,
    super.key,
  });

  /// The takes, one of which is open.
  final StudioTakes takes;

  /// The moment to show, or null for the playhead.
  final Duration? at;

  Duration get _at => at ?? takes.playhead;

  /// Edits being tried that are not saved. Archived code draws only what is
  /// saved, so this then shows the take without them and says that.
  final ResolvedTake? draft;

  /// The theme, or null for the one around it.
  final Brightness? brightness;

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
    size: takes.deck.canvasSize,
    child: takes.requiresPinnedPreview ? _pinned(context) : _live(context),
  );

  Widget _live(BuildContext context) {
    final shown = takes.shownAt(_at);
    if (shown == null) {
      return const _Note("The talk does not have this stage any more");
    }
    final slide = SecretMode(
      hidden: true,
      child: TakeSlide(
        deck: takes.deck.copyWith(secrets: true),
        slide: shown.position.slide,
        stage: shown.position.stage,
        time: shown.time,
        playthrough: takes.play,
        resolved: draft ?? takes.resolved,
        at: _at,
        slice: StudioController.pictureSlice,
      ),
    );
    if (brightness case final brightness?) {
      return Theme(data: takes.deck.themeFor(brightness), child: slide);
    }
    return slide;
  }

  Widget _pinned(BuildContext context) {
    final preview = takes.preview;
    if (preview == null) {
      return const _Note(
        "The talk changed since this performance, and its recorded version "
        "cannot be drawn here",
      );
    }
    if (brightness case final wanted? when wanted != preview.brightness) {
      return _Note("The film draws the recorded slides in ${wanted.name}");
    }
    final picture = preview.pictureAt(_at);
    if (picture == null) {
      return _Note(
        preview.problem ?? preview.status ?? "Waiting for the recorded slides",
        onRetry: preview.canRetry ? preview.retry : null,
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        Image(
          key: const ValueKey("take_pinned_picture"),
          image: picture,
          fit: BoxFit.fill,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => const _Note("This picture cannot be read"),
        ),
        if (draft != null && !identical(draft, takes.resolved))
          const Align(
            alignment: Alignment.bottomCenter,
            child: _Note("Shown without this change until you apply it"),
          ),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text, {this.onRetry});

  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final size = (box.hasBoundedWidth ? box.maxWidth : 1000.0) / 40;
      return Center(
        heightFactor: 1,
        child: Container(
          color: const Color(0xE615181F),
          padding: EdgeInsets.all(size),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                text,
                textAlign: TextAlign.center,
                style: size.chrome(color: ChromeColors.text),
              ),
              if (onRetry case final retry?)
                TextButton(
                  key: const ValueKey("take_preview_retry"),
                  onPressed: retry,
                  child: Text("Try again", style: size.chrome(weight: 600)),
                ),
            ],
          ),
        ),
      );
    },
  );
}
