import "dart:async";
import "dart:io";
import "dart:isolate";
import "dart:typed_data";
import "dart:ui" as ui;

import "package:flutter/rendering.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// The break point being rendered: the slide, its stage at rest, both
/// counting from 0, and how many stages the slide has.
typedef HandoutProgress = ({int slide, int stage, int stageCount});

/// A saved handout: the PDF, the image of every page in order, and the
/// slides, counting from 0, that got a placeholder page.
typedef SavedHandout = ({File pdf, List<File> pages, List<int> placeholders});

/// Where handouts of a deck are saved and what they are called.
extension HandoutNames on Deck {
  /// The name of this deck's handout, such as "Starlink handout", safe as
  /// the name of a file or folder.
  String get handoutName =>
      "${title.replaceAll(RegExp(r'[/\\:*?"<>|]'), " ").trim()} handout";
}

/// Renders a handout of [deck] into [folder]: one page per break point,
/// every place the script waits for the presenter, as a PNG each and one
/// PDF named after the deck ([HandoutNames.handoutName]) with every page.
///
/// Each page is the slide at a stage at rest, drawn [brightness] at the
/// deck's canvas size times [pixelRatio], with live content ([LiveOnly])
/// replaced by its placeholder. The pages of the last slide carry a small
/// [PresentorCredit] at their bottom edge, unless that slide is a
/// [ClosingSlide], which shows it already, or the deck turns it off with
/// [Deck.credit]. A slide that hosts a native view, such as a
/// web view, cannot be drawn into an image, and neither can a slide that
/// fails to build or never gets ready ([ReadyWait]); each gets one page that
/// says so instead, listed in the
/// [SavedHandout].
///
/// The slide being rendered must be on screen to be drawn: [builder] places
/// it, for example next to the progress of the export. An export ends in
/// one of three ways: every page is saved and [onSaved] is called, something
/// fails (a script that cannot be played, a page that cannot be captured, a
/// file that cannot be written) and [onFailed] is called, or this widget is
/// removed, which cancels it.
///
/// The pages are made in a folder of their own inside [folder] and moved
/// into it once the whole handout is there, so an export that fails or is
/// cancelled leaves [folder] as it was. A handout that is saved replaces
/// the one before it: its PDF, its pages, and the pages the earlier one
/// had more (files named like a page, such as `slide_03_2.png`). No other
/// file in [folder] is touched.
///
/// This is the one way handouts are made: the launcher's export button and
/// `presentor build <talk> pdf` both show this widget.
class HandoutRenderer extends StatefulWidget {
  /// Creates a renderer of [deck] into [folder].
  const HandoutRenderer({
    required this.deck,
    required this.folder,
    required this.onSaved,
    required this.onFailed,
    this.brightness = Brightness.light,
    this.pixelRatio = 1,
    this.builder = pageOnly,
    super.key,
  }) : assert(pixelRatio > 0, "pixelRatio must be more than 0");

  /// The deck whose handout is rendered.
  final Deck deck;

  /// The folder the PDF and page images are written into.
  final Directory folder;

  /// The theme pages are drawn in; handouts are printed, so by default
  /// light.
  final Brightness brightness;

  /// The size of each page relative to the deck's canvas.
  final double pixelRatio;

  /// Places [page], the slide being rendered scaled to fit, at [progress].
  final Widget Function(
    BuildContext context,
    HandoutProgress progress,
    Widget page,
  )
  builder;

  /// Called with what was saved once the handout is written.
  final ValueChanged<SavedHandout> onSaved;

  /// Called with the error and where it was thrown when the handout could
  /// not be made.
  final void Function(Object error, StackTrace stack) onFailed;

  /// A [builder] that shows the page alone.
  static Widget pageOnly(
    BuildContext context,
    HandoutProgress progress,
    Widget page,
  ) => page;

  @override
  State<HandoutRenderer> createState() => _HandoutRendererState();
}

/// A captured page: its image, and whether it is a placeholder.
typedef _Captured = ({ui.Image image, bool placeholder});

class _HandoutRendererState extends State<HandoutRenderer> {
  HandoutProgress? _rendering;
  Completer<_Captured?>? _captured;
  var _cancelled = false;

  Deck get _deck => widget.deck;

  @override
  void initState() {
    super.initState();
    unawaited(_export());
  }

  @override
  void dispose() {
    _cancelled = true;
    _captured?.complete(null);
    _captured = null;
    super.dispose();
  }

  Future<void> _export() async {
    final SavedHandout? saved;
    try {
      saved = await _renderAll();
    } on Object catch (error, stack) {
      if (!mounted) return;
      setState(() => _rendering = null);
      widget.onFailed(error, stack);
      return;
    }
    if (!mounted || saved == null) return;
    setState(() => _rendering = null);
    widget.onSaved(saved);
  }

