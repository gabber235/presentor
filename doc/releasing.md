# Releasing

Presentor's four packages (`presentor`, `presentor_cli`, `presentor_launcher` and `presentor_test`) are released together with one version number. Releases are made from the conventional commits on `main`.

## The normal flow

1. Commits land on `main`. `feat` and `fix` commits, and any commit with `!` or a `BREAKING CHANGE:` footer, count for a release; `docs`, `test`, `ci`, `chore` and `refactor` do not.
2. [release-please](https://github.com/googleapis/release-please) (`.github/workflows/release-please.yml`) keeps one pull request open, named `chore: release main`. It sets the next version in every `pubspec.yaml`, in the dependency constraints between the packages and in `cliVersion`, and adds the notes to each package's `CHANGELOG.md`. Before 1.0.0 a breaking change raises the minor version, and anything else the patch version.
3. Every release ships upgrade notes for agents in `packages/presentor_cli/migrations/<version>.md`, and a test fails while they are missing. When the release pull request has none for its version, the workflow's `notes` job adds an empty file and the regenerated bundle to it, so nothing needs doing for a release without notes. When a version does need notes, write them on `main` before merging (then run `dart run tool/bundle.dart` in `packages/presentor_cli`) and commit them as `docs(cli): ...`; release-please refreshes its pull request and the job leaves it alone.
4. Merge the release pull request. release-please tags each package (`presentor-v0.2.0`, `presentor_cli-v0.2.0`, and so on) and makes its GitHub release.
5. Each tag starts `.github/workflows/publish.yml`, which publishes that one package to pub.dev. It checks that the tag matches the pubspec and runs a dry run that fails on any warning. `presentor_launcher` and `presentor_test` wait (up to 45 minutes) until pub.dev lists the version of `presentor` and `presentor_cli` they need. A version already on pub.dev is skipped, so a run can be repeated safely.

## One-time setup

### A token for release-please

Tags made with the default `GITHUB_TOKEN` start no other workflow, so without a token of its own the tags would not publish anything and CI would not run on the release pull request.

1. GitHub → Settings → Developer settings → Fine-grained tokens → Generate new token.
2. Resource owner: the owner of `gabber235/presentor`; Repository access: only `gabber235/presentor`.
3. Repository permissions: **Contents** read and write, **Pull requests** read and write.
4. In the repository: Settings → Secrets and variables → Actions → New repository secret, named `RELEASE_PLEASE_TOKEN`.

The token expires; renew it and replace the secret before it does. While the secret is missing the workflow falls back to `GITHUB_TOKEN`: it still makes the pull request and the tags, but nothing publishes by itself.

### The first release, 0.1.0, by hand

pub.dev can only turn on automated publishing for a package that exists, so 0.1.0 is published from a local checkout. `release-please-config.json` holds a `bootstrap-sha`, so release-please proposes nothing before the 0.1.0 releases exist; once they do, it counts commits from the tagged commit on.

1. Merge the pull request that adds this file, then publish from that commit. Publish `presentor` first, since the others depend on it:

   ```sh
   git switch main && git pull
   export SHA=$(git rev-parse HEAD)
   flutter pub get --enforce-lockfile
   flutter pub publish
   (cd packages/presentor_cli && flutter pub publish)
   (cd packages/presentor_test && flutter pub publish)
   (cd packages/presentor_launcher && flutter pub publish)
   ```

2. For each package on pub.dev: Admin tab → Automated publishing → Enable publishing from GitHub Actions, repository `gabber235/presentor`, and this tag pattern:

   | Package | Tag pattern |
   | --- | --- |
   | `presentor` | `presentor-v{{version}}` |
   | `presentor_cli` | `presentor_cli-v{{version}}` |
   | `presentor_launcher` | `presentor_launcher-v{{version}}` |
   | `presentor_test` | `presentor_test-v{{version}}` |

3. Add the `RELEASE_PLEASE_TOKEN` secret (above).

4. Tag the published commit and make the GitHub releases from the changelogs. This is what release-please looks for to know 0.1.0 is out. The tags start `publish.yml`, which sees 0.1.0 on pub.dev and stops.

   ```sh
   notes() { awk '/^## 0\.1\.0/{found=1; next} /^## /{found=0} found' "$1"; }
   gh release create presentor_cli-v0.1.0 --target "$SHA" --title "presentor_cli: v0.1.0" --latest=false --notes "$(notes packages/presentor_cli/CHANGELOG.md)"
   gh release create presentor_launcher-v0.1.0 --target "$SHA" --title "presentor_launcher: v0.1.0" --latest=false --notes "$(notes packages/presentor_launcher/CHANGELOG.md)"
   gh release create presentor_test-v0.1.0 --target "$SHA" --title "presentor_test: v0.1.0" --latest=false --notes "$(notes packages/presentor_test/CHANGELOG.md)"
   gh release create presentor-v0.1.0 --target "$SHA" --title "presentor: v0.1.0" --latest --notes "$(notes CHANGELOG.md)"
   ```

From then on, releases follow the normal flow.

## When a publish fails

Fix the cause on `main` if the package itself was wrong; that becomes the next version. For a passing problem (pub.dev down, a timeout), rerun the failed `publish` run from the Actions tab; a rerun keeps the tag's ref, so pub.dev still accepts it.
