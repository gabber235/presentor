import "package:flutter/rendering.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// Which [Disclosure]s the audience has seen since the presentation opened.
///
/// It records what was shown on the audience's screen, not which slides the
/// presenter passed: an answer that was skipped, a photo behind a blank
/// screen and a thumbnail are not in it. It is kept in memory only, so
/// every run of the app starts with nothing presented.
class PresentationHistory extends ChangeNotifier {
  final _presented = <(Object, Object?)>{};

  /// Whether [revision] of the content [id] has been shown to the audience.
  bool wasPresented(Object id, {Object? revision}) =>
      _presented.contains((id, revision));

  void _record(Object id, Object? revision) {
    if (_presented.add((id, revision))) notifyListeners();
  }

  /// The history of the presentation around [context], or `null` outside
  /// one. The caller rebuilds when something new is presented.
  static PresentationHistory? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<PresentationHistoryScope>()
      ?.notifier;
}

/// Gives the [PresentationHistory] of a presentation to the widgets below.
class PresentationHistoryScope extends InheritedNotifier<PresentationHistory> {
  /// Provides [history] to [child].
  const PresentationHistoryScope({
    required PresentationHistory history,
    required super.child,
    super.key,
  }) : super(notifier: history);
}

/// The audience's screen: a [Disclosure] seen in [child] counts as
/// presented while [showing]. Nothing outside it can disclose anything.
class ProjectorSurface extends StatelessWidget {
  /// Marks [child] as what the audience sees while [showing].
  const ProjectorSurface({
    required this.showing,
    required this.child,
    super.key,
  });

  /// Whether nothing covers the slides, such as a blank screen.
  final bool showing;

  /// The slides the audience sees.
  final Widget child;

  @override
  Widget build(BuildContext context) => _ProjectorScope(
    showing: showing,
    child: _ProjectorBox(child: child),
  );
}

class _ProjectorScope extends InheritedWidget {
  const _ProjectorScope({required this.showing, required super.child});

  final bool showing;

  static bool? showingOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ProjectorScope>()?.showing;

  @override
  bool updateShouldNotify(_ProjectorScope oldWidget) =>
      showing != oldWidget.showing;
}

class _ProjectorBox extends SingleChildRenderObjectWidget {
  const _ProjectorBox({super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderProjector();
}

class _RenderProjector extends RenderProxyBox {}

/// Shows [child] by the rules of a preview: every [Secret] in it stays
/// covered, except inside a [Disclosure] the audience has already seen.
///
/// Hiding the secrets again ([SecretSwitch.hide]) covers all of them,
/// whatever was presented before. In a deck without [Deck.secrets] nothing
/// is covered. [SlidePicture] shows its slide in one; put one around a
/// presenter panel that lists answers or photos.
class SpoilerSafe extends StatelessWidget {
  /// Covers what the audience has not seen in [child].
  const SpoilerSafe({required this.child, super.key});

  /// The preview.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (_SpoilerScope.maybeOf(context) != null) return child;
    final hidden = SecretMode.hiddenOf(context);
    return SecretMode(
      hidden: hidden || SecretMode.switchOf(context) != null,
      child: _SpoilerScope(unlocked: !hidden, child: child),
    );
  }
}

class _SpoilerScope extends InheritedWidget {
  const _SpoilerScope({required this.unlocked, required super.child});

  /// Whether the presenter has revealed the secrets of the deck.
  final bool unlocked;

  static _SpoilerScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SpoilerScope>();

  @override
  bool updateShouldNotify(_SpoilerScope oldWidget) =>
      unlocked != oldWidget.unlocked;
}

/// Names the secret in [child], so previews may show it once the audience
/// has seen it.
///
/// Give a photo and its answer an [id] each: a question that was left
/// halfway then shows its photo in the overview while its answer stays
/// covered.
///
/// ```dart
/// Disclosure(id: "paris/photo", child: Secret.image(photo))
/// Disclosure(id: "paris/answer", child: Secret(child: Text("Paris")))
/// ```
///
/// It counts as presented once at least half of it, or a quarter of the
/// screen, has been on the audience's screen at half its opacity or more,
/// with the secrets revealed and no blank screen over it. Going back to
/// review something ([Presentor.parked]) presents nothing new. A widget
/// drawn on top of it is not noticed, unless it is an opaque [Actor]. A
/// [Secret] without a disclosure stays covered in every preview.
class Disclosure extends StatefulWidget {
  /// Names the content of [child] as [revision] of [id].
  const Disclosure({
    required this.id,
    required this.child,
    this.revision,
    super.key,
  });