  /// Renders every break point into a folder of its own and moves the
  /// handout into the folder asked for once it is whole. Returns `null`
  /// when cancelled.
  Future<SavedHandout?> _renderAll() async {
    final folder = widget.folder;
    await folder.create(recursive: true);
    final work = await folder.createTemp(".handout_");
    try {
      final pages = <HandoutPage>[];
      final files = <File>[];
      final placeholders = <int>[];
      final play = Playthrough.shared(
        _deck.slides,
        overrides: _deck.playedOverrides,
      );
      for (var slide = 0; slide < _deck.slides.length; slide++) {
        final stages = play.steps(slide).length;
        for (var stage = 0; stage < stages; stage++) {
          final captured = await _render(slide, stage, stages);
          if (captured == null) return null;
          if (captured.placeholder && !placeholders.contains(slide)) {
            placeholders.add(slide);
          }
          final (:page, :file) = await _save(
            captured.image,
            work,
            slide,
            stage,
          );
          pages.add(page);
          files.add(file);
          // A placeholder on the first stage stands for the whole slide; one
          // on a later stage stands for that stage alone.
          if (captured.placeholder && stage == 0) break;
        }
      }
      final pdf = File("${work.path}/${_deck.handoutName}.pdf");
      await pdf.writeAsBytes(
        await _pdf(pages, _deck.title, 0.5 / widget.pixelRatio),
      );
      if (_cancelled) return null;
      final published = [for (final file in files) await file.moveInto(folder)];
      final saved = await pdf.moveInto(folder);
      await for (final old in folder.list()) {
        if (old is! File || !old.isHandoutPage) continue;
        if (published.any((page) => page.path == old.path)) continue;
        await old.delete();
      }
      return (pdf: saved, pages: published, placeholders: placeholders);
    } finally {
      if (work.existsSync()) await work.delete(recursive: true);
    }
  }

  /// Shows [slide] at [stage] and waits until it has been captured.
  Future<_Captured?> _render(int slide, int stage, int stageCount) {
    if (_cancelled || !mounted) return Future.value();
    final captured = _captured = Completer();
    setState(() {
      _rendering = (slide: slide, stage: stage, stageCount: stageCount);
    });
    return captured.future;
  }

  void _onCaptured(_Captured captured) {
    final completer = _captured;
    _captured = null;
    if (completer == null) return captured.image.dispose();
    completer.complete(captured);
  }

  void _onCaptureFailed(Object error, StackTrace stack) {
    final completer = _captured;
    _captured = null;
    completer?.completeError(error, stack);
  }

  /// Writes [image] into [folder] as the PNG of [slide] at [stage] and
  /// returns its PDF page and the PNG file.
  Future<({HandoutPage page, File file})> _save(
    ui.Image image,
    Directory folder,
    int slide,
    int stage,
  ) async {
    try {
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      final rgba = await image.toByteData();
      final digits = "${_deck.slides.length}".length.clamp(2, 4);
      final number = "${slide + 1}".padLeft(digits, "0");
      final file = File("${folder.path}/slide_${number}_${stage + 1}.png");
      await file.writeAsBytes(png!.buffer.asUint8List());
      final page = await _page(
        image.width,
        image.height,
        rgba!.buffer.asUint8List(),
      );
      return (page: page, file: file);
    } finally {
      image.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final rendering = _rendering;
    if (rendering == null) return const SizedBox.shrink();
    return widget.builder(
      context,
      rendering,
      _PageCapture(
        key: ValueKey(rendering),
        deck: _deck,
        slide: rendering.slide,
        stage: rendering.stage,
        brightness: widget.brightness,
        pixelRatio: widget.pixelRatio,
        onCaptured: _onCaptured,
        onFailed: _onCaptureFailed,
      ),
    );
  }
}

extension on File {
  static final _page = RegExp(r"^slide_\d+_\d+\.png$");

  /// Whether this file is named as a handout names its pages.
  bool get isHandoutPage => _page.hasMatch(uri.pathSegments.last);

  /// Moves this file into [folder], over a file of its name there.
  Future<File> moveInto(Directory folder) =>
      rename("${folder.path}/${uri.pathSegments.last}");
}

/// Compresses a page in the background, so the screen keeps moving.
Future<HandoutPage> _page(int width, int height, Uint8List rgba) =>
    Isolate.run(() => HandoutPage.fromRgba(width, height, rgba));

Future<Uint8List> _pdf(
  List<HandoutPage> pages,
  String title,
  double pointsPerPixel,
) => Isolate.run(
  () => pages.toPdf(title: title, pointsPerPixel: pointsPerPixel),
);

/// Shows slide [slide] of [deck] at [stage], scaled to fit, and captures it
/// at the deck's canvas size times [pixelRatio] once it has settled and its
/// images are loaded.
class _PageCapture extends StatefulWidget {
  const _PageCapture({
    required this.deck,
    required this.slide,
    required this.stage,
    required this.brightness,
    required this.pixelRatio,
    required this.onCaptured,
    required this.onFailed,
    super.key,
  });

