/// How a talk is shown on the web before it opens and where its link is
/// shared: what `presentor build <talk> web` writes into the page.
class TalkPage {
  /// A page called [title].
  const TalkPage({
    required this.title,
    this.description,
    this.light,
    this.dark,
    this.picture,
  });

  /// Reads what [toJson] made.
  TalkPage.fromJson(Map<String, Object?> json)
    : this(
        title: json["title"]! as String,
        description: json["description"] as String?,
        light: PageColors.fromJson(json["light"]),
        dark: PageColors.fromJson(json["dark"]),
        picture: json["picture"] as String?,
      );

  /// The name of the talk.
  final String title;

  /// What the talk is about, in a sentence.
  final String? description;

  /// The colors of the page on a device in light mode, or null for those of
  /// Presentor.
  final PageColors? light;

  /// The colors of the page on a device in dark mode, or null for those of
  /// Presentor.
  final PageColors? dark;

  /// The path of a PNG of the first slide, or null without one.
  final String? picture;

  /// The page with [description] in place of its own.
  TalkPage describedAs(String? description) => TalkPage(
    title: title,
    description: description,
    light: light,
    dark: dark,
    picture: picture,
  );

  /// The page as JSON, for [TalkPage.fromJson].
  Map<String, Object?> toJson() => {
    "title": title,
    "description": ?description,
    "light": ?light?.toJson(),
    "dark": ?dark?.toJson(),
    "picture": ?picture,
  };
}

/// The colors of a [TalkPage] while it opens, each as `#rrggbb`.
class PageColors {
  /// Text in [ink] on [paper], with a bar in [accent].
  const PageColors({
    required this.paper,
    required this.ink,
    required this.accent,
  });

  /// Reads what [toJson] made, or null from null.
  static PageColors? fromJson(Object? json) => switch (json) {
    {
      "paper": final String paper,
      "ink": final String ink,
      "accent": final String accent,
    } =>
      PageColors(paper: paper, ink: ink, accent: accent),
    _ => null,
  };

  /// The background.
  final String paper;

  /// The text.
  final String ink;

  /// The progress bar and the button.
  final String accent;

  /// The colors as JSON, for [PageColors.fromJson].
  Map<String, Object?> toJson() => {
    "paper": paper,
    "ink": ink,
    "accent": accent,
  };
}
