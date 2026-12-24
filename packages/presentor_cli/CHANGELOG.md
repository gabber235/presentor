# Changelog

## [1.0.0](https://github.com/gabber235/presentor/compare/presentor_cli-v0.1.3...presentor_cli-v1.0.0) (2026-12-24)


### ⚠ BREAKING CHANGES

* **studio:** AppliedChange holds the rows the file holds after it (rows) and how many rows it put or removed (count); its layer is derived. StudioFileRead carries rows, a StudioFile gives the rows it was last told of, and StudioController takes no live layer.
* **test:** --fps takes only a divisor of 60, such as 60, 30, 20 or 15.
* **studio:** one pure apply of a change for the store and the studio
* **studio:** StudioVersion, StudioSnapshot, StudioStore.snapshot and StudioChange's whole flag are removed; StudioChange is built from row edits, and StudioStore.changes yields studio layers.
* **studio:** Deck.studio and Deck.withStudio take a StudioLayer, followStudios and studioFromDefine give StudioLayer values, and the PRESENTOR_STUDIO define holds each talk's layer as JSON. StudioSound is keyed by hash, name and format instead of a file path; the sound command and its --ours and --theirs flags are gone; filmClips returns the placed clips and ClipTrack.filmed is now playsOn. Schema 3 files of earlier development builds of this branch need their studio.db written again.
* **studio:** the studio schema 3 is reshaped into sounds and clips with typed conflicts; PresentationCueListener takes (key, kind, at); the clip commands take sound=, in= and out=, and a voice's id is its stage.
* **timing:** Overrides takes one map of cells in place of knobs, beats, marks and holds, such as  Overrides({StudioSetting.hold.on("Launch/liftoff"): 6.seconds}), and is read with valueOf(setting, key). presentor studio set and unset name the setting of each key.
* **studio:** DeckRequest.studio is replaced by studioFile.
* **studio:** StudioKey, StudioTimes and the stages, beats and marks tables are gone; a studio file is read through StudioStore and StudioSetting. The conflicts text file is no longer written, and presentor generate no longer writes studio.g.dart.
* **studio:** StudioStore.open no longer makes a missing file; use StudioStore.create to write a talk's first studio file.
* **animation:** Slide.id is abstract and has no fallback to the class name; templates take a required id, and super.id is gone. A script that plays without a stage block throws a StateError. Overrides is no longer const. Playthrough(hold:) is Playthrough(pacing: StagePacing.afterRest(hold)), and Animator.pressAt, Autoplay.durationOf, Animator.checkName, Animator.scopedName and StepKeys.stepKey are gone (StagePacing.pressAt, ScriptKey.check, ScriptKey.scoped, Playthrough.stageKey). AnimationRef takes a required scope. Rehearsal steps are keyed by stage key.
* **animation:** Timing is now Overrides. The knobs and timing parameters of Signals, Slide.script, takes, stills, Playthrough and buildSlide become one overrides parameter. Deck.withAutoplay, withRehearsals and withTiming become Deck.copyWith.
* **tools:** testGoldens takes skip keyed by slide id, and golden images of a slide with an id of its own are named after that id.
* **animation:** a stage body and a loop script take the scoped ref,  `ref.stage("name", (ref) sync* { ... })`; Choreographer.loop takes a name; the then of ref.revealEach takes the stage's ref.
* ref.waitForInput and WaitForInputPerformerFactory are removed; write each stage as ref.stage(name, body).

### Features

