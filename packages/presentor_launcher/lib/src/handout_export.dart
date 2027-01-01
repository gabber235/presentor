import "dart:io";
import "dart:math";

import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor_launcher/src/file_manager.dart";
import "package:presentor_launcher/src/picker_chrome.dart";

/// Where the launcher saves a deck's handout.
extension HandoutFolder on Deck {
  /// Where the handout of this deck is saved: a folder named after it in
  /// the Downloads folder of the user.
  Directory get handoutFolder => handoutFolderIn(Platform.environment);

  /// [handoutFolder] in [environment], or in the folder for temporary files
  /// when that names no home folder.
  @visibleForTesting
  Directory handoutFolderIn(Map<String, String> environment) {
    final home = environment["HOME"] ?? environment["USERPROFILE"] ?? "";
    final folder = home.isEmpty ? Directory.systemTemp.path : "$home/Downloads";
    return Directory("$folder/$handoutName");
  }
}

/// Whether the launcher can export handouts here: only where there is a
/// file system to save them in.
const canExportHandouts = true;

/// Exports the handout of [deck] into its [HandoutFolder.handoutFolder].
Widget handoutExport({
  required Deck deck,
  required double scale,
  required VoidCallback onClosed,
  Key? key,
}) => HandoutExport(
  key: key,
  deck: deck,
  folder: deck.handoutFolder,
  scale: scale,
  onClosed: onClosed,
);

/// Exports the handout of [deck] into [folder] with [HandoutRenderer], one
/// page per break point, while showing each page as it is rendered, and
/// then shows what was saved. It takes the keys: Escape closes it.
class HandoutExport extends StatefulWidget {
  /// Creates an export of [deck] into [folder].
  const HandoutExport({
    required this.deck,
    required this.folder,
    required this.scale,
    required this.onClosed,
    this.runProcess = Process.run,
    super.key,
  });

  /// The deck whose handout is exported.
  final Deck deck;

  /// The folder the PDF and page images are written into.
  final Directory folder;

  /// Runs the system file manager.
  final FileManagerRunner runProcess;

  /// How much to scale the screen, see [PickerScale.pickerScale].
  final double scale;

  /// Called when the presenter cancels the export or closes its result.
  final VoidCallback onClosed;

  @override
  State<HandoutExport> createState() => _HandoutExportState();
}

class _HandoutExportState extends State<HandoutExport> {
  SavedHandout? _saved;
  Object? _error;
  bool _cannotOpen = false;
  final _focus = FocusNode(debugLabel: "handout export");

