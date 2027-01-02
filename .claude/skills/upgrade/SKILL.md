---
name: upgrade
description: Use when `presentor upgrade --check` (or any presentor command) says a newer Presentor is out, when the presenter asks to update or upgrade Presentor, or when a talks folder holds `.presentor-new` files to merge.
---

# Upgrading a talks folder

`presentor upgrade` brings a talks folder to the latest Presentor: the packages, the launcher's runner files, these skills and the Presentor part of `AGENTS.md`. It does the mechanical part and prints notes for you; your part is to follow them and check that every talk still works.

## When

- **Start of a session**: run `presentor upgrade --check`. When it says a newer version is out or the folder was synced by an older `presentor`, tell the presenter in one line and upgrade once they agree.
- **The presenter asks** to update Presentor.
- **A `.presentor-new` file** sits in the folder from an earlier upgrade.

Upgrade on a clean state: when the folder is a git repository, commit or set aside open work first, so the upgrade is one change the presenter can look at or undo.

## Steps

1. **Update the command line when asked.** When `presentor upgrade` says a newer Presentor is out than the command, run the command it prints (`dart pub global activate presentor_cli`, or the git form the folder was set up with), then go on.
2. **Run `presentor upgrade`** in the talks folder and read all of its output.
3. **Do every migration note.** Under "Notes for your agent" it prints a `## Presentor <version>` part for each release the folder skipped, oldest first. Do each one in order, in every talk it applies to. When a note is unclear for this folder, ask the presenter before guessing.
4. **Merge every `.presentor-new` file.** The upgrade lists the files the folder changed; the new template waits next to each as `<file>.presentor-new`. For each:
   - compare the folder's file with the `.presentor-new` file;
   - start from the new template and carry over the folder's own changes that still make sense (for a skill, the presenter's additions; for a runner file, their settings);
   - write the result to the file itself and delete the `.presentor-new` file.
   An image (such as a launcher icon) cannot be merged: ask the presenter whether to keep the folder's own or take the new one, then delete the `.presentor-new` file.
   Never leave a `.presentor-new` file behind, and never throw away the presenter's changes without asking. Find any that remain with a search for files ending in `.presentor-new`.
5. **Run `presentor check`** and apply the fix of each problem with the folder until none is left. It looks at every talk too.
6. **Check every talk.** List them with `presentor list`. For each talk folder:
   - `flutter analyze` and `flutter test` in the talk's folder;
   - `presentor check <talk> --all` from the talks folder, and read each finding.
   Fix what the upgrade broke (renamed API, changed defaults) the way the notes and the `presentor` skill say. When golden images change, look at them before accepting them.
7. **Report to the presenter** in plain words: the version it went from and to, what changed for them, what you merged or fixed, and anything they should look at themselves (such as a slide that now looks different). Commit the upgrade as one change when the folder is a git repository and the presenter wants that.

## When it goes wrong

- **No network or pub.dev unreachable**: `presentor upgrade` keeps the current version. Say so and try later.
- **Packages fail to resolve**: run `flutter --version`; a new Presentor may need a newer Flutter (`flutter upgrade`).
- **A talk no longer builds and the fix is unclear**: report the error and the talk to the presenter, and leave the rest of the upgrade done. When the folder is a git repository, undoing the upgrade commit returns to the last working state.