  final Deck deck;
  final int slide;
  final int stage;
  final Brightness brightness;
  final double pixelRatio;
  final ValueChanged<_Captured> onCaptured;

  /// Called when the page could not be captured.
  final void Function(Object error, StackTrace stack) onFailed;

  @override
  State<_PageCapture> createState() => _PageCaptureState();
}

class _PageCaptureState extends State<_PageCapture> {
  final _boundary = GlobalKey();
  var _placeholder = false;
  var _captured = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkNativeViews());
  }

  /// Swaps a slide with a native view for a placeholder page, since the
  /// platform draws those views and they cannot be captured.
  void _checkNativeViews() {
    final slide = _boundary.currentContext;
    if (!mounted || slide is! Element || !slide.hostsNativeView) return;
    _showPlaceholder();
  }

  void _showPlaceholder() {
    if (_placeholder) return;
    setState(() => _placeholder = true);
    WidgetsBinding.instance.addPostFrameCallback((_) => _capture());
  }

  Future<void> _capture() async {
    if (!mounted || _captured) return;
    final boundary = _boundary.currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary) return;
    _captured = true;
    final ui.Image image;
    try {
      await _loadImages();
      if (!mounted) return;
      final wait = ReadyWait(boundary);
      do {
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return;
      } while (wait.goesOn());
      image = await boundary.toImage(pixelRatio: widget.pixelRatio);
    } on NotReady {
      _captured = false;
      return _showPlaceholder();
    } on Object catch (error, stack) {
      if (mounted) widget.onFailed(error, stack);
      return;
    }
    if (!mounted) return image.dispose();
    widget.onCaptured((image: image, placeholder: _placeholder));
  }

  /// Waits until every image of the slide has been decoded.
  Future<void> _loadImages() async {
    final slide = _boundary.currentContext;
    if (slide is! Element) return;
    final images = <Future<void>>[];
    void visit(Element element) {
      if (element.widget case Image(:final image)) {
        images.add(precacheImage(image, element));
      }
      element.visitChildren(visit);
    }

    slide.visitChildren(visit);
    await Future.wait(images);
  }

  /// Whether this page carries the credit: it shows the last slide, which
  /// does not show the credit itself.
  bool get _showsCredit {
    final deck = widget.deck;
    return deck.credit &&
        widget.slide == deck.slides.length - 1 &&
        deck.slides.last is! ClosingSlide;
  }

  /// [page] with the credit at its bottom edge when [_showsCredit].
  Widget _withCredit(Widget page) {
    if (!_showsCredit) return page;
    return Stack(
      children: [
        page,
        Positioned(
          left: 0,
          right: 0,
          bottom: PresentorCredit.bottomInset,
          child: Theme(
            data: widget.deck.themeFor(widget.brightness),
            child: const Center(child: PresentorCredit()),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final deck = widget.deck;
    return AspectRatio(
      aspectRatio: deck.canvasSize.aspectRatio,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: FittedBox(
            child: RepaintBoundary(
              key: _boundary,
              child: _placeholder
                  ? _PlaceholderPage(
                      deck: deck,
                      slide: widget.slide,
                      brightness: widget.brightness,
                    )
                  : LiveMode(
                      enabled: false,
                      child: DrawingFor(
                        DrawnFor.still,
                        scale: widget.pixelRatio,
                        child: _withCredit(
                          deck.buildSlide(
                            context,
                            widget.slide,
                            stage: widget.stage,
                            brightness: widget.brightness,
                            onSettled: (_) => WidgetsBinding.instance
                                .addPostFrameCallback((_) => _capture()),
                            errorBuilder: (context, _) {
                              WidgetsBinding.instance.addPostFrameCallback(
                                (_) => _showPlaceholder(),
                              );
                              return const SizedBox.shrink();
                            },
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The page of a slide that cannot be captured.
class _PlaceholderPage extends StatelessWidget {
  const _PlaceholderPage({
    required this.deck,
    required this.slide,
    required this.brightness,
  });

  final Deck deck;
  final int slide;
  final Brightness brightness;

  @override
  Widget build(BuildContext context) {
    final colors = deck.themeFor(brightness).colorScheme;
    final style = TextStyle(
      fontFamily: ibmPlexSansFamily,
      color: colors.onSurfaceVariant,
    );
    return SizedBox.fromSize(
      size: deck.canvasSize,
      child: ColoredBox(
        color: colors.surface,
        child: Padding(
          padding: const EdgeInsets.all(160),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "Slide ${slide + 1}",
                style: style.copyWith(
                  fontSize: 96,
                  color: colors.onSurface,
                  fontVariations: const [FontVariation.weight(700)],
                ),
              ),
              const SizedBox(height: 24),
              Text(
                "This slide shows live content, such as a web page or a "
                "video, that cannot be saved as an image. Open the "
                "presentation to see it.",
                style: style.copyWith(fontSize: 48, height: 1.3),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
