import "dart:convert";
import "dart:io";

import "package:path/path.dart" as p;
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
