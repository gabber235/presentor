# Changelog

## [1.0.0](https://github.com/gabber235/presentor/compare/presentor_launcher-v0.1.3...presentor_launcher-v1.0.0) (2026-12-15)


### ⚠ BREAKING CHANGES

* **studio:** AppliedChange holds the rows the file holds after it (rows) and how many rows it put or removed (count); its layer is derived. StudioFileRead carries rows, a StudioFile gives the rows it was last told of, and StudioController takes no live layer.
* **animation:** ScriptStep takes restFrames, startFrame, lengthFrames and origin instead of duration, start and length. On a screen faster than 60 frames a second a presentation moves 60 times a second.
* **launcher:** StudioFile.measure returns a Future, FollowedStudio and the open parameter of launcherOf are removed.
* **studio:** one pure apply of a change for the store and the studio
* **studio:** StudioVersion, StudioSnapshot, StudioStore.snapshot and StudioChange's whole flag are removed; StudioChange is built from row edits, and StudioStore.changes yields studio layers.
* **studio:** Deck.studio and Deck.withStudio take a StudioLayer, followStudios and studioFromDefine give StudioLayer values, and the PRESENTOR_STUDIO define holds each talk's layer as JSON. StudioSound is keyed by hash, name and format instead of a file path; the sound command and its --ours and --theirs flags are gone; filmClips returns the placed clips and ClipTrack.filmed is now playsOn. Schema 3 files of earlier development builds of this branch need their studio.db written again.
* **timing:** Overrides takes one map of cells in place of knobs, beats, marks and holds, such as  Overrides({StudioSetting.hold.on("Launch/liftoff"): 6.seconds}), and is read with valueOf(setting, key). presentor studio set and unset name the setting of each key.
* **studio:** DeckRequest.studio is replaced by studioFile.
* **animation:** Slide.id is abstract and has no fallback to the class name; templates take a required id, and super.id is gone. A script that plays without a stage block throws a StateError. Overrides is no longer const. Playthrough(hold:) is Playthrough(pacing: StagePacing.afterRest(hold)), and Animator.pressAt, Autoplay.durationOf, Animator.checkName, Animator.scopedName and StepKeys.stepKey are gone (StagePacing.pressAt, ScriptKey.check, ScriptKey.scoped, Playthrough.stageKey). AnimationRef takes a required scope. Rehearsal steps are keyed by stage key.
* **animation:** Timing is now Overrides. The knobs and timing parameters of Signals, Slide.script, takes, stills, Playthrough and buildSlide become one overrides parameter. Deck.withAutoplay, withRehearsals and withTiming become Deck.copyWith.
* **animation:** a stage body and a loop script take the scoped ref,  `ref.stage("name", (ref) sync* { ... })`; Choreographer.loop takes a name; the then of ref.revealEach takes the stage's ref.

### Features

