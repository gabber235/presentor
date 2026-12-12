# Set up Presentor

These steps are for a coding agent (Claude Code, Codex, Gemini, Cursor or any other) that a person asked to set up Presentor for them. Do the work yourself; ask the person only where a step says so.

Presentor makes talks where every slide is Flutter code, animated step by step with the words the presenter says. A talks folder holds the talks, a launcher app that runs them, and skills that teach you to plan and build them.

The person is semi technical. Talk to them in plain words, run every command yourself, and show them only what they need to decide or see.

## 1. Check Flutter

Run:

```sh
flutter --version
```

Presentor needs Flutter 3.50.0 or newer.

- **Flutter is there and new enough**: go on.
- **Flutter is older**: run `flutter upgrade`, then check again.
- **No Flutter**: tell the person Presentor needs Flutter, then help them install it with the official guide for their system: https://docs.flutter.dev/get-started/install (pick their operating system, and desktop as the target: macOS, Windows or Linux). Do what you can for them (on macOS with Homebrew, `brew install --cask flutter` works); steps that need an installer or a password are theirs. Afterwards open a new shell so the new `PATH` is read.

Then run:

```sh
flutter doctor
```

The person needs the **Flutter** line and the line for their own desktop (Xcode on macOS, Visual Studio on Windows, the Linux toolchain on Linux) to be green. Android, iOS and Chrome do not matter. Fix what `flutter doctor` asks for those two lines, and run it again until they pass.

## 2. Install the `presentor` command

Until Presentor 0.1.0 is on pub.dev, install it from git:

```sh
dart pub global activate --source git https://github.com/gabber235/presentor --git-path packages/presentor_cli
```

Once it is published:

```sh
dart pub global activate presentor_cli
```

Then check:

```sh
presentor help
```

When the shell says `presentor` is not found, add the pub cache to the `PATH` as the activate command printed: `$HOME/.pub-cache/bin` on macOS and Linux (in `~/.zshrc` or `~/.bashrc`), `%LOCALAPPDATA%\Pub\Cache\bin` on Windows (in the user's environment variables). Open a new shell and check again.

## 3. Ask the person two things

Ask in one message:

1. **Where the folder goes and its name**, such as `~/Talks`. Suggest `Talks` in their home folder.
2. **Whether they already have a talk in mind**: its topic, and any material (slides, notes, a paper, a link). It is fine to have none yet.

Do not ask which coding agent they use; `presentor create` writes skills for every common agent.

## 4. Make the talks folder

Pick a short package name for the first talk: lower case letters, digits and underscores, starting with a letter, from the topic (such as `ocean_plastic`), or `my_talk` without one. Then run, with the path the person chose (the folder must be new or empty):

```sh
presentor create ~/Talks --talk my_talk --framework-git https://github.com/gabber235/presentor
```

Leave out `--framework-git ...` once Presentor 0.1.0 is on pub.dev; without it the folder uses the published packages. The command takes a few minutes: it makes the launcher app, gets the packages and writes the skills and `AGENTS.md` for the agents.

When it ends, go into the folder and check it:

```sh
cd ~/Talks
presentor doctor
```

Every line should be ok. For a problem, apply the fix it prints and run it again.

## 5. Let the person choose a look

Never pick the look for them. First ask one question:

> Would you like one of the ready made looks, or a look of your own, for example in your brand colours?

### A ready made look

Open the launcher on their desktop (`macos`, `windows` or `linux`, whichever they are on), from the talks folder and without a talk name, so it opens on the list of talks where the Style button is (`presentor create` suggests `presentor run <talk>`, which skips that list):

```sh
presentor run -d macos
```

The first build takes a few minutes. It opens in a window of its own and keeps running; run it in the background when your shell would wait for it. Tell the person:

> The launcher is open. Pick your talk, then press **Style** under the preview. It shows your slides in every colour set, light and dark, on a sky gradient or plain paper. Click the one you like; it is saved. Then close the launcher.

When they cannot run a desktop app, ask instead: which colours (`sky`, `ocean`, `ember` or `graphite`) on which background (`sky`, a soft gradient, or `paper`, plain). Write the answer into the root `pubspec.yaml`:

```yaml
presentor:
  style:
    colors: ocean
    background: sky
```

Then run `presentor generate`.

### A look of their own

Ask where the colours come from: hex values, a logo file, a website, or a few words ("dark green and gold"). Take up to five colours from it; the first fills the title slide behind white text, so it should be a strong, deep colour. Pick the ready made look to start from whose dark slides suit the colours (`graphite` is the most neutral), and write the colours into the root `pubspec.yaml`, each in quotes:

```yaml
presentor:
  style:
    colors:
      from: graphite
      shapes: ["#0B5FFF", "#FFB020", "#12B886", "#7C4DFF", "#FF6B3D"]
      ink: "#101828"     # optional: the text colour
    background: sky
```

Run `presentor generate`. When it warns about contrast, a colour makes text hard to read: choose a deeper or lighter shade and run it again. Then show the result: open the launcher as above, or shoot slides with `presentor deck shoot <talk> --slide 1 --theme both` and show the pictures. Ask what they would change and repeat until they like it. The `style` skill explains every key.

## 6. Plan the first talk

Hand over to the `talk` skill, which now sits in the folder for your agent (such as `.claude/skills/talk/` or `.agents/skills/talk/`). When your agent loads skills only at the start of a session, tell the person to start a new session in the talks folder and say "let's plan my talk about ..." there.

With a topic in mind, start its first phase, the brief. Without one, ask what they want to talk about, and for whom.

## When something fails

- **Inside the talks folder**: run `presentor doctor` and apply the fixes it prints.
- **`presentor create` stops halfway**: read its error, fix the cause, delete the half made folder and run it again (it only makes an empty or new folder).
- **Packages fail to resolve**: check `flutter --version` is 3.50.0 or newer, then run `flutter pub get` in the talks folder.
- **`presentor run` asks which device**: pass the desktop with `-d macos`, `-d windows` or `-d linux`.
- **The launcher fails to build**: run `flutter doctor` and fix the line for the desktop.

Tell the person what went wrong in plain words and what you did about it.
