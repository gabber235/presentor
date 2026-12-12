## What and why

<!-- What this change does, and the problem it solves. Link the issue: Fixes #123 -->

## How it was checked

<!-- Tests added or run; for a visual change, a picture from `presentor deck shoot`. -->

## Checklist

- [ ] The title follows Conventional Commits (`feat: ...`, `fix: ...`)
- [ ] Tests cover the change, and every `expect` has a `reason`
- [ ] `dart format`, `flutter analyze` and the tests pass (`check` in the devenv shell)
- [ ] `doc/guide.md` is updated for a public API or command change
- [ ] Skills changed? The bundle is regenerated (`dart run tool/bundle.dart` in `packages/presentor_cli`)
- [ ] Looks changed? The goldens are redrawn on CI
