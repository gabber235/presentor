# Changelog

## [1.0.0](https://github.com/gabber235/presentor/compare/presentor_test-v0.1.3...presentor_test-v1.0.0) (2026-12-24)


### ⚠ BREAKING CHANGES

* **test:** --fps takes only a divisor of 60, such as 60, 30, 20 or 15.
* **studio:** one pure apply of a change for the store and the studio
* **animation:** count stage lengths, rests and presses in whole frames
* **studio:** Deck.studio and Deck.withStudio take a StudioLayer, followStudios and studioFromDefine give StudioLayer values, and the PRESENTOR_STUDIO define holds each talk's layer as JSON. StudioSound is keyed by hash, name and format instead of a file path; the sound command and its --ours and --theirs flags are gone; filmClips returns the placed clips and ClipTrack.filmed is now playsOn. Schema 3 files of earlier development builds of this branch need their studio.db written again.
* **studio:** the studio schema 3 is reshaped into sounds and clips with typed conflicts; PresentationCueListener takes (key, kind, at); the clip commands take sound=, in= and out=, and a voice's id is its stage.
* **timing:** Overrides takes one map of cells in place of knobs, beats, marks and holds, such as  Overrides({StudioSetting.hold.on("Launch/liftoff"): 6.seconds}), and is read with valueOf(setting, key). presentor studio set and unset name the setting of each key.
* **studio:** DeckRequest.studio is replaced by studioFile.
* **animation:** Slide.id is abstract and has no fallback to the class name; templates take a required id, and super.id is gone. A script that plays without a stage block throws a StateError. Overrides is no longer const. Playthrough(hold:) is Playthrough(pacing: StagePacing.afterRest(hold)), and Animator.pressAt, Autoplay.durationOf, Animator.checkName, Animator.scopedName and StepKeys.stepKey are gone (StagePacing.pressAt, ScriptKey.check, ScriptKey.scoped, Playthrough.stageKey). AnimationRef takes a required scope. Rehearsal steps are keyed by stage key.
* **animation:** Timing is now Overrides. The knobs and timing parameters of Signals, Slide.script, takes, stills, Playthrough and buildSlide become one overrides parameter. Deck.withAutoplay, withRehearsals and withTiming become Deck.copyWith.
* **tools:** testGoldens takes skip keyed by slide id, and golden images of a slide with an id of its own are named after that id.

### Features

