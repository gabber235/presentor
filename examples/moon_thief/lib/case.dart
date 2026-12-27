/// The three friends who play the game at Moth House.
enum Guest {
  nell("Nell"),
  otto("Otto"),
  pip("Pip");

  const Guest(this.title);

  /// The name on the frame.
  final String title;
}

/// The three masks of the house. Each guest wears one, all evening.
enum Mask { fox, owl, hare }

/// The mask the photograph caught lifting the moon.
const photographed = Mask.hare;

/// One way the evening can have gone: who wore which mask.
extension type const Evening(Map<Guest, Mask> _masks) {
  /// The mask [guest] wore.
  Mask maskOf(Guest guest) => _masks[guest]!;

  /// The guest behind [mask].
  Guest wearerOf(Mask mask) =>
      Guest.values.firstWhere((guest) => _masks[guest] == mask);

  /// The guest the photograph caught.
  Guest get thief => wearerOf(photographed);
}

/// Every way three guests can wear three different masks.
final evenings = [
  for (final nell in Mask.values)
    for (final otto in Mask.values)
      for (final pip in Mask.values)
        if ({nell, otto, pip}.length == Mask.values.length)
          Evening({Guest.nell: nell, Guest.otto: otto, Guest.pip: pip}),
];

/// What a guest says when asked. Everyone tells the truth, the thief too.
enum Statement {
  /// Nell danced with someone else who wore the fox.
  nell(
    by: Guest.nell,
    question: "Who did you dance with?",
    answer: "I waltzed with the fox.",
  ),

  /// Otto's partner, someone else, wore the fox.
  otto(
    by: Guest.otto,
    question: "Why the limp?",
    answer: "My partner was the fox.",
  ),

  /// Nell bowed to someone else who wore the hare.
  pip(
    by: Guest.pip,
    question: "What did you see?",
    answer: "Nell bowed to the hare.",
  );

  const Statement({
    required this.by,
    required this.question,
    required this.answer,
  });

  /// Who says it.
  final Guest by;

  /// What the visitor asks.
  final String question;

  /// The exact words of the reply.
  final String answer;

  /// The statement of [guest].
  static Statement of(Guest guest) =>
      values.firstWhere((statement) => statement.by == guest);

  /// Whether the statement is true on [evening].
  bool holdsOn(Evening evening) => switch (this) {
    nell => evening.maskOf(Guest.nell) != Mask.fox,
    otto => evening.maskOf(Guest.otto) != Mask.fox,
    pip => evening.maskOf(Guest.nell) != Mask.hare,
  };
}

extension Statements on Iterable<Statement> {
  /// The evenings on which every one of these statements is true.
  List<Evening> get possible => [
    for (final evening in evenings)
      if (every((statement) => statement.holdsOn(evening))) evening,
  ];
}

/// The one evening all three statements allow.
final Evening solution = Statement.values.possible.single;

/// What the talk answers when the visitor accuses a guest.
enum Verdict {
  /// Nell had a hare to bow to, so she was not the hare.
  nell(Guest.nell, "Nell bowed to the hare."),

  /// Both dancers had the fox for a partner, which leaves Pip as the fox.
  pip(Guest.pip, "Pip was the fox."),

  /// The only guest who can have worn the ears.
  otto(Guest.otto, "You caught me.");

  const Verdict(this.accused, this.words);

  /// Who the visitor accused.
  final Guest accused;

  /// The one line on screen.
  final String words;

  /// The answer to accusing [guest].
  static Verdict of(Guest guest) =>
      values.firstWhere((verdict) => verdict.accused == guest);

  /// Whether the visitor caught the thief.
  bool get caught => accused == solution.thief;
}
