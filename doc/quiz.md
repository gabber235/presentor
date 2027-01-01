# Quizzes

The optional quiz extension keeps score of who answers its questions right.
Add it to a deck's extensions and associate questions with slides. The digit
keys mark who was right. Scores survive a restart, and scripts can award,
correct and react to them. Ordinary presentations have no scoring runtime.

```dart
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";

final deck = Deck(
  title: "Quiz night",
  extensions: const [
    Quiz(players: [
      Player("Red", id: "red", color: Color(0xFFE5484D)),
      Player("Blue", id: "blue", color: Color(0xFF3E63DD)),
    ]),
  ],
  slides: [
    BigTextSlide(id: "capital", text: "The capital of France?")
        .withQuestion(const Question(points: 2)),
  ],
);
```

## Players and questions

A custom slide adds `with QuestionSlide` and implements its `question`
getter. Templates can use the `withQuestion` extension. Question metadata
survives `withId` through the same metadata mechanism other extensions use.

- **A player** has a name, a colour, pictures if you like, and an `id`.
  Awards remember the id, so give one when a name may change. Without an id
  the name is it. Any number can play: the keys 1 to 9 reach
  the first nine, and the presenter view marks everyone.
- **A question** is known by the id of its slide. `QuizQuestion("capital")`
  gives it an id of its own, for a slide that may be renamed, or for two
  slides that ask the same question, such as a photo and its answer. A
  shared question counts once.

To wait for an answer reveal, give `Question` or `QuizQuestion` a condition
such as `accepting: (read) => read(revealed)`. Until it holds, the player
buttons stay hidden, digits stay reserved and `toggleAnswer` ignores marks
and corrections. Scripts can still award and correct directly.

Set `landing: cue(const SoundTrack("bell"))` on a question to ring a bell
when an award lands. Include the track in `Deck.scriptEffects`. Correcting
the mark before it lands cancels that player's bell. Restoring the score
or rebuilding a portrait plays nothing.

## Awards

An accepted answer is an `Award`: its own id, the answer, and the points it
earned. Totals add up the awards that hold.

- **Points are settled once.** Changing what a question is worth changes
  only later awards.
- **An answer has one award at a time.** Awarding it again does nothing.
- **A correction names one award.** When the answer was awarded again since,
  a late correction of the first award does nothing to the second.

Slides read `Scores.of(context)`: `totalOf(player)`, `ranking`,
`markedOn(slideId)`, `isMarked(slideId, player)` and `awards`.
`Scoreboard()` is a ready made ranking.

## In scripts

| Script | What it does |
| --- | --- |
| `awardAnswer(answer, landing: ...)` | Awards an answer and celebrates it |
| `correctAward(id)` | Takes that award back and cuts its celebration |
| `toggleAnswer(slideId, player)` | Awards, or corrects the award that holds |
| `clearScores()` | Takes everything back |

```dart
final answer = Answer(question: "capital", player: "blue");
final demo = sequence([
  reveal(),
  awardAnswer(answer, landing: cue(bell)),
  standings(),
]);
```

Celebrations are independent. Three quick awards show three, each at its own
progress, and correcting one leaves the others. `landing` starts when the
card lands, at the point named `land`; a correction before that moment
cancels it too. Cancelling the script of an award keeps the points.

`quizScores` is the signal the scores live in, so a rule can follow them:

```dart
music.bind((read) => read(quizScores).totalOf(red) >= 10 ? victory : calm);
```

Going back, jumping and seeking restore the picture and never the scores: an
accepted award stays, and a corrected one stays gone.

These scripts need the `ScoreKeeper` of the deck attached to the signals they
play on. For a player of your own, such as in a test:

```dart
final keeper = ScoreKeeper(players: players, slides: slides);
final detach = keeper.attach(signals);
```

## Your own celebration

`Quiz(celebration: (context, celebration, progress) => ...)` replaces the
card. `progress` runs from 0 to 1. The builder is called for every
celebration that plays, each in a layer over the whole slide, so leave the
rest of the slide clear when several should show at once.

For a portrait inside a slide, a `ConsumerWidget` can read
`QuizCelebrations.progressOf(context, ref, award.id)`. It gives the
progress of that award or null when it has finished or been corrected.
Use it to draw the motion directly. The same code then follows a parked
visit and the playhead of a recorded take. A deck can hide the default
card with `celebration: (_, _, _) => const SizedBox.shrink()`.

## The scores file

By default every change is written at once to `scores/<deck title>.json` in Presentor's
settings folder. Set `Quiz.memory` to choose
where scores go. `ScoreMemory.file(path)` picks another file and
`ScoreMemory.none` keeps nothing between shows.

- **Older files** hold names per slide, without points. When a deck opens
  one, each mark becomes an award for what its question is worth at that
  moment, and the old file is kept beside the new one, with `.old` after its
  name.
- **A new id for a player, slide or question** needs the old one next to it:

  ```dart
  Player("Red", id: "red", formerIds: {"Red team"}, color: ...)
  QuizQuestion("capital", formerIds: {"Slide 4"})
  ```

- **Marks that fit nothing** are printed when the deck opens and kept in the
  file. They count once a `formerIds` names them.
- **A file that is broken or from a newer Presentor** reads as no scores, and
  is kept with `.old` after its name before anything is written.
