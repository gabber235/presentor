# Set up Presentor

Run the commands below yourself or give this page to a coding agent. A talk runs code with your account's permissions. Use a new folder or a [trusted project](SECURITY.md).

## 1. Check the tools

```sh
flutter --version
flutter doctor
```

Use [Flutter](https://docs.flutter.dev/get-started/install) 3.50 or newer. Presentor checks the 3.50 stable line. Newer releases can change Flutter's experimental window support. Check the project's SDK pin before changing an existing installation.

Fix the Flutter and desktop entries for your computer.

| System | Desktop tools |
| --- | --- |
| macOS | Xcode and its command line tools. Follow Flutter's prompts for the licence and plugin tools. |
| Windows | Visual Studio with the **Desktop development with C++** workload |
| Linux | Clang, CMake, Ninja, pkg-config, GTK 3 and C++ development files. For video add [GStreamer](doc/video.md). |

For Studio audio and film export install FFmpeg with ffprobe. Use Git LFS when keeping audio in Git. For browser builds check the web target too. No phone SDK is needed.

## 2. Install the command

```sh
dart pub global activate presentor_cli
presentor --version
```

If the command is missing, add the directory printed by Dart to `PATH` and reopen the shell. The default is `$HOME/.pub-cache/bin` on macOS or Linux and `%LOCALAPPDATA%\Pub\Cache\bin` on Windows.

## 3. Make the folder

Choose where to keep talks and a name for the first one. Use lower case letters, digits and underscores, starting with a letter. From the parent directory run the following for a new or empty `Talks` folder.

```sh
presentor create Talks --talk relay
cd Talks
presentor doctor
presentor deck check relay
```

The first check builds the talks and may take a few minutes. Follow any reported fix and repeat the check. For a trusted Git clone run `presentor setup sync` once to configure Studio merges. In an existing talks folder add another talk with `presentor add weather`.

## 4. Choose a look

Run `presentor run`. If Flutter asks for a device, add `-d macos`, `-d windows` or `-d linux`. Choose a talk and open **Style**. Compare the same slide in light and dark. Save a choice, run `presentor generate` and restart. For brand colours use the `style` skill.

Use `presentor run relay` to open the talk directly. Press Right to advance and P for notes. See [the first slide](doc/guide.md#your-first-slide).

## 5. Bring your material

Give your agent the audience, time limit and source. Start in the talks folder so it sees the new skills. Use `talk` to plan from notes or `powerpoint` to use a `.pptx` as a source. The latter rebuilds the story with you. It does not import or export a PowerPoint file.
