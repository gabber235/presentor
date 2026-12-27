import "package:flutter/foundation.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/presentation/tab_link.dart";

/// Optional behavior attached to a deck without adding domain rules to its host.
abstract class PresentationExtension {
  /// Creates an extension.
  const PresentationExtension();

  /// Wraps a running presentation with its state and controls.
  Widget build(
    BuildContext context, {
    required Presentor presentor,
    required String? title,
    required Widget child,
  });

  /// Provides a silent initial view for thumbnails and authored exports.
  Widget preview(
    BuildContext context, {
    required Deck deck,
    required Widget child,
  }) => child;

  /// Sounds live input may repeat, with a place to inspect each one.
  Map<SoundTrack, String> recurringEffects(Deck deck) => const {};

  /// Sounds triggered by live input that a standalone build should prepare.
  Iterable<SoundTrack> liveEffects(Deck deck) => const [];
}

/// Adds optional content and input handling to the presentation shell.
class PresentationContributions extends InheritedWidget {
  /// Supplies optional canvas content, presenter content and input handling.
  const PresentationContributions({
    required super.child,
    this.overlay,
    this.dock,
    this.presenterHeader,
    this.onKey,
    this.canAdvance,
    this.state = const {},
    this.linked = const [],
    super.key,
  });

  /// Content above the audience canvas, in the deck's design coordinates.
  final Widget? overlay;

  /// Optional public touch controls in the slide dock.
  final Widget? dock;

  /// Content at the right of the presenter's top row.
  final Widget? presenterHeader;

  /// Handles an input after presenter actions and before slide numbering.
  /// Use [canAdvance] to hold a slide across all input devices.
  final bool Function(KeyEvent event)? onKey;

  /// Whether the live controls may go on. Every contribution must agree.
  ///
  /// `skipSlide` is true for Shift + Right or Shift + Page Down. Choosing
  /// a slide by number or in Overview and moves made by the slide itself
  /// are independent of these controls.
  final bool Function({required bool skipSlide})? canAdvance;

  /// Values restored by an extension for a still or recorded frame.
  final Map<Signal, SignalData> state;

  /// What an extension keeps the same in the tab of the slides and that of
  /// the presenter view, in a browser. Keep the same objects between builds.
  @internal
  final List<LinkedState> linked;

  /// Values contributed around a reconstructed frame.
  static Map<Signal, SignalData> stateOf(BuildContext context) => {
    for (final contribution in of(context).toList().reversed)
      ...contribution.state,
  };

  /// Contributions above [context], innermost first.
  static Iterable<PresentationContributions> of(BuildContext context) sync* {
    BuildContext? ancestor = context;
    while (ancestor != null) {
      final found = ancestor
          .dependOnInheritedWidgetOfExactType<PresentationContributions>();
      if (found == null) return;
      yield found;
      BuildContext? next;
      ancestor.visitAncestorElements((element) {
        if (element.widget == found) {
          element.visitAncestorElements((above) {
            next = above;
            return false;
          });
          return false;
        }
        return true;
      });
      ancestor = next;
    }
  }

  @override
  bool updateShouldNotify(PresentationContributions oldWidget) =>
      overlay != oldWidget.overlay ||
      dock != oldWidget.dock ||
      presenterHeader != oldWidget.presenterHeader ||
      onKey != oldWidget.onKey ||
      canAdvance != oldWidget.canAdvance ||
      state != oldWidget.state;
}