  /// What the content is, the same wherever the deck shows it.
  final Object id;

  /// Which version of the content it is. Another revision has to be
  /// presented again before previews show it.
  final Object? revision;

  /// The secret content, usually a [Secret].
  final Widget child;

  @override
  State<Disclosure> createState() => _DisclosureState();
}

class _DisclosureState extends State<Disclosure> {
  PresentationHistory? _history;
  var _canDisclose = false;
  var _watching = false;

  @override
  void didUpdateWidget(Disclosure oldWidget) {
    super.didUpdateWidget(oldWidget);
    _watch();
  }

  /// Looks after each frame, without asking for frames, until the content
  /// has been seen.
  void _watch() {
    if (_watching || !_canDisclose) return;
    _watching = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _watching = false;
      if (!mounted || !_canDisclose) return;
      final history = _history;
      if (history == null) return;
      if (history.wasPresented(widget.id, revision: widget.revision)) return;
      final content = context.findRenderObject();
      if (content is RenderBox && content._isSeen) {
        history._record(widget.id, widget.revision);
        return;
      }
      _watch();
    });
  }

  @override
  Widget build(BuildContext context) {
    final history = _history = PresentationHistory.maybeOf(context);
    final hidden = SecretMode.hiddenOf(context);
    final preview = _SpoilerScope.maybeOf(context);
    final showing = _ProjectorScope.showingOf(context) ?? false;
    _canDisclose = showing && !hidden && preview == null;
    _watch();

    final presented =
        history?.wasPresented(widget.id, revision: widget.revision) ?? false;
    final uncovered = preview != null && preview.unlocked && presented;
    return SecretMode(
      hidden: hidden && !uncovered,
      control: SecretMode.switchOf(context),
      child: widget.child,
    );
  }
}

const _seenOpacity = 0.5;
const _seenShare = 0.5;
const _seenShareOfScreen = 0.25;

extension on RenderBox {
  /// Whether enough of this box shows on the [ProjectorSurface] it is in.
  bool get _isSeen {
    if (!attached || !hasSize) return false;
    RenderObject node = this;
    var opacity = 1.0;
    var whole = Offset.zero & size;
    var seen = whole;
    while (node is! _RenderProjector) {
      final parent = node.parent;
      if (parent == null) return false;
      if (parent is RenderWorld) {
        final shown = _opacityOf(node, parent.visitPainted);
        if (shown == null) {
          final standing = _slotShowing(node, parent);
          if (standing == null) return false;
          opacity *= standing.opacity;
          node = standing.box;
          whole = seen = Offset.zero & standing.box.size;
          continue;
        }
        opacity *= shown;
      } else if (parent is RenderOpacity) {
        opacity *= parent.opacity;
      } else if (parent is RenderAnimatedOpacityMixin) {
        opacity *= parent.opacity.value;
      } else if (!parent.paintsChild(node)) {
        return false;
      }
      if (opacity < _seenOpacity) return false;

      final clip = parent.describeApproximatePaintClip(node);
      final toParent = Matrix4.identity();
      parent.applyPaintTransform(node, toParent);
      whole = MatrixUtils.transformRect(toParent, whole);
      seen = MatrixUtils.transformRect(toParent, seen);
      if (clip != null) seen = seen.intersect(clip);
      if (seen.isEmpty) return false;
      node = parent;
    }
    final screen = Offset.zero & node.size;
    seen = seen.intersect(screen);
    if (seen.isEmpty) return false;
    return seen._area >= whole._area * _seenShare ||
        seen._area >= screen._area * _seenShareOfScreen;
  }
}

extension on Rect {
  double get _area => width * height;
}

/// How opaque [view] is painted according to [visitPainted], or `null` when
/// it is not painted there.
double? _opacityOf(
  RenderObject view,
  void Function(void Function(RenderBox view, double opacity) visit)
  visitPainted,
) {
  double? found;
  visitPainted((painted, opacity) {
    if (identical(painted, view)) found = opacity;
  });
  return found;
}

/// The box of a slot in a page that draws [view] for [world], and how
/// opaque.
({RenderSlotBox box, double opacity})? _slotShowing(
  RenderObject view,
  RenderWorld world,
) {
  ({RenderSlotBox box, double opacity})? found;
  void look(RenderObject node) {
    if (found != null) return;
    if (node is RenderSlotBox) {
      final opacity = _opacityOf(view, node.visitPainted);
      if (opacity != null) found = (box: node, opacity: opacity);
    }
    node.visitChildren(look);
  }

  world.visitChildren(look);
  return found;
}