* beats hit sound kinds that pick from a folder library ([bf25af9](https://github.com/gabber235/presentor/commit/bf25af97fffe68655ed6168a6a72c9c5fc23a36c))
* **cli:** git merges the sound library by row and keeps its audio in LFS ([4c16d2e](https://github.com/gabber235/presentor/commit/4c16d2e3e0c578e1cfac1763196855cac1784ba8))
* **cli:** keep the audio of talks in Git LFS ([38037ba](https://github.com/gabber235/presentor/commit/38037baf4348b25e6ce780777efc345b899409a7))
* **cli:** presentor sounds, studio pin and a starter pack of CC0 sounds ([06178a7](https://github.com/gabber235/presentor/commit/06178a763afdfb34dce056a0c315d7cf6ac3940d))
* **cli:** presentor studio clip add, set and rm ([bd26f2e](https://github.com/gabber235/presentor/commit/bd26f2e94904d41a65a59210fc9598df2e2010c0))
* **cli:** presentor studio for agents and git ([22f3c92](https://github.com/gabber235/presentor/commit/22f3c9265e61830a36c8bfb6c7c5f67c606f0e28))
* **deck:** export selected frames and audio tracks locally ([f1268d9](https://github.com/gabber235/presentor/commit/f1268d9edf6bec174f1bbd32b69d82dc5d11b8fb))
* remove waitForInput ([c5d6384](https://github.com/gabber235/presentor/commit/c5d6384064af9144f2f433249a2bc267bf9ee09d))
* sounds of a beat are code clips, pins name the library ([abfe48e](https://github.com/gabber235/presentor/commit/abfe48e7176aef5f2dd716ea47002f6368de8459))
* **starlink:** time each of the three questions on its own ([5fc2dc9](https://github.com/gabber235/presentor/commit/5fc2dc91ac18744ddda75c1e086c768db5930336))
* **studio:** fade clips and give the timeline rows room ([4234afe](https://github.com/gabber235/presentor/commit/4234afe9dd104f2191a9b4084c97cf212d10442a))
* **studio:** keep narration and linked clips in sync across edits ([fac40bb](https://github.com/gabber235/presentor/commit/fac40bb0c715367a5fc672ffe3b33009975a1a88))
* **studio:** keep sounds apart from clips, with typed conflicts ([a75f97c](https://github.com/gabber235/presentor/commit/a75f97c2c858e264eb70de132bd851789c531a3d))
* **studio:** keep sounds until a prune and merge by table descriptions ([71f4ea5](https://github.com/gabber235/presentor/commit/71f4ea51bb57ea802008790254190159c3535b56))
* **studio:** land every sound on the moment it is seen ([7913af0](https://github.com/gabber235/presentor/commit/7913af02ffe425bf1cec5530a44b3faaf8c9c9a8))
* **studio:** leave notes on sounds and moments for an agent to answer ([9e75418](https://github.com/gabber235/presentor/commit/9e75418f81d1ce1ad3f7a9bb3b7fb2e2834e76f3))
* **studio:** let a beat wait and link clips by dragging them up ([32a914a](https://github.com/gabber235/presentor/commit/32a914a24210250a35b8c6310bca86869ced89ed))
* **studio:** link audio clips, snap timing and edit waveforms in place ([d13ce73](https://github.com/gabber235/presentor/commit/d13ce73c510e6f06eec8109c77ded87d6af7da12))
* **studio:** merge conflicts on clips print clip commands ([8f9ef38](https://github.com/gabber235/presentor/commit/8f9ef38b43de70dcfc3acd53f64efd499c4a3657))
* **studio:** microphone permission for voice takes, and the studio mode in the guide and the presentor skill ([1172ca2](https://github.com/gabber235/presentor/commit/1172ca2a0e5ec93eab5bbd181ba9538c3ffa8178))
* **studio:** name sounds by content, describe tables once, and play music on ([54e9f3c](https://github.com/gabber235/presentor/commit/54e9f3c2687c06c6cadf7d7a678af315f6b4f8ef))
* **studio:** one settings table with conflicts kept in the file ([9a03b2c](https://github.com/gabber235/presentor/commit/9a03b2c4b0abfee0e893f8eb468eae39301912d4))
* **studio:** one store write per studio change with its undo, one mix plan and one silence rule ([286afad](https://github.com/gabber235/presentor/commit/286afad447a28f3d62d7b5f97c72a5b76929c950))
* **studio:** play linked sound live, fit sounds to beats and choose any sound ([29d2a0c](https://github.com/gabber235/presentor/commit/29d2a0c7791f06738c2730f8917a1b8237e20ffe))
* **studio:** read studio.db directly in the launcher, deck tool and builds ([2290a9d](https://github.com/gabber235/presentor/commit/2290a9ddc3f1178e52e524747d18d5f752e4aece))
* **studio:** search Freesound in the audio browser and share added sounds through the library ([e6546eb](https://github.com/gabber235/presentor/commit/e6546eb4d7cf7d6289684681f0bf875c003f99c5))
* **studio:** select several clips to move, note, mute or remove together ([47f038b](https://github.com/gabber235/presentor/commit/47f038b175f3f59fffcc1d4270e1faa061b381bc))
* **studio:** show where a sound belongs and mark Starlink's beats ([008ed4f](https://github.com/gabber235/presentor/commit/008ed4f6c42aacf45701484746ef51863d85cb7e))
* **studio:** speed for a stage, rows for overlapping beats ([53cd55e](https://github.com/gabber235/presentor/commit/53cd55e568c531e55910a2309e05d2ca89d82ef5))
* **timing:** pure Dart presentor_timing package ([8dbc8ed](https://github.com/gabber235/presentor/commit/8dbc8ed570af00a4a17a66fdcce77776a9d4fdff))


### Bug Fixes

* **animation:** carry the key scope on AnimationRef ([580ea39](https://github.com/gabber235/presentor/commit/580ea3999b2c8f0f9c47f4286193c8c7b629530b))
* **animation:** follow the second review of the stage blocks ([9ebdc8f](https://github.com/gabber235/presentor/commit/9ebdc8f18f30d7aca18e001cca1fa2fd158ecdc5))
* **cli:** a clip command with a skipped edit still says what it wrote ([2c52289](https://github.com/gabber235/presentor/commit/2c5228958a032f60916aec1e838f494a4ef7f530))
* **cli:** clip set writes a clip whole into an id the same command frees, and a skipped edit fails the command ([9e2e954](https://github.com/gabber235/presentor/commit/9e2e9540b3779f91734caa398dcdb8e015e40c5a))
* **cli:** cover the audio of talks wherever they live ([dbca3a2](https://github.com/gabber235/presentor/commit/dbca3a2b37e3a2368421c9d1280c1cfdbb3096e9))
* **cli:** give the starter talk's two content slides an id each ([8da5ade](https://github.com/gabber235/presentor/commit/8da5ade4af911d102499f0c5023d50d3e5887273))
* **cli:** point a checkout folder at presentor_studio too ([9a4d0f0](https://github.com/gabber235/presentor/commit/9a4d0f0f28c05e8b80baa6c28c0eb124760ddb14))
* **deck:** run every talk's timeline as one talk's and refuse its options ([41959ef](https://github.com/gabber235/presentor/commit/41959ef3ee79a3318c81f3ad74612ab5af786c21))
* one pick row lookup for pins, pick cuts checked against the library ([1c6e2e8](https://github.com/gabber235/presentor/commit/1c6e2e8836f1fca94428bb21b613013675bc27e3))
* **release:** raise what the packages ask of each other with every release ([56e6f92](https://github.com/gabber235/presentor/commit/56e6f929085174fcae73cee59a3c089b2f198ed0))
* **setup:** keep an own pre-push hook and share one list of git needs ([2ae23ae](https://github.com/gabber235/presentor/commit/2ae23aee119ab2824287d91eb4ab3c2661bc9193))
* **setup:** write plain git-lfs commands into the local git config ([f4ea78a](https://github.com/gabber235/presentor/commit/f4ea78a7b24e1134c6807711055ff6ed853037e5))
* **studio:** connect macOS audio imports and separate scrubbing from range selection ([006d1c2](https://github.com/gabber235/presentor/commit/006d1c2573fe0f3554caca0d32784e5faa5e1bf0))
* **studio:** follow a replaced file without making or migrating it ([4ad93c6](https://github.com/gabber235/presentor/commit/4ad93c66be35382bc0452521b4461e371ec9c423))
* **studio:** keep answers, conflicts, speeds and fades that edits lost ([b3b6ab9](https://github.com/gabber235/presentor/commit/b3b6ab9d141be8439f05bcb5705098048b0a299b))
* **studio:** let clip rm remove a clip row that does not read ([1a5228e](https://github.com/gabber235/presentor/commit/1a5228eae1d69fe4379671560adea09aa498d475))
* **studio:** name only empty picks and keep a covering pin on put ([90b40e0](https://github.com/gabber235/presentor/commit/90b40e009d051241e40ea9db11a4ccc1f3816db3))
* **studio:** one owner per studio file, row edits and field patches worked out in the write ([b46607c](https://github.com/gabber235/presentor/commit/b46607ca5825e20696354fcc7ba8e1a1915e673f))
* **studio:** one pure apply of a change for the store and the studio ([4f4854d](https://github.com/gabber235/presentor/commit/4f4854d131bcfbebc96cb2db4e8af05b0e92edb5))
* **studio:** one write model with versions, takes and sessions that outlive failures, the film on the timeline's clips ([753d491](https://github.com/gabber235/presentor/commit/753d491cb24e513c3588ee6d272165f6bfd2c14f))
* **studio:** presentor studio show paces stages as the film and the studio ([e84e5d2](https://github.com/gabber235/presentor/commit/e84e5d22927d837c768a32cdc91e6745f066a597))
* **studio:** quote conflict commands for the shell ([6e373e2](https://github.com/gabber235/presentor/commit/6e373e281848d6d902c6a0f202fee91763131ed5))
* **studio:** resolve a pick conflict with pin and unpin ([dd89a49](https://github.com/gabber235/presentor/commit/dd89a498d4c1f9559c676cd82eb06ba4c8e51e6d))
* **studio:** the studio shows an edit on the rows the file holds ([a6ee121](https://github.com/gabber235/presentor/commit/a6ee121e44b85f7d1525f8057d22e49d9a0e1fd6))
* **test:** a film counts whole frames of the talk's grid ([d47d40f](https://github.com/gabber235/presentor/commit/d47d40f2492efe1587cbe0353fc161648a45d9df))
* **tools:** identify slides by Slide.id ([c3dd15a](https://github.com/gabber235/presentor/commit/c3dd15afd05308f392df98b24fcfe9f9cbc86504))


### Code Refactoring

* **animation:** merge Timing and knobs into Overrides ([32e01af](https://github.com/gabber235/presentor/commit/32e01af85e6bd92c2d7bc3ea833e52b8842de061))
* **timing:** overrides are one map of cells, from the studio file to the deck ([7240379](https://github.com/gabber235/presentor/commit/7240379c204f8f2bd25821f313a06e5e7fdccb86))

## [0.1.3](https://github.com/gabber235/presentor/compare/presentor_cli-v0.1.2...presentor_cli-v0.1.3) (2026-12-13)


### Bug Fixes

* draw the Android and maskable web icons too, and say how to settle an image ([df59bb7](https://github.com/gabber235/presentor/commit/df59bb7ccf61476f25d25e1de60e1516370ad3d3))
* give every launcher Presentor's icon instead of Flutter's ([ccf39d2](https://github.com/gabber235/presentor/commit/ccf39d2d49e66b8cb4a566c46d22a8e195968d9e))
* give every launcher Presentor's icon instead of Flutter's ([92aec6b](https://github.com/gabber235/presentor/commit/92aec6b904f07eb20fcbe7fcb71fac445484b27e))

## [0.1.2](https://github.com/gabber235/presentor/compare/presentor_cli-v0.1.1...presentor_cli-v0.1.2) (2026-12-13)


### Features

* animated README banner, made with Presentor ([450a004](https://github.com/gabber235/presentor/commit/450a0040a087735b8cac8b71620c43da6d97fd91))
* **deck:** film to a lossless mkv for encoding again ([377e5ea](https://github.com/gabber235/presentor/commit/377e5eabe11a57f3c9bdfc7da2ad9fe821dc8fb0))

## [0.1.1](https://github.com/gabber235/presentor/compare/presentor_cli-v0.1.0...presentor_cli-v0.1.1) (2026-12-13)


### Features

* **cli:** presentor build copies the app to build/apps, named after the talk ([85e1ade](https://github.com/gabber235/presentor/commit/85e1ade3389512de8907f8d8a30b93c593f24325))
* **cli:** presentor build copies the app to build/apps, named after the talk ([8b47b6a](https://github.com/gabber235/presentor/commit/8b47b6afd463f8090b7104910fb29441c8483262))

## 0.1.0

- First public release.
