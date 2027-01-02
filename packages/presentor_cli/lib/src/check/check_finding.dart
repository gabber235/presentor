/// How bad something `presentor check` found is.
enum CheckLevel {
  /// It is wrong, so the check fails.
  problem("problem"),

  /// It may be meant that way.
  look("look at");

  const CheckLevel(this.label);

  /// How a report calls it.
  final String label;
}

/// One thing `presentor check` found.
class CheckFinding {
  /// A finding at [place], or about the whole talk or folder it names, with
  /// what to do about it in [fix].
  const CheckFinding(
    this.level, {
    required this.place,
    required this.message,
    this.key,
    this.theme,
    this.time,
    this.fix,
    this.commands,
  });

  /// Reads what [toJson] wrote.
  factory CheckFinding.fromJson(Map<String, Object?> json) => CheckFinding(
    CheckLevel.values.byName(json["level"]! as String),
    place: json["place"]! as String,
    message: json["message"]! as String,
    key: json["key"] as String?,
    theme: json["theme"] as String?,
    time: json["time"] as String?,
    fix: json["fix"] as String?,
    commands: json["commands"] as String?,
  );

  /// How bad it is.
  final CheckLevel level;

  /// Where it is, such as `7/3 BandwidthSlide/pressure`.
  final String place;

  /// What is wrong, such as `cut: "40 Mbit/s" is cut off by a clip`.
  final String message;

  /// The key of the stage it is on, or null when it is on none.
  final String? key;

  /// The theme that shows it, or null when both do or none.
  final String? theme;

  /// When it shows, such as `1.40s to 1.72s`.
  final String? time;

  /// What to do about it, or null when the message says it all.
  final String? fix;

  /// What there is to choose from with the command for each, or null. It is
  /// printed as it is, since a text in a command can go over several lines.
  final String? commands;

  /// This finding on a stage that is called [place] by now.
  CheckFinding movedTo(String place) => CheckFinding(
    level,
    place: place,
    message: message,
    key: key,
    theme: theme,
    time: time,
    fix: fix,
    commands: commands,
  );

  /// The finding as people read it. What was found before says [since] when.
  String textWith({String? since}) => [
    [
      level.label,
      place,
      ?time,
      ?theme,
      if (since != null) "(found $since)",
    ].join("  "),
    for (final line in message.split("\n")) "         $line",
    if (fix case final fix?)
      for (final (index, line) in fix.split("\n").indexed)
        "         ${index == 0 ? "fix: " : "     "}$line",
    if (commands case final commands?) ...["", commands.trimRight()],
  ].join("\n");

  /// The finding as JSON.
  Map<String, Object?> toJson() => {
    "level": level.name,
    "place": place,
    "message": message,
    "key": ?key,
    "theme": ?theme,
    "time": ?time,
    "fix": ?fix,
    "commands": ?commands,
  };
}
