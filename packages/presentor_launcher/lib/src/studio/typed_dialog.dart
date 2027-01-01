import "dart:async";

import "package:flutter/widgets.dart";
import "package:presentor_launcher/src/studio/studio_controller.dart";

/// A dialog in which something is typed for Studio.
///
/// It goes away once that is kept or dropped ([TypedText]), which Studio does
/// too when it is left. Where the dialog is closed in another way, such as by a
/// click beside it, what was typed is dropped at once, not when the dialog has
/// faded out.
mixin TypedDialog<W extends StatefulWidget> on State<W> {
  /// The studio it is typed for.
  StudioController get typedFor;

  /// What is typed is called.
  String get typedLabel;

  /// Keeps [text], or throws a [FormatException] saying why it cannot, after
  /// which the dialog stays.
  FutureOr<void> keepTyped(String text);

  /// What is typed.
  late final typed = typedFor.typing(
    this,
    label: typedLabel,
    onKeep: keepTyped,
    onShow: () {},
    onEnd: _leave,
  );

  ModalRoute<void>? _route;

  void _leave() {
    final route = _route!;
    if (!route.isActive) return;
    final navigator = Navigator.of(context);
    if (route.isCurrent) return navigator.pop();
    navigator.removeRoute(route);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_route != null) return;
    final ModalRoute<void> route = ModalRoute.of(context)!;
    _route = route;
    final typed = this.typed;
    unawaited(route.popped.then((_) => typed.drop()));
  }
}
