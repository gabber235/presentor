import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/create/folder_template.dart";
import "package:presentor_cli/src/create/framework_source.dart";
import "package:presentor_cli/src/create_command.dart";
import "package:presentor_cli/src/studio/studio_command.dart";
import "package:presentor_cli/src/studio/studio_files.dart";
import "package:presentor_cli/src/talks_folder.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/presentor_timing.dart";
import "package:sqlite3/sqlite3.dart";
import "package:test/test.dart";

const _timeline = <String, Object?>{
  "slides": [
    {
      "slide": 1,
      "id": "Launch",
      "stages": [
        {"key": "Launch/intro", "beats": <Object?>[]},
        {
          "key": "Launch/fall",
          "beats": [
            {"key": "Launch/fall/bounce#1/drop", "marks": <Object?>[]},
          ],
        },
      ],
    },
  ],
  "unreached": <String, Object?>{},
  "unreachedClips": <Object?>[],
};

/// A side of a merge: what it changes in the talk's studio file, and the
/// audio files it writes into the talk's audio folder first.
typedef _Side = ({
  void Function(StudioStore store) studio,
  Map<String, int> audio,
});

void main() {
  late Directory scratch;
  late String driver;

  setUpAll(() {
    scratch = Directory.systemTemp.createTempSync("clips_git");
    final script = p.join(scratch.path, "driver.sh");
    File(script).writeAsStringSync(
      r'root="$PWD"; cd "$1" && dart run bin/presentor.dart studio merge '
      r'"$root/$2" "$root/$3" "$root/$4" "$5"',
    );
    driver = "sh $script ${Directory.current.path}";
  });
  tearDownAll(() => scratch.deleteSync(recursive: true));

  late Directory root;
  late Talk talk;

  ProcessResult git(List<String> arguments) =>
      Process.runSync("git", arguments, workingDirectory: root.path);

  /// A tone of [hertz] for 400 ms as the audio file [name] of the talk.
  void tone(String name, int hertz) {
    final file = File(p.join(talk.package.path, "audio", name))
      ..parent.createSync(recursive: true);
    final made = Process.runSync("ffmpeg", [
      ...["-y", "-loglevel", "error", "-f", "lavfi"],
      ...["-i", "sine=frequency=$hertz:sample_rate=48000:duration=0.4"],
      file.path,
    ]);
    if (made.exitCode != 0) throw StateError("${made.stderr}");
  }

  void apply(_Side side) {
    for (final MapEntry(key: name, value: hertz) in side.audio.entries) {
      tone(name, hertz);
    }
    final store = StudioStore.create(talk.studioFile);
    try {
      side.studio(store);
    } finally {
      store.close();
    }
  }

  /// Commits [base], then [theirs] on a branch and [ours] on main, merges
  /// the branch, and returns what the merge printed.
  String merge(_Side base, _Side ours, _Side theirs) {
    root = Directory(p.join(scratch.path, "repo_${scratch.listSync().length}"))
      ..createSync();
    writeFiles(
      root.path,
      FolderTemplate(
        talk: "intro",
        framework: PathFramework("/src/presentor"),
      ).files,
    );
    talk = TalksFolder.read(root.path).talks.single;
    for (final arguments in [
      ["init", "-q", "-b", "main"],
      ["config", "user.email", "studio@example.com"],
      ["config", "user.name", "studio"],
      ["config", "merge.presentor-studio.driver", "$driver %O %A %B %P"],
    ]) {
      git(arguments);
    }
    File(p.join(root.path, ".gitattributes")).writeAsStringSync(
      "studio.db -text merge=presentor-studio\n*.wav -text\n",
    );
    apply(base);
    git(["add", "."]);
    git(["commit", "-qm", "base"]);
    git(["checkout", "-qb", "theirs"]);
    apply(theirs);
    git(["add", "-A"]);
    git(["commit", "-qm", "theirs"]);
    git(["checkout", "-q", "main"]);
    apply(ours);
    git(["add", "-A"]);
    git(["commit", "-qm", "ours"]);
    final merged = git(["merge", "theirs"]);
    expect(
      merged.exitCode,
      isNot(0),
      reason: "the merge should stop on a conflict: ${merged.stdout}",
    );
    return "${merged.stdout}${merged.stderr}";
  }

  /// The commands the merge printed for [side], `take theirs` or
  /// `keep ours`, in the order of its conflicts.
  List<String> printed(String output, String side) => [
    for (final line in LineSplitter.split(output))
      if (line.trim().startsWith("$side:"))
        line.trim().substring(side.length + 1).trim(),
  ];

  /// Runs [command] as printed, each part of an `&&` chain in turn:
  /// `presentor studio ...` in this process, with a timeline of
  /// [_timeline], and anything else in a shell in the repository. Fails
  /// the test when a part fails.
  Future<void> run(String command) async {
    final parts = command.split(" && ");
    if (parts.length > 1) {
      for (final part in parts) {
        await run(part);
      }
      return;
    }
    final words = _argv(command);
    if (words.take(2).join(" ") != "presentor studio") {
      final result = Process.runSync("/bin/sh", [
        "-c",
        command,
      ], workingDirectory: root.path);
      expect(result.exitCode, 0, reason: "$command: ${result.stderr}");
      return;
    }
    exitCode = 0;
    final previous = Directory.current;
    Directory.current = root;
    try {
      await runStudio(
        words.skip(2).toList(),
        folder: TalksFolder.read(root.path),
        timeline: (_) async {
          final out = Directory(p.join(scratch.path, "timeline"))
            ..createSync(recursive: true);
          File(
            p.join(out.path, "report.json"),
          ).writeAsStringSync(jsonEncode(_timeline));
          File(p.join(out.path, "report.txt")).writeAsStringSync("timeline\n");
          return out;
        },
      );
    } finally {
      Directory.current = previous;
    }
    expect(exitCode, 0, reason: "$command should run as printed");
    exitCode = 0;
  }

  /// Runs every command the merge printed for [side], then checks that no
  /// conflict is left in the file, nor an unmerged path in git once the
  /// studio file is added.
  Future<void> resolveAll(String output, String side) async {
    final commands = printed(output, side);
    expect(commands, isNotEmpty, reason: "the merge should print $side");
    for (final command in commands) {
      expect(
        command,
        isNot(contains("sqlite3")),
        reason: "no printed command should edit the file by hand",
      );
      await run(command);
    }
    expect(
      talk.readStudio((store) => store.conflicts),
      isEmpty,
      reason: "running every $side command should resolve every conflict",
    );
    git(["add", "--", talk.studioFile]);
    expect(
      "${git(["diff", "--name-only", "--diff-filter=U"]).stdout}".trim(),
      isEmpty,
      reason: "nothing should be left unmerged in git after $side",
    );
  }

  StudioSound sound(String name) =>
      StudioSound(file: "audio/$name", length: 400.ms);

  StudioClip tick(StudioSound sound, {double gain = 0, Duration? offset}) =>
      StudioClip(
        id: "tick",
        track: ClipTrack.sound,
        key: "Launch/fall/bounce/drop",
        sound: sound,
        gain: gain,
        offset: offset ?? Duration.zero,
      );

  StudioClip voice(StudioSound sound) =>
      StudioClip(track: ClipTrack.voice, key: "Launch/intro", sound: sound);

  _Side side(
    void Function(StudioStore store) studio, [
    Map<String, int>? audio,
  ]) => (studio: studio, audio: audio ?? const {});

  final unchanged = side((_) {});

  final withTick = side(
    (store) =>
        store.putClips([tick(sound("tick.wav"))], sounds: [sound("tick.wav")]),
    {"tick.wav": 1000},
  );

  group("every printed conflict command resolves its conflict when run", () {
    for (final pick in ["take theirs", "keep ours"]) {
      test("a setting both sides changed: $pick", () async {
        final output = merge(
          side(
            (store) =>
                store.write({StudioSetting.hold.on("Launch/intro"): 1.seconds}),
          ),
          side(
            (store) =>
                store.write({StudioSetting.hold.on("Launch/intro"): 2.seconds}),
          ),
          side((store) => store.unset([("Launch/intro", StudioSetting.hold)])),
        );

        await resolveAll(output, pick);

        expect(
          talk.readStudio(
            (store) => store.settings.valueOf<Duration>(
              StudioSetting.hold,
              "Launch/intro",
            ),
          ),
          pick == "take theirs" ? isNull : 2.seconds,
          reason: "the file should hold the side $pick chose",
        );
      }, timeout: Timeout(2.minutes));

      test("a clip's gain both sides changed: $pick", () async {
        final output = merge(
          withTick,
          side((store) => store.putClips([tick(sound("tick.wav"), gain: -3)])),
          side((store) => store.putClips([tick(sound("tick.wav"), gain: -9)])),
        );

        await resolveAll(output, pick);

        expect(
          talk.readStudio((store) => store.clips.single.gain),
          pick == "take theirs" ? -9.0 : -3.0,
          reason: "the clip should have the gain of the side $pick chose",
        );
      }, timeout: Timeout(2.minutes));

      for (final removed in ["ours", "theirs"]) {
        test("a clip $removed removed, with its audio, and the other side "
            "changed: $pick", () async {
          final removal = side((store) {
            for (final file in store.removeClips(["tick"])) {
              File(p.join(talk.package.path, file)).deleteSync();
            }
          });
          final change = side(
            (store) => store.putClips([
              tick(sound("tick.wav"), gain: -9, offset: -40.ms),
            ]),
          );
          final output = removed == "ours"
              ? merge(withTick, removal, change)
              : merge(withTick, change, removal);

          await resolveAll(output, pick);

          final kept = (pick == "take theirs") == (removed == "ours");
          expect(
            talk.readStudio(
              (store) => [
                for (final clip in store.clips)
                  (clip.id, clip.gain, clip.offset, clip.sound.length),
              ],
            ),
            kept ? [("tick", -9.0, -40.ms, 400.ms)] : isEmpty,
            reason: "the clip should be back as changed, or stay removed",
          );
          expect(
            File(p.join(talk.package.path, "audio", "tick.wav")).existsSync(),
            kept,
            reason: "the clip's audio should come back with it",
          );
        }, timeout: Timeout(2.minutes));
      }

      test("two branches voicing one stage conflict: $pick", () async {
        final output = merge(
          unchanged,
          side(
            (store) => store.putClips(
              [voice(sound("ours.wav"))],
              sounds: [sound("ours.wav")],
            ),
            {"ours.wav": 440},
          ),
          side(
            (store) => store.putClips(
              [voice(sound("theirs.wav"))],
              sounds: [sound("theirs.wav")],
            ),
            {"theirs.wav": 660},
          ),
        );

        expect(
          output,
          contains("clips Launch/intro"),
          reason: "two voices on one stage should be one conflict on its voice",
        );
        await resolveAll(output, pick);

        final kept = pick == "take theirs" ? "theirs" : "ours";
        expect(
          talk.readStudio(
            (store) => [
              for (final clip in store.clips) (clip.id, clip.sound.file),
            ],
          ),
          [("Launch/intro", "audio/$kept.wav")],
          reason: "the stage should keep one voice, the one $pick chose",
        );
      }, timeout: Timeout(2.minutes));

      test("one audio file both sides recorded differently: $pick", () async {
        final short = StudioSound(file: "audio/take.wav", length: 300.ms);
        final output = merge(
          unchanged,
          side((store) => store.putClips([voice(short)], sounds: [short]), {
            "take.wav": 440,
          }),
          side(
            (store) =>
                store.putClips([voice(short)], sounds: [sound("take.wav")]),
            {"take.wav": 660},
          ),
        );

        await resolveAll(output, pick);

        expect(
          talk.readStudio(
            (store) => store.sounds["audio/take.wav"]?.length.inMilliseconds,
          ),
          closeTo(400, 5),
          reason:
              "the sound should be measured again from the audio $pick took",
        );
      }, timeout: Timeout(2.minutes));

      test("a schema both sides changed: $pick", () async {
        void index(String column) {
          sqlite3.open(talk.studioFile)
            ..execute("CREATE INDEX by_hand ON settings ($column)")
            ..close();
        }

        final output = merge(
          unchanged,
          side((_) => index("key")),
          side((_) => index("setting")),
        );

        await resolveAll(output, pick);
      }, timeout: Timeout(2.minutes));
    }
  });
}

/// The arguments a POSIX shell splits [command] into, without running it.
List<String> _argv(String command) {
  final result = Process.runSync("/bin/sh", [
    "-c",
    "set -- $command; for a; do printf '%s\\0' \"\$a\"; done",
  ]);
  final out = result.stdout as String;
  return out.split("\u0000")..removeLast();
}
