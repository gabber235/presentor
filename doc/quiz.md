# Run a quiz

Add `Quiz` to the deck and attach a question to a slide. Give each team a stable id.

```dart
import "package:flutter/widgets.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";

final deck = Deck(
  title: "Calendar quiz",
  extensions: const [
    Quiz(players: [
      Player("Red", id: "red", color: Color(0xFFB32C49)),
      Player("Blue", id: "blue", color: Color(0xFF2457A8)),
    ]),
  ],
  slides: [
    BigTextSlide(id: "weeks", text: "How many days in a week?")
        .withQuestion(const Question(points: 2)),
  ],
);
```

## Quiz night

The [complete two round deck](../example/quiz_night.dart) has a music loop, covered answers, a private scoring panel and a final scoreboard.

1. Run `presentor add quiz_night` in a talks folder. Copy the example over `talks/quiz_night/lib/quiz_night.dart`.
2. Use a WAV you may share. In the folder root run `presentor sounds add - round.wav source=original license=CC0-1.0 author=team name=round` **only if those credits and licence apply**. Otherwise substitute the actual values.
3. Run `presentor deck check quiz_night`. Then `presentor run quiz_night`. Press **P** for your panel and **A** for sound. Check that music is on with **U**.
4. For the real game press **Shift + H** twice to unlock. Ask the question. Press Next to stop the music and reveal the answer. After it lands, mark each team that got it right. Repeat for the next round.
5. Check the totals on the last slide. Go back, correct one mark, then press **R**. The correction stays.

## Scoring

* Press **1** to **9** on a question to toggle a player. On one screen use **Players** in the dock. **Standings** appears in presenter view unless `showsStandings: false`. Use `Scoreboard()` on a public slide.
* A digit without a player starts a slide number. Press **N** first to use any digit, then Enter. **Shift + Backspace** twice clears all scores.
* A custom slide uses `with QuestionSlide`. The slide id identifies the question unless you supply `QuizQuestion("week")`. A shared question counts once. Use `accepting` to delay marking until a reveal.
* A mark earns the points set at the time. `awardAnswer` awards once per answer. `correctAward` targets one award id. `toggleAnswer` changes the current mark. `clearScores()` resets the game. A correction cancels only that award's celebration and any pending landing cue.
* `landing: cue(const SoundTrack("bell"))` plays a library sound when the card lands. The quiz declares this direct cue for the launcher. `Scores.of(context)` exposes `ranking`, `awards` and `totalOf(player)`.

## Secrets

With `secrets: true`, each start is locked. Shift + H hides answers again. Use `Secret.text` for neutral words, `Secret.image` for a blurred picture or `Secret(child: ...)` for a block. Match the cover to a reveal with `shown` from 0 to 1, then to 2 for an exit. Put private speech in `ref.say(..., secret: true)`. See [preview rules](presenter.md#what-previews-may-show).

These controls prevent accidental spoilers. Anyone with the files can read the answers.

## Scores after a restart

A quiz starts fresh. Choose **Resume last scores** before the first point to recover the last game. For continuous play set `start: ScoreStart.lastScores`. Set `memory: ScoreMemory.none` to keep nothing or use `ScoreMemory.file(path)` for a chosen file.

By default scores live under `scores/<deck title>.json` in the settings folder. Keep the deck title stable. On a rename give the player or question its previous ids in `formerIds`. Unmatched marks remain in the file. A legacy mark gets the question's current points. Older or unreadable files are kept with an `.old` suffix when replaced.
