/// The optional quiz kit: players, questions, awards, a scoreboard and
/// celebrations. See `doc/quiz.md`.
library;

export "src/core/slide.dart" show Question;
export "src/quiz/celebration.dart";
export "src/quiz/quiz_scripts.dart" hide celebrationAward;
export "src/quiz/scoreboard.dart";
export "src/quiz/scores.dart";
