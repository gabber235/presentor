---
name: presentor
description: Build or check Presentor slides, charts, quizzes, actors, animations, live controls and presenter tools. Use Studio for sound, voice clips and timing. Record a performance, export a film or handout, or share a talk.
---

# Build a talk

For Studio requests go straight to [studio.md](studio.md). It covers `SoundKind`, `presentor sounds` and `presentor studio pin`.

1. For a new story use `talk` first. With Flutter and the CLI installed, run `presentor create Talks --talk relay` and open `Talks`. In an existing talks folder use `presentor talks`, then `presentor add relay` only if needed.
2. Edit `talks/relay/lib/relay.dart`. Keep its top level `relayDeck`, style import, colours and background. Replace the starter slides. Use the actual package and deck names from the talk's pubspec.
3. Find `presentor` in `.dart_tool/package_config.json`. Resolve `rootUri` relative to that file and treat it as a directory. Open `doc/guide.md` there, or `doc/quiz.md` for a quiz. See [recipes.md](recipes.md) for a first script, pictures and charts.
4. Run `flutter analyze` and the talk's `flutter test` in its package. From the root run `presentor deck check relay --theme both`. Read notes against the plan and inspect every changed picture. Fix an overlap. Mark it as meant only when the story needs it (`doc/checks.md`). Apply the `style` checklist.
5. For motion run `presentor deck lint relay --during` and `presentor deck shoot relay --every 250ms`. Inspect halfway and at rest. Explain each remaining finding. Check Back, R to resume and Shift + R to restart. Report anything you could not verify.

For bounds and clipping see `doc/checks.md`. Keep secrets covered. On a secret deck `deck probe` masks signal text unless you add `--reveal`. Numbers remain visible. For a private film get explicit approval and follow **Private film** in the installed `doc/takes.md`.
