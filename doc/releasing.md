# Releasing

Presentor's seven packages (`presentor`, `presentor_cli`, `presentor_launcher`, `presentor_studio`, `presentor_test`, `presentor_timing` and `presentor_video`) are released together with one version number. Releases are made from the conventional commits on `main`.

## The normal flow

1. Commits land on `main`. `feat` and `fix` commits, and any commit with `!` or a `BREAKING CHANGE:` footer, count for a release; `docs`, `test`, `ci`, `chore` and `refactor` do not.
2. [release-please](https://github.com/googleapis/release-please) (`.github/workflows/release-please.yml`) keeps one pull request open, named `chore: release main`. It sets the next version in every `pubspec.yaml`, in the dependency constraints between the packages and in `cliVersion`, and adds the notes to each package's `CHANGELOG.md`. Before 1.0.0 a breaking change raises the minor version, and anything else the patch version.
3. Every release ships upgrade notes for agents in `packages/presentor_cli/migrations/<version>.md`, and a test fails while they are missing. When the release pull request has none for its version, the workflow's `notes` job adds an empty file and the regenerated bundle to it, so nothing needs doing for a release without notes. When a version does need notes, write them on `main` before merging (then run `dart run tool/bundle.dart` in `packages/presentor_cli`) and commit them as `docs(cli): ...`; release-please refreshes its pull request and the job leaves it alone.
4. Merge the release pull request. release-please tags each package (`presentor-v0.2.0`, `presentor_cli-v0.2.0`, and so on) and makes its GitHub release.
5. Each tag starts `.github/workflows/publish.yml`, which publishes that one package to pub.dev. It checks that the tag matches the pubspec and runs a dry run that fails on any warning. A package that needs another one of them waits (up to 45 minutes) until pub.dev lists that version. A version already on pub.dev is skipped, so a run can be repeated safely.

## One-time setup

### A token for release-please

Tags made with the default `GITHUB_TOKEN` start no other workflow, so without a token of its own the tags would not publish anything and CI would not run on the release pull request.

1. GitHub → Settings → Developer settings → Fine-grained tokens → Generate new token.
2. Resource owner: the owner of `gabber235/presentor`; Repository access: only `gabber235/presentor`.
3. Repository permissions: **Contents** read and write, **Pull requests** read and write.
4. In the repository: Settings → Secrets and variables → Actions → New repository secret, named `RELEASE_PLEASE_TOKEN`.

The token expires; renew it and replace the secret before it does. While the secret is missing the workflow falls back to `GITHUB_TOKEN`: it still makes the pull request and the tags, but nothing publishes by itself.

### A new package

pub.dev only takes an automated upload for a package that exists, so someone who may publish there uploads the first version of each new package by hand. Until that is done, the publish run of its tag stops with a link to this list, and the packages that need it wait up to 45 minutes and then stop too.

These packages are new in 1.0.0:

| Package | Needs on pub.dev first |
| --- | --- |
| `presentor_timing` | nothing |
| `presentor_studio` | `presentor_timing` |
| `presentor_video` | `presentor` |

**Before the release pull request is merged**

- [ ] The `publish dry run` job of CI is green on `main`.
- [ ] The three `install like a person` jobs of CI are green on `main`. They install the packages of the checkout from a server of their own, the old way and the new way, and work in a talks folder.
- [ ] You are signed in to pub.dev (`dart pub login`) with an account that may publish `presentor`.

**After it is merged and the tags are there**, with `VERSION` the version that was released:

- [ ] Take the tagged commit, in a clean clone:

  ```sh
  VERSION=1.0.0
  git fetch --tags
  git switch --detach "presentor-v$VERSION"
  flutter pub get --enforce-lockfile
  ```

- [ ] Publish the two that need no other new package, in this order, and answer yes once each:

  ```sh
  (cd packages/presentor_timing && flutter pub publish)
  (cd packages/presentor_studio && flutter pub publish)
  ```

- [ ] Wait until `https://pub.dev/packages/presentor` shows the new version. Its publish run waits for `presentor_timing` and goes on by itself. When that run already stopped, rerun it from the Actions tab.
- [ ] Publish the last one:

  ```sh
  (cd packages/presentor_video && flutter pub publish)
  ```

- [ ] Rerun every publish run that stopped, from the Actions tab. A version that is on pub.dev already is skipped.
- [ ] For each new package: pub.dev → Admin tab → Automated publishing → Enable publishing from GitHub Actions, repository `gabber235/presentor`, tag pattern `<package>-v{{version}}`, such as `presentor_timing-v{{version}}`.
- [ ] Check that all packages show the same version on pub.dev.
- [ ] On a computer with Flutter, type `dart install presentor_cli`, follow [setup](../SETUP.md) and retime the beat in [the first slide](guide.md#stages-and-beats) with `presentor studio set`.

The next release publishes them all by itself. A package added later goes into `release-please-config.json` and `.release-please-manifest.json` (a test fails while it is missing), gets a `CHANGELOG.md` with its first version, and follows this list once.

## When a publish fails

Fix the cause on `main` if the package itself was wrong; that becomes the next version. For a passing problem (pub.dev down, a timeout), rerun the failed `publish` run from the Actions tab; a rerun keeps the tag's ref, so pub.dev still accepts it.
