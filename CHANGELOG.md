# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.0](https://github.com/gabber235/presentor/compare/presentor-v0.1.3...presentor-v1.0.0) (2026-12-24)


### ⚠ BREAKING CHANGES

* **animation:** ScriptStep takes restFrames, startFrame, lengthFrames and origin instead of duration, start and length. On a screen faster than 60 frames a second a presentation moves 60 times a second.
* **launcher:** StudioFile.measure returns a Future, FollowedStudio and the open parameter of launcherOf are removed.
* **studio:** one pure apply of a change for the store and the studio
* **animation:** count stage lengths, rests and presses in whole frames
* **studio:** Deck.studio and Deck.withStudio take a StudioLayer, followStudios and studioFromDefine give StudioLayer values, and the PRESENTOR_STUDIO define holds each talk's layer as JSON. StudioSound is keyed by hash, name and format instead of a file path; the sound command and its --ours and --theirs flags are gone; filmClips returns the placed clips and ClipTrack.filmed is now playsOn. Schema 3 files of earlier development builds of this branch need their studio.db written again.
* **studio:** the studio schema 3 is reshaped into sounds and clips with typed conflicts; PresentationCueListener takes (key, kind, at); the clip commands take sound=, in= and out=, and a voice's id is its stage.
* **timing:** Overrides takes one map of cells in place of knobs, beats, marks and holds, such as  Overrides({StudioSetting.hold.on("Launch/liftoff"): 6.seconds}), and is read with valueOf(setting, key). presentor studio set and unset name the setting of each key.
* **animation:** Slide.id is abstract and has no fallback to the class name; templates take a required id, and super.id is gone. A script that plays without a stage block throws a StateError. Overrides is no longer const. Playthrough(hold:) is Playthrough(pacing: StagePacing.afterRest(hold)), and Animator.pressAt, Autoplay.durationOf, Animator.checkName, Animator.scopedName and StepKeys.stepKey are gone (StagePacing.pressAt, ScriptKey.check, ScriptKey.scoped, Playthrough.stageKey). AnimationRef takes a required scope. Rehearsal steps are keyed by stage key.
* **animation:** Timing is now Overrides. The knobs and timing parameters of Signals, Slide.script, takes, stills, Playthrough and buildSlide become one overrides parameter. Deck.withAutoplay, withRehearsals and withTiming become Deck.copyWith.
* **animation:** Animator.nextWaitingStage is replaced by closeStage, which returns the closed stage counting from 0.
* **presentation:** Presentation.maybeTimingOf is maybeTalkTimingOf and PresentationData.timing is talkTiming.
* **tools:** testGoldens takes skip keyed by slide id, and golden images of a slide with an id of its own are named after that id.
* **animation:** a stage body and a loop script take the scoped ref,  `ref.stage("name", (ref) sync* { ... })`; Choreographer.loop takes a name; the then of ref.revealEach takes the stage's ref.
* ref.waitForInput and WaitForInputPerformerFactory are removed; write each stage as ref.stage(name, body).
* ref.loop and ref.loopScript need a name and take times as a named argument; a slide that follows Reveal.play or revealEach no longer waits after it; two slides of one class in a deck need an id each.

### Features

