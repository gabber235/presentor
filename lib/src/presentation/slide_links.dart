import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor/src/platform/browser.dart";

/// The address of every slide of a talk in a browser: what follows the `#`
/// of the page, such as `#4` for slide 4 and `#4.2` for its second step,
/// both counting from 1 as on the slides.
///
/// The address follows the talk, so it can be copied at any moment, and the
/// talk follows a link to another slide. Below a [SlideLinkScope] the name
/// of the talk goes first, such as `#queues/4.2`, where one page has several
/// talks.
class SlideLinks {
  /// The addresses in [tab] of the talk called [talk], or of the only talk
  /// of the page.
  const SlideLinks(this.tab, {this.talk});

  /// The links for the presentation around [context], or null when it is not
  /// in a browser.
  static SlideLinks? maybeOf(BuildContext context) => switch (browserTab) {
    final tab? => SlideLinks(tab, talk: SlideLinkScope.maybeOf(context)),
    null => null,
  };

  /// The tab whose address it is.
  final BrowserTab tab;

  /// What the talk is called in the address, or null without a name.
  final String? talk;

  /// What a talk called [title] is named in an address: its words in lower
  /// case with a hyphen in between.
  static String nameOf(String title) => title
      .toLowerCase()
      .replaceAll(RegExp(r"[^\p{L}\p{N}]+", unicode: true), "-")
      .replaceAll(RegExp(r"^-+|-+$"), "");

  /// The name of the talk the address of [tab] asks for, or null for none.
  static String? talkIn(BrowserTab tab) {
    final parts = tab.fragment.split("/");
    return parts.length < 2 || parts.first.isEmpty ? null : parts.first;
  }

  /// Where the address says the talk should be, or null when it says nothing
  /// that fits.
  PresentationPosition? read() {
    final fragment = tab.fragment;
    final prefix = talk == null ? "" : "$talk/";
    if (!fragment.startsWith(prefix)) return null;
    final place = RegExp(
      r"^(\d{1,4})(?:\.(\d{1,4}))?$",
    ).firstMatch(fragment.substring(prefix.length));
    if (place == null) return null;
    final slide = int.parse(place[1]!) - 1;
    final stage = int.parse(place[2] ?? "1") - 1;
    if (slide < 0 || stage < 0) return null;
    return PresentationPosition(slide, stage);
  }

  /// Has the address say [position]. The start of the only talk needs no
  /// address of its own.
  void write(PresentationPosition position) {
    final PresentationPosition(:slide, :stage) = position;
    final place = ["${slide + 1}", if (stage > 0) "${stage + 1}"].join(".");
    tab.replaceFragment(
      talk != null
          ? "$talk/$place"
          : position == PresentationPosition.start
          ? ""
          : place,
    );
  }

  /// Has [presentor] go where a link of the page leads, and the address
  /// follow it, until the function that comes back is called.
  VoidCallback follow(Presentor presentor) {
    void moved() {
      final position = presentor.position.value;
      if (position.slide < presentor.slides.length) write(position);
    }

    final stop = tab.onFragment(() {
      final asked = read();
      if (asked == null || asked == presentor.position.value) return;
      presentor.jumpTo(asked);
      moved();
    });
    moved();
    presentor.position.addListener(moved);
    return () {
      stop();
      presentor.position.removeListener(moved);
    };
  }
}

/// Names the talk below it in the address of its slides ([SlideLinks]), for
/// a page with several talks.
class SlideLinkScope extends InheritedWidget {
  /// Calls the talk in [child] [talk], such as `queues`.
  const SlideLinkScope({required this.talk, required super.child, super.key});

  /// The name of the talk in an address.
  final String talk;

  /// The name of the talk around [context], or null without a scope.
  static String? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SlideLinkScope>()?.talk;

  @override
  bool updateShouldNotify(SlideLinkScope oldWidget) => oldWidget.talk != talk;
}