  @override
  void initState() {
    super.initState();
    _focus.requestFocus();
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Future<void> _reveal(SavedHandout saved) async {
    try {
      await saved.pdf.reveal(
        run: widget.runProcess,
        operatingSystem: Platform.operatingSystem,
      );
      if (mounted) setState(() => _cannotOpen = false);
    } on Exception {
      if (mounted) setState(() => _cannotOpen = true);
    }
  }

  Deck get _deck => widget.deck;

  @override
  Widget build(BuildContext context) {
    final scale = widget.scale;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): widget.onClosed,
      },
      child: Focus(
        focusNode: _focus,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            48 * scale,
            36 * scale,
            48 * scale,
            36 * scale,
          ),
          child: switch ((_saved, _error)) {
            (final saved?, _) => _SavedView(
              onReveal: () => _reveal(saved),
              cannotOpen: _cannotOpen,
              deck: _deck,
              saved: saved,
              scale: scale,
              onClosed: widget.onClosed,
            ),
            (_, final error?) => _FailedView(
              error: error,
              scale: scale,
              onClosed: widget.onClosed,
            ),
            _ => HandoutRenderer(
              deck: _deck,
              folder: widget.folder,
              onSaved: (saved) => setState(() => _saved = saved),
              onFailed: (error, stack) => setState(() => _error = error),
              builder: _buildProgress,
            ),
          },
        ),
      ),
    );
  }

  /// The page being rendered in place of the deck preview, with the
  /// progress along its bottom edge and a cancel button where the deck page
  /// has its start button.
  Widget _buildProgress(
    BuildContext context,
    HandoutProgress progress,
    Widget page,
  ) {
    final scale = widget.scale;
    final slides = _deck.slides.length;
    final (:slide, :stage, :stageCount) = progress;
    final position = [
      "Slide ${slide + 1} of $slides",
      "stage ${stage + 1} of $stageCount",
    ].join(", ");
    return LayoutBuilder(
      builder: (context, constraints) {
        final detailsHeight = 104 * scale;
        final width = min(
          constraints.maxWidth,
          (constraints.maxHeight - detailsHeight) *
              _deck.canvasSize.aspectRatio,
        );
        return Center(
          child: SizedBox(
            width: width,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.35),
                        blurRadius: 40 * scale,
                        offset: Offset(0, 16 * scale),
                      ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      page,
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: LinearProgressIndicator(
                          value: (slide + 1) / slides,
                          minHeight: 5 * scale,
                          color: PickerColors.selection,
                          backgroundColor: PickerColors.stage.withValues(
                            alpha: 0.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 24 * scale),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Exporting the handout",
                            style: scale.plex(
                              size: 28,
                              weight: 650,
                              height: 1.15,
                              color: PickerColors.onStage,
                            ),
                          ),
                          SizedBox(height: 6 * scale),
                          Text(
                            position,
                            style: scale.plex(
                              size: 15,
                              color: PickerColors.onStageMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    PickerButton(
                      label: "Cancel",
                      kind: PickerButtonKind.secondary,
                      scale: scale,
                      // Closing removes the renderer, which cancels it.
                      onPressed: widget.onClosed,
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

extension on SavedHandout {
  Directory get folder => pdf.parent;

  /// Where the handout is, with the home folder written as `~`.
  String get shortPath {
    final home =
        Platform.environment["HOME"] ?? Platform.environment["USERPROFILE"];
    if (home == null || home.isEmpty) return folder.path;
    return folder.path.replaceFirst(home, "~");
  }
}

extension on List<int> {
  /// The slide numbers, counting from 1, such as "Slides 2, 4 and 7".
  String get numberList {
    final numbers = [for (final slide in this) "${slide + 1}"];
    if (numbers.length == 1) return "Slide ${numbers.single}";
    final last = numbers.removeLast();
    return "Slides ${numbers.join(", ")} and $last";
  }
}

/// The saved handout: where it is, a thumbnail of every page and a way to
/// open its folder.
class _SavedView extends StatelessWidget {
  const _SavedView({
    required this.onReveal,
    required this.cannotOpen,
    required this.deck,
    required this.saved,
    required this.scale,
    required this.onClosed,
  });

  final Deck deck;
  final SavedHandout saved;
  final VoidCallback onReveal;
  final bool cannotOpen;
  final double scale;
  final VoidCallback onClosed;

  @override
  Widget build(BuildContext context) {
    final pages = saved.pages.length;
    final placeholders = saved.placeholders;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: CustomScrollView(
            shrinkWrap: true,
            slivers: [
              SliverList.list(
                children: [
                  Text(
                    "Handout saved",
                    style: scale.plex(
                      size: 28,
                      weight: 650,
                      height: 1.15,
                      color: PickerColors.onStage,
                    ),
                  ),
                  SizedBox(height: 6 * scale),
                  Text(
                    "${pages == 1 ? "1 page" : "$pages pages"} as PNG images and one PDF "
                    "in ${saved.shortPath}",
                    style: scale.plex(
                      size: 15,
                      color: PickerColors.onStageMuted,
                    ),
                  ),
                  if (placeholders.isNotEmpty) ...[
                    SizedBox(height: 4 * scale),
                    Text(
                      "${placeholders.numberList} "
                      "${placeholders.length == 1 ? "shows" : "show"} live content, "
                      "such as a web page, that cannot be saved as an image. "
                      "${placeholders.length == 1 ? "Its page says" : "Their pages say"} "
                      "so instead.",
                      style: scale.plex(
                        size: 15,
                        color: PickerColors.onStageMuted,
                      ),
                    ),
                  ],
                  SizedBox(height: 24 * scale),
                ],
              ),
              SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 260 * scale,
                  mainAxisSpacing: 16 * scale,
                  crossAxisSpacing: 16 * scale,
                  childAspectRatio: deck.canvasSize.aspectRatio,
                ),
                itemCount: pages,
                itemBuilder: (context, index) => ClipRRect(
                  borderRadius: BorderRadius.circular(5 * scale),
                  child: Image.file(
                    saved.pages[index],
                    fit: BoxFit.cover,
                    cacheWidth: (260 * scale * 2).round(),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (cannotOpen) ...[
          SizedBox(height: 8 * scale),
          Text(
            "Could not open the folder.",
            style: scale.plex(size: 15, color: PickerColors.onStage),
          ),
        ],
        SizedBox(height: 24 * scale),
        Wrap(
          spacing: 12 * scale,
          runSpacing: 8 * scale,
          children: [
            PickerButton(
              label: Platform.operatingSystem.revealLabel,
              scale: scale,
              onPressed: onReveal,
            ),
            PickerButton(
              label: "Back to the deck",
              kind: PickerButtonKind.secondary,
              scale: scale,
              onPressed: onClosed,
            ),
          ],
        ),
      ],
    );
  }
}

/// Why the handout could not be saved, and a way back to the deck.
class _FailedView extends StatelessWidget {
  const _FailedView({
    required this.error,
    required this.scale,
    required this.onClosed,
  });

  final Object error;
  final double scale;
  final VoidCallback onClosed;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "The handout could not be saved",
          style: scale.plex(
            size: 28,
            weight: 650,
            height: 1.15,
            color: PickerColors.onStage,
          ),
        ),
        SizedBox(height: 8 * scale),
        Text(
          "$error",
          style: scale.plex(size: 15, color: PickerColors.onStageMuted),
        ),
        SizedBox(height: 24 * scale),
        PickerButton(
          label: "Back to the deck",
          scale: scale,
          onPressed: onClosed,
        ),
      ],
    );
  }
}