* **animation:** add Timing and thread it like knobs ([e19e620](https://github.com/gabber235/presentor/commit/e19e62089b44f78acb3edca030439e3f4e143a69))
* **animation:** name loops and scope their rounds ([92e1317](https://github.com/gabber235/presentor/commit/92e1317c316a201ef77830a22e9a2c8b791043ac))
* **animation:** stage and beat blocks with scoped keys ([7db839f](https://github.com/gabber235/presentor/commit/7db839f935d07d166ce3230494d8f4e4b20e34b4))
* beats hit sound kinds that pick from a folder library ([bf25af9](https://github.com/gabber235/presentor/commit/bf25af97fffe68655ed6168a6a72c9c5fc23a36c))
* **cli:** presentor sounds, studio pin and a starter pack of CC0 sounds ([06178a7](https://github.com/gabber235/presentor/commit/06178a763afdfb34dce056a0c315d7cf6ac3940d))
* **cli:** presentor studio for agents and git ([22f3c92](https://github.com/gabber235/presentor/commit/22f3c9265e61830a36c8bfb6c7c5f67c606f0e28))
* **core:** play a slide under another id with Slide.withId ([c7ed7c0](https://github.com/gabber235/presentor/commit/c7ed7c0260cd3e9cb2de37b4a949a91987f5c542))
* **deck:** export selected frames and audio tracks locally ([f1268d9](https://github.com/gabber235/presentor/commit/f1268d9edf6bec174f1bbd32b69d82dc5d11b8fb))
* **launcher:** align clip controls and simplify export choices ([ced5679](https://github.com/gabber235/presentor/commit/ced56790fbc83c66e8151c570a6254c3c4ca0d43))
* **launcher:** browse waveforms and insert marked takes directly from Media ([48447fe](https://github.com/gabber235/presentor/commit/48447fe125236a211dbdcf46252d3dc3c9d2c74a))
* **launcher:** edit multitrack audio and export films from Studio ([4b1fdc2](https://github.com/gabber235/presentor/commit/4b1fdc26011d7f65661f8043d9e9366163a2abd8))
* **launcher:** keep clip edits and range controls within reach ([220cc3f](https://github.com/gabber235/presentor/commit/220cc3f274b794b785df7bfba5ba69ce243a5b7e))
* **launcher:** mark and place audio excerpts from Talk and Library ([f832016](https://github.com/gabber235/presentor/commit/f8320168d9bc280aa83df536f35e07dbfe1a6562))
* **launcher:** organize audio and find takes and similar sounds locally ([a2b95a8](https://github.com/gabber235/presentor/commit/a2b95a8799e42a04895ac9b488e468e3cfdb64b0))
* **launcher:** preview timeline edits and loop playback ranges ([c945efb](https://github.com/gabber235/presentor/commit/c945efbc561f502b43a8cf1f407052b61b652523))
* **launcher:** preview video settings and keep export actions visible ([5e4968f](https://github.com/gabber235/presentor/commit/5e4968fb099205868c9583eeed31a39a4516473f))
* **launcher:** preview waveforms in the library and clip inspector ([bfeca01](https://github.com/gabber235/presentor/commit/bfeca01e7da79e02b9a5ea85a5a76680f888c93e))
* **launcher:** resize and collapse studio panels ([7b01d9a](https://github.com/gabber235/presentor/commit/7b01d9a38c55fc1c041abe1ef30dbf56eef78ebc))
* limit the studio and film mix to -1 dBFS ([3da25c2](https://github.com/gabber235/presentor/commit/3da25c2e5053ce4583f375d3f7a7c067c9fc5d82))
* name the stages of templates, every loop and repeated slides ([8f7eeab](https://github.com/gabber235/presentor/commit/8f7eeabbaa21ad5d8289decb8f438305fa78655c))
* **presentation:** tell the stages and beats a presentation plays ([8096696](https://github.com/gabber235/presentor/commit/80966967d9cdf0a9ddd6dc2e69a8c374bc5b36fb))
* remove waitForInput ([c5d6384](https://github.com/gabber235/presentor/commit/c5d6384064af9144f2f433249a2bc267bf9ee09d))
* render a pick's pitch shift once in Dart for the studio and the film ([e4f3e29](https://github.com/gabber235/presentor/commit/e4f3e29fba6548dde2e43fc631c36844588b6956))
* sounds of a beat are code clips, pins name the library ([abfe48e](https://github.com/gabber235/presentor/commit/abfe48e7176aef5f2dd716ea47002f6368de8459))
* **starlink:** time each of the three questions on its own ([5fc2dc9](https://github.com/gabber235/presentor/commit/5fc2dc91ac18744ddda75c1e086c768db5930336))
* **studio:** a studio mode in the launcher with the film's timeline, playback, editing, undo and voice takes ([eb82b2f](https://github.com/gabber235/presentor/commit/eb82b2fe9adf23351a8e70a110db848b70466765))
* **studio:** add the studio store package ([8a5d02b](https://github.com/gabber235/presentor/commit/8a5d02b8ea17c8f064123543719e87a45590ea68))
* **studio:** choose the part of any sound in the waveform editor ([07e12f9](https://github.com/gabber235/presentor/commit/07e12f9d81a0b35021a8ef2a9a046a98a466d7d6))
* **studio:** dock Freesound results, insert them in one press and keep headings in view ([4cf190a](https://github.com/gabber235/presentor/commit/4cf190a61d3026d5ccf90538f8d32004a71e2b9e))
* **studio:** drag notes and their edges as clips are dragged ([5a3ce35](https://github.com/gabber235/presentor/commit/5a3ce350e7de37e9bdf2319a0b305c1125b38742))
* **studio:** fade clips and give the timeline rows room ([4234afe](https://github.com/gabber235/presentor/commit/4234afe9dd104f2191a9b4084c97cf212d10442a))
* **studio:** fold the trim dock, give it a ruler and keep numbered names whole ([ce29ff8](https://github.com/gabber235/presentor/commit/ce29ff8f264fd950f244bb9a9259df81dc60bd95))
* **studio:** hear a sound with the slide before placing it ([197b3cf](https://github.com/gabber235/presentor/commit/197b3cfa342835fc93b2ba7c8368b3ff4eac63c9))
* **studio:** jump inside a Freesound preview and insert from a row ([f45112c](https://github.com/gabber235/presentor/commit/f45112c7b57c5a38d43cb4e0d1ddd3353fd7d52c))
* **studio:** keep rows clear of headings and name the insert track ([95402c9](https://github.com/gabber235/presentor/commit/95402c95ebd06ff599e0c9776f49bec98e9706f6))
* **studio:** keep sounds apart from clips, with typed conflicts ([a75f97c](https://github.com/gabber235/presentor/commit/a75f97c2c858e264eb70de132bd851789c531a3d))
* **studio:** land every sound on the moment it is seen ([7913af0](https://github.com/gabber235/presentor/commit/7913af02ffe425bf1cec5530a44b3faaf8c9c9a8))
* **studio:** leave notes on sounds and moments for an agent to answer ([9e75418](https://github.com/gabber235/presentor/commit/9e75418f81d1ce1ad3f7a9bb3b7fb2e2834e76f3))
* **studio:** let a beat wait and link clips by dragging them up ([32a914a](https://github.com/gabber235/presentor/commit/32a914a24210250a35b8c6310bca86869ced89ed))
* **studio:** level sounds and music against the voice ([22a1880](https://github.com/gabber235/presentor/commit/22a1880298143da8c766ed02d2f04de4671538cb))
* **studio:** link audio clips, snap timing and edit waveforms in place ([d13ce73](https://github.com/gabber235/presentor/commit/d13ce73c510e6f06eec8109c77ded87d6af7da12))
* **studio:** microphone permission for voice takes, and the studio mode in the guide and the presentor skill ([1172ca2](https://github.com/gabber235/presentor/commit/1172ca2a0e5ec93eab5bbd181ba9538c3ffa8178))
* **studio:** move only the border of two stages with Shift ([6825f8f](https://github.com/gabber235/presentor/commit/6825f8f8397b2e70f86fcb8c142df44ace9d6af1))
* **studio:** name sounds by content, describe tables once, and play music on ([54e9f3c](https://github.com/gabber235/presentor/commit/54e9f3c2687c06c6cadf7d7a678af315f6b4f8ef))
* **studio:** name the sound in the trim dock and limit Freesound by length ([22aa2b0](https://github.com/gabber235/presentor/commit/22aa2b06c824121aaabf68ce8ae5d7479bedbd3e))
* **studio:** play a sound slower or faster at its own pitch ([2987bd0](https://github.com/gabber235/presentor/commit/2987bd03c6ac2a6f9f05b7c04ca65d62459cf460))
* **studio:** play linked sound live, fit sounds to beats and choose any sound ([29d2a0c](https://github.com/gabber235/presentor/commit/29d2a0c7791f06738c2730f8917a1b8237e20ffe))
* **studio:** play the slide on after a sound that is tried ([de50016](https://github.com/gabber235/presentor/commit/de50016a4a8192dd5cb17b9730804bf9a38346a4))
* **studio:** redesign the audio browser with a trim dock and steady rows ([b864788](https://github.com/gabber235/presentor/commit/b8647885f26dc91abc214cf45a9d7b4e8bdc9bde))
* **studio:** say how far an export is and how long it still takes ([cb7c96c](https://github.com/gabber235/presentor/commit/cb7c96c1223ee8f74a7ef8fbc43da6c780df55f9))
* **studio:** search Freesound in the audio browser and share added sounds through the library ([e6546eb](https://github.com/gabber235/presentor/commit/e6546eb4d7cf7d6289684681f0bf875c003f99c5))
* **studio:** search Freesound while typing and in Media, and jump inside any sound ([27277d7](https://github.com/gabber235/presentor/commit/27277d793d79ab30447078f0fc57ddde7d16ca61))
* **studio:** select several clips to move, note, mute or remove together ([47f038b](https://github.com/gabber235/presentor/commit/47f038b175f3f59fffcc1d4270e1faa061b381bc))
* **studio:** show the dragged side of a range and leave the playhead ([2673575](https://github.com/gabber235/presentor/commit/26735752fa4446ef1e04e98baabb92d723c7a676))
* **studio:** show where a sound belongs and mark Starlink's beats ([008ed4f](https://github.com/gabber235/presentor/commit/008ed4f6c42aacf45701484746ef51863d85cb7e))
* **studio:** speed for a stage, rows for overlapping beats ([53cd55e](https://github.com/gabber235/presentor/commit/53cd55e568c531e55910a2309e05d2ca89d82ef5))
* **studio:** stream Freesound previews and find sounds by purpose ([842b2c7](https://github.com/gabber235/presentor/commit/842b2c7243084ec0eb6846b4fb1bce7ecdbac5eb))
* **timing:** pure Dart presentor_timing package ([8dbc8ed](https://github.com/gabber235/presentor/commit/8dbc8ed570af00a4a17a66fdcce77776a9d4fdff))


### Bug Fixes

* **animation:** carry the key scope on AnimationRef ([580ea39](https://github.com/gabber235/presentor/commit/580ea3999b2c8f0f9c47f4286193c8c7b629530b))
* **animation:** count stage lengths, rests and presses in whole frames ([9ac3cbe](https://github.com/gabber235/presentor/commit/9ac3cbe035c242701b2acd363ad9e61674c0471a))
* **animation:** follow the second review of the stage blocks ([9ebdc8f](https://github.com/gabber235/presentor/commit/9ebdc8f18f30d7aca18e001cca1fa2fd158ecdc5))
* **animation:** never turn the clock back at a press ([15445bd](https://github.com/gabber235/presentor/commit/15445bd7374602cccf9f363ed558c468e096c75e))
* **animation:** one clock on whole frames, with steps that hold frame counts ([3cc43fe](https://github.com/gabber235/presentor/commit/3cc43feea23467fa147039beda52cfd3166f96ae)), refs [#24](https://github.com/gabber235/presentor/issues/24)
* **animation:** press next on the sixtieths a presentation presses on ([bb54899](https://github.com/gabber235/presentor/commit/bb54899e13ec896707e199061b958d4b71547841))
* **core:** follow the signals a derived signal reads now ([09ed0bb](https://github.com/gabber235/presentor/commit/09ed0bbda9284569e0bb5bb038c4dcbc48ba1c02))
* **framework:** a script step needs its rest, as it needed its duration ([9a23aa0](https://github.com/gabber235/presentor/commit/9a23aa0fd23765d704ac4144fd1084bc0a924882))
* **launcher:** a studio that fails to let go still closes, and takes are measured off the UI thread ([bf36f44](https://github.com/gabber235/presentor/commit/bf36f441365e6c1d18dbd0dd7e255233deb6fd0e))
* **launcher:** open the window on macOS and Windows runners that start the engine without one ([58bfba0](https://github.com/gabber235/presentor/commit/58bfba0c0301a914ea3f1d4f53c2c165b3bf138b))
* **launcher:** studio undo keeps outside changes, missing audio mutes its clip, safe recording and one run path ([c38aa38](https://github.com/gabber235/presentor/commit/c38aa38f5b7f63ab2e8432ba99e37b2513d12438))
* **launcher:** toast an outside change an own studio edit reads first ([82177e0](https://github.com/gabber235/presentor/commit/82177e0b8e86b60bbd078c8cc062ea4b2ef1b50e))
* one pick row lookup for pins, pick cuts checked against the library ([1c6e2e8](https://github.com/gabber235/presentor/commit/1c6e2e8836f1fca94428bb21b613013675bc27e3))
* **presentation:** autoplay presses next on the frame grid ([b5427b3](https://github.com/gabber235/presentor/commit/b5427b3481f9197d6f64599ddf8acd9b94112b36))
* **presentation:** drop queued cues when going back a slide ([a81d3b0](https://github.com/gabber235/presentor/commit/a81d3b0951ee12d5b2e6cbb4609fb01b76edec39))
* **presentation:** tell cues at the tick a stage starts, never for a replay ([22592ed](https://github.com/gabber235/presentor/commit/22592ede73d9222c151966ff7614f9232d8b1f3c))
* **release:** raise what the packages ask of each other with every release ([56e6f92](https://github.com/gabber235/presentor/commit/56e6f929085174fcae73cee59a3c089b2f198ed0))
* **studio:** connect macOS audio imports and separate scrubbing from range selection ([006d1c2](https://github.com/gabber235/presentor/commit/006d1c2573fe0f3554caca0d32784e5faa5e1bf0))
* **studio:** hear a sound to its end ([2ae6acf](https://github.com/gabber235/presentor/commit/2ae6acf3cebee6a562aa369a9937fb495c9f5553))
* **studio:** keep the waits of the voice out of live presenting ([f70418f](https://github.com/gabber235/presentor/commit/f70418f846328b990944ddf59347f2c97558fd69))
* **studio:** name only empty picks and keep a covering pin on put ([90b40e0](https://github.com/gabber235/presentor/commit/90b40e009d051241e40ea9db11a4ccc1f3816db3))
* **studio:** one pure apply of a change for the store and the studio ([4f4854d](https://github.com/gabber235/presentor/commit/4f4854d131bcfbebc96cb2db4e8af05b0e92edb5))
* **studio:** one write model with versions, takes and sessions that outlive failures, the film on the timeline's clips ([753d491](https://github.com/gabber235/presentor/commit/753d491cb24e513c3588ee6d272165f6bfd2c14f))
* **studio:** presentor studio show paces stages as the film and the studio ([e84e5d2](https://github.com/gabber235/presentor/commit/e84e5d22927d837c768a32cdc91e6745f066a597))
* **studio:** redesign the Freesound search and show when a key is ready ([eaccf80](https://github.com/gabber235/presentor/commit/eaccf80127841aec453c59f9ef26282cad0fbcaa))
* **studio:** stop a stalled preview at once and keep the sound chooser open on a failure ([f7d2dd4](https://github.com/gabber235/presentor/commit/f7d2dd49ba54d47e69df8d32895b0a5427d22a99))
* **timing:** a pick's whole level never lifts its peak above -1 dBFS ([92a8ef8](https://github.com/gabber235/presentor/commit/92a8ef8e6f5d15fc128be1ef9f36bbe619502630))
* **timing:** evening a sound never lifts its peak above -1 dBFS ([570455b](https://github.com/gabber235/presentor/commit/570455be964eb7beaa0b063b61f6fe3a356a89c3))
* **tools:** identify slides by Slide.id ([c3dd15a](https://github.com/gabber235/presentor/commit/c3dd15afd05308f392df98b24fcfe9f9cbc86504))


### Performance Improvements

* **studio:** follow a dragged stage in real time ([6d02997](https://github.com/gabber235/presentor/commit/6d0299777d7e77e65408cda5fce41e7ee6130f3a))


### Code Refactoring

* **animation:** keep one record per stage block ([c5e3107](https://github.com/gabber235/presentor/commit/c5e31078c42d2ed73e5430c5cc07c4eb11a56ee0))
* **animation:** merge Timing and knobs into Overrides ([32e01af](https://github.com/gabber235/presentor/commit/32e01af85e6bd92c2d7bc3ea833e52b8842de061))
* **presentation:** name the rehearsal accessors after TalkTiming ([2631e7a](https://github.com/gabber235/presentor/commit/2631e7a28800ed46991f1dd690a419c672dac067))
* **timing:** overrides are one map of cells, from the studio file to the deck ([7240379](https://github.com/gabber235/presentor/commit/7240379c204f8f2bd25821f313a06e5e7fdccb86))

## [0.1.3](https://github.com/gabber235/presentor/compare/presentor-v0.1.2...presentor-v0.1.3) (2026-12-13)


### Bug Fixes

* draw the Android and maskable web icons too, and say how to settle an image ([df59bb7](https://github.com/gabber235/presentor/commit/df59bb7ccf61476f25d25e1de60e1516370ad3d3))
* give every launcher Presentor's icon instead of Flutter's ([ccf39d2](https://github.com/gabber235/presentor/commit/ccf39d2d49e66b8cb4a566c46d22a8e195968d9e))
* give every launcher Presentor's icon instead of Flutter's ([92aec6b](https://github.com/gabber235/presentor/commit/92aec6b904f07eb20fcbe7fcb71fac445484b27e))

## [0.1.2](https://github.com/gabber235/presentor/compare/presentor-v0.1.1...presentor-v0.1.2) (2026-12-13)


### Features

* animated README banner, made with Presentor ([450a004](https://github.com/gabber235/presentor/commit/450a0040a087735b8cac8b71620c43da6d97fd91))
* **examples:** a README banner filmed from one looping slide ([6ed52d2](https://github.com/gabber235/presentor/commit/6ed52d2bcc573c7f8802dd583992ee5b3b31b8ff))
* **examples:** each banner theme sets the name in its own font ([dc720fc](https://github.com/gabber235/presentor/commit/dc720fcf6f0057d144b70785452583567b81a3e3))


### Bug Fixes

* **examples:** banner glow fades out inside its edges, clean ball run ([2d652da](https://github.com/gabber235/presentor/commit/2d652da2ec66359feef78707f34390070dd5f6ae))
* **examples:** banner glow fades out inside its edges, clean ball run ([c1749cb](https://github.com/gabber235/presentor/commit/c1749cb6749eb4e7f874a0aec5258e6864818db2))
* **examples:** banner keeps the brand icon, stays inside its edges and loops cleanly ([c1cc824](https://github.com/gabber235/presentor/commit/c1cc8244568050495774b3ecc601b0cb0cd217d5))

## [0.1.1](https://github.com/gabber235/presentor/compare/presentor-v0.1.0...presentor-v0.1.1) (2026-12-13)


### Miscellaneous Chores

* **presentor:** Synchronize presentor versions

## 0.1.0

The first public release of the `presentor` package.

### Added
- **Letter width**: `LetterLook.width` draws a letter wider or narrower on the font's width axis (`wdth`), as `weight` does on its weight axis, and `LetterEffect.stretch` brings letters in condensed and light, stretching out to their full width on a spring and claiming their room as they go. IBM Plex Sans, the slide font, has the axis
- **Spinning thread warning**: in debug and profile builds, a thread or behaviour that plays 1000 steps in one frame without time passing is reported once through `FlutterError.reportError`, naming the slide and the actor. It catches a loop that ends a `waitUntil` and yields without time passing, which repeats its step a thousand times every frame; the timing itself is unchanged
- **Talks folders that stay current**: a coding agent can set up, check and upgrade a folder made by `presentor create`
  - `presentor setup sync [--agent claude|codex|gemini|cursor|all]` writes the `talk` and `presentor` skills for each agent the folder uses, a Presentor part of `AGENTS.md` between `<!-- presentor:begin -->` and `<!-- presentor:end -->`, and an `@AGENTS.md` line in `CLAUDE.md` and `GEMINI.md`; `presentor create` runs it. A new agent is one entry in the agent table
  - `.presentor/managed.json` records the sha256 of each runner and skill file; upgrades replace untouched files and keep changed ones, with the new template next to them as `<file>.presentor-new`
  - `presentor upgrade` bumps hosted Presentor packages to the latest on pub.dev, runs `flutter pub get`, refreshes the managed files and skills, runs `presentor generate` and `dart fix --apply`, then prints notes for the agent from `migrations/<version>.md`; `--check` only reports
  - `presentor doctor` checks the Flutter version, the workspace, the launcher, the talks, the generated files, the managed files and the skills, prints a fix for each problem and exits non zero on one
  - Other commands check pub.dev at most once a day and print one line when a newer Presentor is out; silent without network
- **Autoplay**: `Deck(autoplay: Autoplay())` and `Presentation(autoplay: ...)` press next by themselves, so a deck plays on its own as a film or a loop
  - Every stage stays up for its `ref.plan`, or `Autoplay.step` without one; a stage still in motion moves on once it rests
  - After the last stage the deck starts over from the world it opens on; `loop: false` stops there
- **presentor deck film**: `presentor deck film <talk> [--theme light|dark] [--fps 60] [--output path.mp4]` films one loop of a deck as its autoplay plays it, through the real presentation on a fixed frame grid, and pipes every frame to ffmpeg into an mp4
  - The film starts on the first frame and stops on the frame before the deck starts over, so a looping player makes the same cut the loop does; the report lists when each stage starts
  - Says so and stops when ffmpeg is not on PATH; a deck without autoplay films with the default `Autoplay`
  - `Deck.withAutoplay` gives a copy of a deck that plays on its own
- **presentor deck film**: `presentor deck film <talk> [--theme light|dark] [--fps 60] [--output path.mp4]` films one loop of a deck as its autoplay plays it, through the real presentation on a fixed frame grid, and pipes every frame to ffmpeg into an mp4
  - The film starts on the first frame and stops on the frame before the deck starts over, so a looping player makes the same cut the loop does; the report lists when each stage starts
  - Says so and stops when ffmpeg is not on PATH; a deck without autoplay films with the default `Autoplay`
  - `Deck.withAutoplay` gives a copy of a deck that plays on its own
- **Style picker**: A Style button on the launcher's stage previews the selected talk in every colour preset, light and dark, on the sky or the paper, and picks one for the talks folder
  - Saves the pick into the root pubspec's `presentor: style:` with `yaml_edit`, keeping every other key and comment; then `presentor generate` applies it
  - `presentor run` passes `--dart-define=TALKS_ROOT=<folder>` so the launcher knows where to save; on the web or without it the picker shows the YAML to paste and copies it
- **presentor create**: `presentor create <folder>` makes a talks folder that is ready to present in one command
  - A pub workspace with a launcher app from `flutter create` (desktop and web), the multi window runner files written over it, and a first talk made of the slide templates with a lint test
  - `--style sky|ocean|ember|graphite` and `--talk <name>`; `--framework <path>` or `--framework-git <url>[#ref]` until the packages are on pub.dev
  - Runs `flutter pub get` and `presentor generate`, then prints the next step
- **Folder style**: `presentor: style:` in the root pubspec with `colors: <preset>` and `background: sky|paper`, overridable per talk; `presentor generate` writes it to `lib/style.g.dart` in each talk as `talkColors` and `talkBackground`. New folders get sky colours on the sky background; folders without `background` keep the paper
- **Your own look**: a talks folder can have colours of its own, such as brand colours, and every talk follows them
  - `colors:` in `presentor: style:` may be a map: `from: <preset>` plus `shapes` (two to five), `paper`, `raised`, `ink` and `muted` as `"#RRGGBB"`, and `dark:` with the same keys; the plain preset name still works
  - `SlideColors.custom(from:, light:, dark:)` with `CustomPalette` builds it: dark slides take slightly lighter light shapes, and accents are the shapes shaded with `readableShade` until text reaches WCAG AA
  - `presentor generate` and `presentor doctor` warn when a given colour leaves text below WCAG AA on its paper or cards, or white text on the title slide's panel; bad hex, a wrong number of shapes and unknown keys stop with a message
  - The launcher's style picker shows the folder's own look first and picked, and asks before a preset replaces it
  - Setup asks whether the person wants a ready made look or their own, and the `style` skill covers taking colours from a logo or website
- **Slide backgrounds**: `Deck(background: SlideBackground.sky)` paints every page with the sky's gradient instead of the plain paper; `SlideBackground` is a theme extension, so thumbnails, handouts and the presenter view show it too. Decks without one look as before
- **Made with Presentor credit**: People who see a deck know which tool made it
  - `PresentorCredit`, the project mark and the words "Made with Presentor" in the muted text colour, at the bottom edge of a `ClosingSlide` and of the last page of an exported handout (unless that page is a `ClosingSlide` already); no other slide shows it
  - On by default; `Deck(credit: false)` turns it off everywhere, through `PresentorCreditScope`
- **Style basics**: A deck looks finished with no styling of its own and restyles in one line
  - `SlideColors`, a light and a dark `SlidePalette` as one preset: `sky` (the default, the colours of the sky ingredients), `ocean`, `ember` and `graphite`; every preset passes the contrast checks
  - `buildTheme(brightness, colors: ...)` and `Deck(colors: ...)` build the themes from a preset
  - `SlideTheme.numbers`, a text style for figures with digits of one width
  - `ContentSlide`, a template with a heading and one body centred in the room below it
  - `SlidePalette.onSecondaryShape` for text on a fill of the second shape colour
- **Web builds**: `flutter build web` of a launcher app compiles and presents a deck in the browser, in one window
  - `package:presentor/presentor.dart` no longer imports `dart:io` on the web; `HandoutRenderer` and the handout PDF exist only where `dart:io` does
  - On the web the launcher hides handout export and does not record rehearsals; the theme mode and the debug position are not remembered
- **Style ingredients**: New library `package:presentor/style.dart` with pieces of a sky look to compose per talk
  - `SkyLook` gathers the sky's colours from the slide theme
  - `SkyBackground` and `SkyPainter` paint the sky's gradient
  - `TileCanvas` strokes: `drawSky`, `drawTile`, `drawMosaic` and `drawBeam`
  - `TilePlanet`, a turning mosaic planet of sea and land, and `tileWaveAt` for shimmering sea tiles
  - `TileStars`, a seeded field of twinkling tile stars that step aside for what passes
- **Derived Signals**: New reactive signal type that recalculates only when dependencies change
  - `signals.derive()` method for creating derived signals
  - `ref.derive()` method available in animations
  - Automatic dependency tracking and cleanup
  - More efficient than computed signals for stable relationships
- **Computed Signals**: Enhanced signal type that recalculates on every tick
  - `signals.compute()` method for creating computed signals
  - Debouncing support with `debounceTime` parameter
  - Access to old value in compute function for accumulation patterns
  - Automatic tick-based recalculation
- **Signal System Enhancements**:
  - `DerivedSignalData` class for dependency-based computations
  - `ComputedSignalData` class for time-based computations
  - Improved dependency tracking and cleanup
  - Better performance characteristics for different use cases
- **Animation Features**:
  - Loop choreographer for repeating animations
  - Staggered performer for sequential animations with delays
  - Enhanced Matrix4 signal support with transformation utilities
- **Examples and Documentation**:
  - Derived signal example showing opacity inversion
  - Staggered animation examples
  - Loop animation examples
  - Comprehensive signal documentation

### Changed
- **Faster late starts**: A `Presentor` opened without a `playthrough`, on signals that hold nothing yet, shares `Playthrough.shared` of its slides and knobs, so opening the same list of slides again at any position, and the thumbnails and previews next to it, play the deck through only once. Signals that already hold a world still get a play of their own
  - `Playthrough.forgetSharedInReload()` forgets every shared play once per hot reload; `Presentation` and `SlideAtStage` call it from `reassemble`
- Reading and writing signals no longer allocates per write: a signal without dependents keeps no empty set, and nothing is notified without listeners
- `SlideTheme.of` makes the fallback tokens of a theme without its own once per theme

### Fixed
- **Code line numbers keep their room**: `SignaledCode` sizes its line numbers for the last line a typing or a morph reaches, so the code no longer shifts right when the typing reaches line 10 (`CodeText.reserve`, `CodeText.lastLineNumber`)
