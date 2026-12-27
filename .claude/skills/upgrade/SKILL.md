---
name: upgrade
description: Update a Presentor talks folder, read release notes or resolve .presentor-new files.
---

# Upgrade a talks folder

Run `presentor upgrade --check`. Report the installed and available versions. Proceed when the presenter asks for the update. Leave unrelated work in place. If it blocks the upgrade, ask before moving it.

1. List talks with `presentor talks`. Before updating, save `presentor deck list <talk>` and `presentor deck script <talk>` reports and each `rehearsals.json` outside build output.
2. To update the CLI run `dart install presentor_cli` and verify `presentor --version`. Run `presentor upgrade` from the folder root. Read each migration in order. For missed notes give the old version, for example `presentor upgrade --notes 0.1.3`.
3. Apply each change across all talks and shared packages. For conflicts or interrupted upgrades read [repair.md](repair.md).
4. Run `presentor setup sync` and `presentor doctor`. Analyze the workspace and run each talk's Flutter tests. Use `presentor` to check changed slides. Compare stages, notes, times and pictures with the saved versions.

Report changes, intentional differences and any remaining failures.