* **animation:** add Timing and thread it like knobs ([e19e620](https://github.com/gabber235/presentor/commit/e19e62089b44f78acb3edca030439e3f4e143a69))
* beats hit sound kinds that pick from a folder library ([bf25af9](https://github.com/gabber235/presentor/commit/bf25af97fffe68655ed6168a6a72c9c5fc23a36c))
* **cli:** presentor studio for agents and git ([22f3c92](https://github.com/gabber235/presentor/commit/22f3c9265e61830a36c8bfb6c7c5f67c606f0e28))
* **deck:** export selected frames and audio tracks locally ([f1268d9](https://github.com/gabber235/presentor/commit/f1268d9edf6bec174f1bbd32b69d82dc5d11b8fb))
* **deck:** film mixes voice and sound clips into its audio ([915846d](https://github.com/gabber235/presentor/commit/915846d37b583a7faae276252e6cf5c398d4a315))
* limit the studio and film mix to -1 dBFS ([3da25c2](https://github.com/gabber235/presentor/commit/3da25c2e5053ce4583f375d3f7a7c067c9fc5d82))
* render a pick's pitch shift once in Dart for the studio and the film ([e4f3e29](https://github.com/gabber235/presentor/commit/e4f3e29fba6548dde2e43fc631c36844588b6956))
* sounds of a beat are code clips, pins name the library ([abfe48e](https://github.com/gabber235/presentor/commit/abfe48e7176aef5f2dd716ea47002f6368de8459))
* **studio:** fade clips and give the timeline rows room ([4234afe](https://github.com/gabber235/presentor/commit/4234afe9dd104f2191a9b4084c97cf212d10442a))
* **studio:** keep sounds apart from clips, with typed conflicts ([a75f97c](https://github.com/gabber235/presentor/commit/a75f97c2c858e264eb70de132bd851789c531a3d))
* **studio:** link audio clips, snap timing and edit waveforms in place ([d13ce73](https://github.com/gabber235/presentor/commit/d13ce73c510e6f06eec8109c77ded87d6af7da12))
* **studio:** name sounds by content, describe tables once, and play music on ([54e9f3c](https://github.com/gabber235/presentor/commit/54e9f3c2687c06c6cadf7d7a678af315f6b4f8ef))
* **studio:** one store write per studio change with its undo, one mix plan and one silence rule ([286afad](https://github.com/gabber235/presentor/commit/286afad447a28f3d62d7b5f97c72a5b76929c950))
* **studio:** play linked sound live, fit sounds to beats and choose any sound ([29d2a0c](https://github.com/gabber235/presentor/commit/29d2a0c7791f06738c2730f8917a1b8237e20ffe))
* **studio:** read studio.db directly in the launcher, deck tool and builds ([2290a9d](https://github.com/gabber235/presentor/commit/2290a9ddc3f1178e52e524747d18d5f752e4aece))
* **studio:** say how far an export is and how long it still takes ([cb7c96c](https://github.com/gabber235/presentor/commit/cb7c96c1223ee8f74a7ef8fbc43da6c780df55f9))


### Bug Fixes

* **animation:** count stage lengths, rests and presses in whole frames ([9ac3cbe](https://github.com/gabber235/presentor/commit/9ac3cbe035c242701b2acd363ad9e61674c0471a))
* **animation:** follow the second review of the stage blocks ([9ebdc8f](https://github.com/gabber235/presentor/commit/9ebdc8f18f30d7aca18e001cca1fa2fd158ecdc5))
* **animation:** press next on the sixtieths a presentation presses on ([bb54899](https://github.com/gabber235/presentor/commit/bb54899e13ec896707e199061b958d4b71547841))
* **deck:** run every talk's timeline as one talk's and refuse its options ([41959ef](https://github.com/gabber235/presentor/commit/41959ef3ee79a3318c81f3ad74612ab5af786c21))
* **film:** keep the sound of a film at 30 frames a second ([b2f1655](https://github.com/gabber235/presentor/commit/b2f16554d11ee7776ea2144cc8630b531bda925c))
* **film:** read each wav input of the mix as a wav ([ca4af95](https://github.com/gabber235/presentor/commit/ca4af9588b26d5f0fcc42637bf239d07e19e0455))
* one pick row lookup for pins, pick cuts checked against the library ([1c6e2e8](https://github.com/gabber235/presentor/commit/1c6e2e8836f1fca94428bb21b613013675bc27e3))
* **release:** raise what the packages ask of each other with every release ([56e6f92](https://github.com/gabber235/presentor/commit/56e6f929085174fcae73cee59a3c089b2f198ed0))
* **studio:** keep answers, conflicts, speeds and fades that edits lost ([b3b6ab9](https://github.com/gabber235/presentor/commit/b3b6ab9d141be8439f05bcb5705098048b0a299b))
* **studio:** measure a mono sound's loudness as both sides ([8b4c97f](https://github.com/gabber235/presentor/commit/8b4c97f224f8af0e62303f84901051bd1c505868))
* **studio:** one pure apply of a change for the store and the studio ([4f4854d](https://github.com/gabber235/presentor/commit/4f4854d131bcfbebc96cb2db4e8af05b0e92edb5))
* **studio:** one write model with versions, takes and sessions that outlive failures, the film on the timeline's clips ([753d491](https://github.com/gabber235/presentor/commit/753d491cb24e513c3588ee6d272165f6bfd2c14f))
* **studio:** presentor studio show paces stages as the film and the studio ([e84e5d2](https://github.com/gabber235/presentor/commit/e84e5d22927d837c768a32cdc91e6745f066a597))
* **test:** a film counts whole frames of the talk's grid ([d47d40f](https://github.com/gabber235/presentor/commit/d47d40f2492efe1587cbe0353fc161648a45d9df))
* **test:** the film plays a mono clip at its own level ([daadd78](https://github.com/gabber235/presentor/commit/daadd78088fb493c4bcc6c6888473d07736438af))
* **tools:** identify slides by Slide.id ([c3dd15a](https://github.com/gabber235/presentor/commit/c3dd15afd05308f392df98b24fcfe9f9cbc86504))


### Performance Improvements

* **film:** mix dense effects on a shared sample clock ([b678128](https://github.com/gabber235/presentor/commit/b678128f2b4ff7609c02e61b7b833931c68a3b7d))


### Code Refactoring

* **animation:** merge Timing and knobs into Overrides ([32e01af](https://github.com/gabber235/presentor/commit/32e01af85e6bd92c2d7bc3ea833e52b8842de061))
* **timing:** overrides are one map of cells, from the studio file to the deck ([7240379](https://github.com/gabber235/presentor/commit/7240379c204f8f2bd25821f313a06e5e7fdccb86))

## [0.1.3](https://github.com/gabber235/presentor/compare/presentor_test-v0.1.2...presentor_test-v0.1.3) (2026-12-13)


### Miscellaneous Chores

* **presentor_test:** Synchronize presentor versions

## [0.1.2](https://github.com/gabber235/presentor/compare/presentor_test-v0.1.1...presentor_test-v0.1.2) (2026-12-13)


### Features

* animated README banner, made with Presentor ([450a004](https://github.com/gabber235/presentor/commit/450a0040a087735b8cac8b71620c43da6d97fd91))
* **deck:** film to a lossless mkv for encoding again ([377e5ea](https://github.com/gabber235/presentor/commit/377e5eabe11a57f3c9bdfc7da2ad9fe821dc8fb0))

## [0.1.1](https://github.com/gabber235/presentor/compare/presentor_test-v0.1.0...presentor_test-v0.1.1) (2026-12-13)


### Miscellaneous Chores

* **presentor_test:** Synchronize presentor versions

## 0.1.0

- First public release.
