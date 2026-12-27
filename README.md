# Presentor

Give a coding agent your notes, a paper or a PowerPoint file. Plan the story together, then build it as a Flutter presentation. Each click can move a diagram, reveal a result or start a question. Your talks stay in files you can edit and keep in Git.

## Start a talk

You need **Flutter 3.50 or newer** and desktop build tools. Use Xcode on macOS, Visual Studio with Desktop development with C++ on Windows, or the Flutter Linux toolchain with GTK development files. The first build can take several minutes.

We test Flutter 3.50. Presentor enables Flutter's experimental windowing support for the presenter view. Use FFmpeg with ffprobe for audio editing and films.

Give your agent this request.

```text
Set up Presentor using https://github.com/gabber235/presentor/blob/main/SETUP.md
Then help me plan a five minute talk from my notes.
```

Or follow [setup](SETUP.md) and [make your first slide](doc/guide.md#your-first-slide).

## Try a live show

* **Keep a diagram in view.** [Move the same object between slides](doc/actors.md) or [compare values in a chart](doc/charts.md).
* **Take a question.** Go back, explain an earlier step, then press R to resume at the exact moment you left. [Use a second screen for your notes](doc/presenter.md).
* **Host a quiz.** [Run two rounds](doc/quiz.md#quiz-night) with music, hidden answers and a private scoreboard. Correct a point without restarting.
* **Edit the sound.** In [Studio](doc/studio.md), trim a voice recording, line up an effect with a landing or [carry music across slides](doc/music.md).
* **Share the talk.** [Record a performance](doc/takes.md), cut a detour and export a film. You can also make a PDF handout, [build a desktop app](doc/standalone.md) or [publish a page of talks](doc/web.md).

[Watch a full research talk](https://youtu.be/3xwn3u7WIt4) · [Read the guide](doc/guide.md) · [Browse example decks](https://github.com/gabber235/presentor/tree/main/examples)

## Working with the code

The CLI installs skills for planning, PowerPoint sources, slide code, style and upgrades. A talks folder has a launcher and one Flutter package per talk. Run `presentor talks` to list them, `presentor add demo` to add one and `presentor deck check demo` to see every step.

Before opening a talk from someone else, read the [trust guidance](SECURITY.md). Presentor is open source under the [MIT licence](LICENSE). See [Contributing](CONTRIBUTING.md) to work on the framework.
