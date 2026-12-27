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

Studio is the sound and timing editor. Install FFmpeg with ffprobe to edit audio or export films. To keep talks in Git, install Git LFS even if you have no audio yet. For browser builds check the web target too. No phone SDK is needed.

## 2. Install the command

```sh
dart install presentor_cli
presentor --version
```

Run the same install command to update. The 1.0 command in the old pub cache forwards to the installed program. If `presentor --version` still shows an older release, put the new directory first on `PATH`.

| System | Directory to add if `presentor` is missing |
| --- | --- |
| macOS | `"$HOME/Library/Application Support/Dart/install/bin"` |
| Linux | `$HOME/.local/state/Dart/install/bin` |
| Windows | `%LOCALAPPDATA%\Dart\install\bin` |

After changing `PATH`, reopen the shell. Run `presentor help` to check the installation.

## 3. Make the folder

Choose where to keep talks and a name for the first one. Use lower case letters, digits and underscores, starting with a letter. From the parent directory run the following for a new or empty `Talks` folder.

```sh
presentor create Talks --talk relay
cd Talks
presentor doctor
presentor deck check relay
```

The first check builds the talks and may take a few minutes. Follow any reported fix and repeat the check.

After `git init` or in a new trusted clone, run `presentor setup sync` once to configure Git LFS and Studio merges. To add a talk to an existing folder run `presentor add weather`.

## 4. Choose a look

1. Run `presentor run`. If Flutter asks for a device, add `-d macos`, `-d windows` or `-d linux`.
2. Choose a talk and open **Style**. Compare the selected slide in light and dark.
3. Press **Save**. This updates the talk's style if it has one. Otherwise it updates the folder style.
4. Run `presentor generate` and restart the launcher.

For brand colours use the `style` skill.

Use `presentor run relay` to open the talk directly. Press Right to advance and P for notes. See [the first slide](doc/guide.md#your-first-slide).

## 5. Bring your material

Give your agent the audience, time limit and source. Start in the talks folder. Presentor installs skills there to guide your agent. Use `talk` to plan from notes or `powerpoint` to use a `.pptx` as a source. The latter rebuilds the story with you. It does not import or export a PowerPoint file.
