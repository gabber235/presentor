import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
import "package:presentor_cli/src/command_exception.dart";
import "package:presentor_cli/src/setup/managed_files.dart";
import "package:test/test.dart";

void main() {
  group("decideManaged", () {
    const old = "old";
    const fresh = "new";
    const mine = "mine";

    test("writes a missing file", () {
      final decision = decideManaged(
        template: fresh,
        current: null,
        record: const ManagedRecord.fresh(old),
        proposalExists: false,
      );
      expect(
        decision.outcome,
        ManagedOutcome.created,
        reason: "a missing managed file is written from the template",
      );
      expect(
        decision.record,
        const ManagedRecord.fresh(fresh),
        reason: "the record follows what was written",
      );
    });

    test("leaves a file that equals the template", () {
      expect(
        decideManaged(
          template: fresh,
          current: fresh,
          record: null,
          proposalExists: false,
        ).outcome,
        ManagedOutcome.current,
        reason: "content equal to the template needs nothing, record or not",
      );
    });

    test("replaces an untouched file silently", () {
      final decision = decideManaged(
        template: fresh,
        current: old,
        record: const ManagedRecord.fresh(old),
        proposalExists: false,
      );
      expect(
        decision.outcome,
        ManagedOutcome.replaced,
        reason: "content still matching its recorded hash is Presentor's own",
      );
      expect(
        decision.record,
        const ManagedRecord.fresh(fresh),
        reason: "the record moves to the new template",
      );
    });

    test("proposes a merge for a changed file when the template moved", () {
      final decision = decideManaged(
        template: fresh,
        current: mine,
        record: const ManagedRecord.fresh(old),
        proposalExists: false,
      );
      expect(
        decision.outcome,
        ManagedOutcome.needsMerge,
        reason: "a changed file is never overwritten",
      );
      expect(
        decision.record,
        const ManagedRecord(written: old, template: old, proposed: fresh),
        reason: "the record remembers which template waits in the proposal",
      );
    });

    test("keeps a changed file quietly when the template did not move", () {
      expect(
        decideManaged(
          template: old,
          current: mine,
          record: const ManagedRecord.fresh(old),
          proposalExists: false,
        ).outcome,
        ManagedOutcome.customised,
        reason: "with nothing new to merge the change is simply kept",
      );
    });

    test("takes a deleted proposal as merged", () {
      final decision = decideManaged(
        template: fresh,
        current: mine,
        record: const ManagedRecord(
          written: old,
          template: old,
          proposed: fresh,
        ),
        proposalExists: false,
      );
      expect(
        decision.outcome,
        ManagedOutcome.customised,
        reason: "once the proposal is gone the file is based on it",
      );
      expect(
        decision.record,
        const ManagedRecord(written: old, template: fresh),
        reason: "the merged template becomes the file's base",
      );
    });

    test("keeps proposing while the proposal waits", () {
      expect(
        decideManaged(
          template: fresh,
          current: mine,
          record: const ManagedRecord(
            written: old,
            template: old,
            proposed: fresh,
          ),
          proposalExists: true,
        ).outcome,
        ManagedOutcome.needsMerge,
        reason: "an open proposal is still to be merged",
      );
    });

    test("proposes for a file that predates the records", () {
      expect(
        decideManaged(
          template: fresh,
          current: mine,
          record: null,
          proposalExists: false,
        ).outcome,
        ManagedOutcome.needsMerge,
        reason: "without a record a differing file may hold changes",
      );
    });

    test("replaces stock content that predates the records", () {
      final decision = decideManaged(
        template: fresh,
        current: old,
        record: null,
        proposalExists: false,
        stock: {old},
      );
      expect(
        decision.outcome,
        ManagedOutcome.replaced,
        reason: "content flutter create made counts as untouched",
      );
      expect(
        decision.record,
        const ManagedRecord.fresh(fresh),
        reason: "the record follows the template written",
      );
    });

    test("removes an untouched file that left Presentor", () {
      expect(
        decideManaged(
          template: null,
          current: old,
          record: const ManagedRecord.fresh(old),
          proposalExists: false,
        ).outcome,
        ManagedOutcome.removed,
        reason: "a file Presentor wrote and nobody changed may go",
      );
    });

    test("keeps a changed file that left Presentor", () {
      final decision = decideManaged(
        template: null,
        current: mine,
        record: const ManagedRecord.fresh(old),
        proposalExists: false,
      );
      expect(
        decision.outcome,
        ManagedOutcome.released,
        reason: "a changed file is never deleted",
      );
      expect(
        decision.record,
        isNull,
        reason: "a released file is no longer tracked",
      );
    });
  });

  group("planManaged and applyManaged", () {
    late Directory root;

    setUp(() => root = Directory.systemTemp.createTempSync("managed_test"));
    tearDown(() => root.deleteSync(recursive: true));

    String read(String path) =>
        File(p.join(root.path, path)).readAsStringSync();
    void write(String path, String text) => File(p.join(root.path, path))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(text);
    bool exists(String path) => File(p.join(root.path, path)).existsSync();

    List<ManagedChange> sync(Map<String, String> templates) {
      final state = ManagedState.read(root.path);
      final changes = planManaged(
        root.path,
        templates.map((path, text) => MapEntry(path, utf8.encode(text))),
        state,
        owns: (path) => path.startsWith("app/"),
      );
      applyManaged(root.path, changes, state);
      state.write(root.path);
      return changes;
    }

    test("replaces untouched files and proposes for changed ones", () {
      sync({"app/a.txt": "a1", "app/b.txt": "b1"});
      write("app/b.txt", "b1 with my change");

      final changes = sync({"app/a.txt": "a2", "app/b.txt": "b2"});

      expect(
        {for (final change in changes) change.path: change.outcome},
        {
          "app/a.txt": ManagedOutcome.replaced,
          "app/b.txt": ManagedOutcome.needsMerge,
        },
        reason: "a.txt was untouched, b.txt was changed",
      );
      expect(read("app/a.txt"), "a2", reason: "untouched a.txt follows");
      expect(
        read("app/b.txt"),
        "b1 with my change",
        reason: "the changed b.txt is left alone",
      );
      expect(
        read("app/b.txt$proposalSuffix"),
        "b2",
        reason: "the new template waits next to the changed file",
      );

      File(p.join(root.path, "app/b.txt$proposalSuffix")).deleteSync();
      expect(
        sync({
          "app/a.txt": "a2",
          "app/b.txt": "b2",
        }).map((change) => change.outcome),
        [ManagedOutcome.current, ManagedOutcome.customised],
        reason: "after the merge nothing is proposed again",
      );
    });

    test("takes other line endings for no change, but not other bytes", () {
      sync({"app/a.txt": "one\ntwo\n", "app/b.bin": "one\u0000\ntwo\n"});
      write("app/a.txt", "one\r\ntwo\r\n");
      write("app/b.bin", "one\u0000\r\ntwo\n");
      expect(
        {
          for (final change in sync({
            "app/a.txt": "three\n",
            "app/b.bin": "three\n",
          }))
            change.path: change.outcome,
        },
        {
          "app/a.txt": ManagedOutcome.replaced,
          "app/b.bin": ManagedOutcome.needsMerge,
        },
        reason: "git writes a text with the line endings of the system",
      );
    });

    test("removes files that left the group, but only its own", () {
      sync({"app/a.txt": "a1", "app/gone.txt": "g1"});
      ManagedState.read(root.path)
        ..files["other/x.txt"] = const ManagedRecord.fresh("x")
        ..write(root.path);

      sync({"app/a.txt": "a1"});

      expect(
        exists("app/gone.txt"),
        isFalse,
        reason: "an untouched file no longer in the templates is removed",
      );
      expect(
        ManagedState.read(root.path).files.keys,
        containsAll(["app/a.txt", "other/x.txt"]),
        reason: "records outside the group are not this sync's to drop",
      );
    });

    for (final path in [
      "app/../../outside.txt",
      "app/./../../outside.txt",
      "/outside.txt",
      r"app\..\..\outside.txt",
      r"app/..\..\outside.txt",
      "C:/outside.txt",
      r"C:\outside.txt",
      r"\\server\share\outside.txt",
      "app/.. /.. /outside.txt",
      "app//outside.txt",
      "app/a.txt:hidden",
      "app/",
      "",
    ]) {
      test('a list that names "$path" is refused whole', () {
        final folder = Directory(p.join(root.path, "a", "b"))
          ..createSync(recursive: true);
        final outside = File(p.join(root.path, "outside.txt"))
          ..writeAsStringSync("o1");
        final gone = File(p.join(folder.path, "app", "gone.txt"))
          ..createSync(recursive: true)
          ..writeAsStringSync("g1");
        ManagedState(
          files: {
            "app/gone.txt": ManagedRecord.fresh(hashOf(utf8.encode("g1"))),
            path: ManagedRecord.fresh(hashOf(utf8.encode("o1"))),
          },
        ).write(folder.path);

        expect(
          () => ManagedState.read(folder.path),
          throwsA(
            isA<CommandException>().having(
              (error) => error.message,
              "message",
              contains("managed.json"),
            ),
          ),
          reason: "a copied list must not say which files to delete elsewhere",
        );
        expect(
          [outside.existsSync(), gone.existsSync()],
          [true, true],
          reason: "nothing of a list that is refused is carried out",
        );
      });
    }

    test("a folder that links out of the talks folder is refused whole", () {
      final outside = Directory.systemTemp.createTempSync("outside");
      addTearDown(() => outside.deleteSync(recursive: true));
      final theirs = File(p.join(outside.path, "deep", "x.txt"))
        ..createSync(recursive: true)
        ..writeAsStringSync("x1");
      final proposal = File("${theirs.path}$proposalSuffix")
        ..writeAsStringSync("mine");
      sync({"app/a.txt": "a1"});
      Link(p.join(root.path, "app", "linked")).createSync(outside.path);
      ManagedState.read(root.path)
        ..files["app/linked/deep/x.txt"] = ManagedRecord.fresh(
          hashOf(utf8.encode("x1")),
        )
        ..write(root.path);

      expect(
        () => sync({"app/a.txt": "a2"}),
        throwsA(
          isA<CommandException>().having(
            (error) => error.message,
            "message",
            contains(p.join("app", "linked")),
          ),
        ),
        reason: "the link should be named, for a person to take it away",
      );
      expect(
        [theirs.existsSync(), proposal.existsSync(), read("app/a.txt")],
        [true, true, "a1"],
        reason: "every place is looked at before the first file changes",
      );
    });

    test("a folder that links to another one in the talks folder is fine", () {
      Directory(p.join(root.path, "shared")).createSync();
      Link(p.join(root.path, "app")).createSync("shared");
      sync({"app/a.txt": "a1"});
      expect(
        read("shared/a.txt"),
        "a1",
        reason: "two agents may share one folder with skills",
      );
    });

    test("a managed file that is a link is let go of, not its target", () {
      final outside = Directory.systemTemp.createTempSync("outside");
      addTearDown(() => outside.deleteSync(recursive: true));
      final target = File(p.join(outside.path, "x.txt"))
        ..writeAsStringSync("a1");
      sync({"app/a.txt": "a1"});
      File(p.join(root.path, "app", "a.txt")).deleteSync();
      Link(p.join(root.path, "app", "a.txt")).createSync(target.path);
      sync({});
      expect(
        [exists("app/a.txt"), target.existsSync()],
        [false, true],
        reason: "only what is in the talks folder is Presentor's to remove",
      );
    });

    for (final (name, end) in [("Unix", "\n"), ("Windows", "\r\n")]) {
      test("a sync keeps other lines of its .gitignore with $name ends", () {
        const ignore = "$stateFolder/.gitignore";
        final own = "# Mine$end/private/${end}notes.txt";
        write(ignore, own);
        for (var turn = 0; turn < 2; turn++) {
          sync({"app/a.txt": "a1"});
          expect(
            read(ignore),
            "$own${end}update-check.json$end",
            reason: "what the person hides from git should stay hidden",
          );
        }
      });
    }

    test("the state survives a round trip through managed.json", () {
      ManagedState(
        version: "0.1.0",
        agents: {"codex", "claude"},
        files: {
          "a": const ManagedRecord(written: "1", template: "2", proposed: "3"),
          "b": const ManagedRecord.fresh("4"),
        },
      ).write(root.path);
      final state = ManagedState.read(root.path);
      expect(state.version, "0.1.0", reason: "the version is kept");
      expect(state.agents, {"claude", "codex"}, reason: "agents are kept");
      expect(state.files, {
        "a": const ManagedRecord(written: "1", template: "2", proposed: "3"),
        "b": const ManagedRecord.fresh("4"),
      }, reason: "every record comes back as written");
      expect(
        read("$stateFolder/.gitignore"),
        contains("update-check.json"),
        reason: "the update cache stays out of version control",
      );
    });
  });
}
