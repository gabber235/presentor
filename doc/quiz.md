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

The [two round deck](../example/quiz_night.dart) includes [music](../example/round.wav), covered answers, a private scoring panel and a final scoreboard. You can play it with two teams straight away.

Start in a talks folder without a `quiz_night` talk. Run these commands once in Bash or Zsh. They replace only the new starter slide.

```sh
presentor add quiz_night
dart pub unpack presentor --no-resolve --output build/quiz
cp build/quiz/presentor-*/example/quiz_night.dart talks/quiz_night/lib/quiz_night.dart
presentor sounds add - build/quiz/presentor-*/example/round.wav source=Presentor license=MIT author=Presentor name=round
presentor deck check quiz_night --theme both
presentor run quiz_night
```

The check shows `000` over the first answer to keep it hidden. For a private preview run `presentor deck check quiz_night --reveal`.

In PowerShell use `Copy-Item` in place of `cp` and replace `presentor-*` in both paths with the folder name printed by `unpack`. The original loop lasts four seconds. Keep the [licence](../LICENSE) with the example when sharing it.

1. Press **P** for your panel. If sound is off, press **A**. If the music lane is muted, press **U**.
2. Press **Shift + H** twice to unlock. Ask the question. Press Next to stop the music and reveal the answer. Once it lands, mark each team that got it right.
3. Repeat for the next round. Check the totals on the last slide. Go back, correct one mark, then press **R**. The correction stays.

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

On desktop the default file is `scores/<title>_<hash>.json` in the settings folder. Presentor keeps up to 40 characters of the title, replacing spaces and punctuation with underscores. It appends 16 hex digits from a hash of the full title. Keep the title stable. The web and Flutter tests have no default score file.

On a rename give the player or question its previous ids in `formerIds`. Unmatched marks remain in the file. A legacy mark gets the question's current points.

If the presenter view says **Scores are not saved**, keep the window open. Check disk space and permissions. The next score change retries the save. Before replacing an older or unreadable file, Presentor sets it aside as `.old` or `.old2` and so on. If that fails, the original stays untouched.
