import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// How a deck wraps a slide it draws outside a presentation.
extension StillFrame on Deck {
  /// [still], a slide of this deck, at [Deck.canvasSize] in [Deck.themeFor]
  /// [brightness], or the brightness of the theme around [context], wrapped
  /// by the previews of [Deck.extensions] and by [Deck.builder].
  Widget framed(BuildContext context, Widget still, {Brightness? brightness}) {
    var wrapped = still;
    for (final extension in extensions.reversed) {
      final child = wrapped;
      wrapped = Builder(
        builder: (context) =>
            extension.preview(context, deck: this, child: child),
      );
    }
    final builder = this.builder;
    final picture = wrapped;
    final shown = builder == null
        ? picture
        : Builder(builder: (context) => builder(context, picture));
    return SizedBox.fromSize(
      size: canvasSize,
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(size: canvasSize),
        child: Theme(
          data: themeFor(brightness ?? Theme.of(context).brightness),
          child: PresentorCreditScope(
            enabled: credit,
            child: secrets ? shown : SecretMode(hidden: false, child: shown),
          ),
        ),
      ),
    );
  }
}
