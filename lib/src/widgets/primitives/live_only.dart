import "package:flutter/rendering.dart";
import "package:material_ui/material_ui.dart";

/// Turns content that only works live, such as web views and videos, on
/// or off for the slides below it.
///
/// Live content is on by default. Golden tests and exports turn it off, so
/// every [LiveOnly] below shows its placeholder instead.
class LiveMode extends InheritedWidget {
  /// Turns live content below [child] on or off.
  const LiveMode({required this.enabled, required super.child, super.key});

  /// Whether live content is shown below.
  final bool enabled;

  /// Whether live content is shown at [context]; `true` without a
  /// [LiveMode] above it.
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LiveMode>()?.enabled ?? true;

  @override
  bool updateShouldNotify(LiveMode oldWidget) => enabled != oldWidget.enabled;
}

/// Shows [child] only while [LiveMode] is enabled, and a quiet placeholder
/// naming [label] otherwise.
///
/// Wrap content that cannot run in a test or be drawn into an image, such
/// as a web view or a video.
class LiveOnly extends StatelessWidget {
  /// Creates a widget that shows [child] only while live content is on.
  const LiveOnly({required this.label, required this.child, super.key});

  /// What the placeholder says it stands in for, for example `"Web view"`.
  final String label;

  /// The live content, such as a web view or a video.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (LiveMode.of(context)) return child;

    final colors = Theme.of(context).colorScheme;
    return _StandIn(
      label: label,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: colors.outlineVariant, width: 2),
        ),
        child: Center(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 24),
          ),
        ),
      ),
    );
  }
}

class _StandIn extends SingleChildRenderObjectWidget {
  const _StandIn({required this.label, super.child});

  final String label;

  @override
  RenderLiveStandIn createRenderObject(BuildContext context) =>
      RenderLiveStandIn(label: label);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderLiveStandIn renderObject,
  ) {
    renderObject.label = label;
  }
}

/// The placeholder a [LiveOnly] shows while live content is off.
///
/// The audience never sees it: live, the content it stands in for fills
/// the same box. Layout checks such as `take.frame()` and `presentor check` see
/// it as one picture named [label], the way the live content is seen, and
/// leave out the outline and text it draws.
class RenderLiveStandIn extends RenderProxyBox {
  /// Creates the placeholder for [label].
  RenderLiveStandIn({required this.label});

  /// What it stands in for, as [LiveOnly.label] names it.
  String label;
}

/// Finds content that cannot be drawn into an image.
extension NativeViews on Element {
  /// Whether a platform view (a web view, a video, a map) is built below
  /// this element. The platform draws those itself, so they cannot be
  /// scaled down into a thumbnail or captured into an image. Wrap them in a
  /// [LiveOnly] to show a placeholder instead.
  bool get hostsNativeView {
    var found = false;
    void visit(Element element) {
      if (found) return;
      final widget = element.widget;
      found =
          widget is PlatformViewLink ||
          widget is AppKitView ||
          widget is UiKitView ||
          widget is AndroidView ||
          widget is HtmlElementView;
      element.visitChildren(visit);
    }

    visitChildren(visit);
    return found;
  }
}