* **launcher:** the studio plays and swaps picks of sound kinds ([e9759c7](https://github.com/gabber235/presentor/commit/e9759c77b8d1c9849660d15ac30755a6dbb1e2bb))
* limit the studio and film mix to -1 dBFS ([3da25c2](https://github.com/gabber235/presentor/commit/3da25c2e5053ce4583f375d3f7a7c067c9fc5d82))
* render a pick's pitch shift once in Dart for the studio and the film ([e4f3e29](https://github.com/gabber235/presentor/commit/e4f3e29fba6548dde2e43fc631c36844588b6956))
* sounds of a beat are code clips, pins name the library ([abfe48e](https://github.com/gabber235/presentor/commit/abfe48e7176aef5f2dd716ea47002f6368de8459))
* **studio:** a studio mode in the launcher with the film's timeline, playback, editing, undo and voice takes ([eb82b2f](https://github.com/gabber235/presentor/commit/eb82b2fe9adf23351a8e70a110db848b70466765))
* **studio:** name sounds by content, describe tables once, and play music on ([54e9f3c](https://github.com/gabber235/presentor/commit/54e9f3c2687c06c6cadf7d7a678af315f6b4f8ef))
* **studio:** read studio.db directly in the launcher, deck tool and builds ([2290a9d](https://github.com/gabber235/presentor/commit/2290a9ddc3f1178e52e524747d18d5f752e4aece))


### Bug Fixes

* **animation:** carry the key scope on AnimationRef ([580ea39](https://github.com/gabber235/presentor/commit/580ea3999b2c8f0f9c47f4286193c8c7b629530b))
* **animation:** follow the second review of the stage blocks ([9ebdc8f](https://github.com/gabber235/presentor/commit/9ebdc8f18f30d7aca18e001cca1fa2fd158ecdc5))
* **animation:** one clock on whole frames, with steps that hold frame counts ([3cc43fe](https://github.com/gabber235/presentor/commit/3cc43feea23467fa147039beda52cfd3166f96ae)), refs [#24](https://github.com/gabber235/presentor/issues/24)
* **launcher:** a studio opened before the first read starts on the talk's start rows ([6b24390](https://github.com/gabber235/presentor/commit/6b243908dadf5958d35f483cf07b5aa263c00234))
* **launcher:** a studio that fails to let go still closes, and takes are measured off the UI thread ([bf36f44](https://github.com/gabber235/presentor/commit/bf36f441365e6c1d18dbd0dd7e255233deb6fd0e))
* **launcher:** build the studio timeline once per own edit ([71f44bc](https://github.com/gabber235/presentor/commit/71f44bcf2195df86bf669bcf677bf59b84f9db4f))
* **launcher:** keep a take when the app quits while recording ([12be099](https://github.com/gabber235/presentor/commit/12be099165fde5c7cf890e0a1c0c95d64d9d9036))
* **launcher:** play every studio voice at unity per side ([673ea01](https://github.com/gabber235/presentor/commit/673ea019b5c72c1719cb296e7cffaaa7852101ba))
* **launcher:** studio undo keeps outside changes, missing audio mutes its clip, safe recording and one run path ([c38aa38](https://github.com/gabber235/presentor/commit/c38aa38f5b7f63ab2e8432ba99e37b2513d12438))
* **launcher:** toast an outside change an own studio edit reads first ([82177e0](https://github.com/gabber235/presentor/commit/82177e0b8e86b60bbd078c8cc062ea4b2ef1b50e))
* **launcher:** undo and redo wait for the edits sent before them ([c51c9d6](https://github.com/gabber235/presentor/commit/c51c9d63b0b7bed966e06dc5ff748070e45108d7))
* one pick row lookup for pins, pick cuts checked against the library ([1c6e2e8](https://github.com/gabber235/presentor/commit/1c6e2e8836f1fca94428bb21b613013675bc27e3))
* **studio:** one owner per studio file, row edits and field patches worked out in the write ([b46607c](https://github.com/gabber235/presentor/commit/b46607ca5825e20696354fcc7ba8e1a1915e673f))
* **studio:** one pure apply of a change for the store and the studio ([4f4854d](https://github.com/gabber235/presentor/commit/4f4854d131bcfbebc96cb2db4e8af05b0e92edb5))
* **studio:** one write model with versions, takes and sessions that outlive failures, the film on the timeline's clips ([753d491](https://github.com/gabber235/presentor/commit/753d491cb24e513c3588ee6d272165f6bfd2c14f))
* **studio:** the studio shows an edit on the rows the file holds ([a6ee121](https://github.com/gabber235/presentor/commit/a6ee121e44b85f7d1525f8057d22e49d9a0e1fd6))


### Code Refactoring

* **animation:** merge Timing and knobs into Overrides ([32e01af](https://github.com/gabber235/presentor/commit/32e01af85e6bd92c2d7bc3ea833e52b8842de061))
* **timing:** overrides are one map of cells, from the studio file to the deck ([7240379](https://github.com/gabber235/presentor/commit/7240379c204f8f2bd25821f313a06e5e7fdccb86))

## [0.1.3](https://github.com/gabber235/presentor/compare/presentor_launcher-v0.1.2...presentor_launcher-v0.1.3) (2026-12-13)


### Miscellaneous Chores

* **presentor_launcher:** Synchronize presentor versions

## [0.1.2](https://github.com/gabber235/presentor/compare/presentor_launcher-v0.1.1...presentor_launcher-v0.1.2) (2026-12-13)


### Miscellaneous Chores

* **presentor_launcher:** Synchronize presentor versions

## [0.1.1](https://github.com/gabber235/presentor/compare/presentor_launcher-v0.1.0...presentor_launcher-v0.1.1) (2026-12-13)


### Miscellaneous Chores

* **presentor_launcher:** Synchronize presentor versions

## 0.1.0

- First public release.
