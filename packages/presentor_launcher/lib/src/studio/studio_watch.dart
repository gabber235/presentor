import "package:flutter/widgets.dart";

/// A part of the studio that is built again only when [shows], everything it
/// draws from the studio, holds another value than before.
///
/// The studio tells of every change at once, up to every frame of a drag,
/// and most of its parts look the same after most of them. The part paints
/// by itself too, so it costs nothing while it stays the same.
class StudioWatch extends StatefulWidget {
  /// Creates the part that [builder] builds from what it [shows].
  const StudioWatch({required this.shows, required this.builder, super.key});

  /// What the part shows, compared by value, such as a record.
  final Object shows;

  /// Builds the part. What it reads of the studio must be in [shows].
  final Widget Function() builder;

  @override
  State<StudioWatch> createState() => _StudioWatchState();
}

class _StudioWatchState extends State<StudioWatch> {
  late Widget _part = widget.builder();

  @override
  void didUpdateWidget(StudioWatch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.shows != widget.shows) _part = widget.builder();
  }

  @override
  void reassemble() {
    super.reassemble();
    _part = widget.builder();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(child: _part);
}
