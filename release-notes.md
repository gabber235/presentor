:robot: I have created a release *beep* *boop*
---


<details><summary>presentor: 1.0.0</summary>

## [1.0.0](https://github.com/gabber235/presentor/compare/presentor-v0.1.3...presentor-v1.0.0) (2026-12-24)


###   BREAKING CHANGES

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
</details>

<details><summary>presentor_cli: 1.0.0</summary>

## [1.0.0](https://github.com/gabber235/presentor/compare/presentor_cli-v0.1.3...presentor_cli-v1.0.0) (2026-12-24)


###   BREAKING CHANGES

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
</details>

<details><summary>presentor_launcher: 1.0.0</summary>

## [1.0.0](https://github.com/gabber235/presentor/compare/presentor_launcher-v0.1.3...presentor_launcher-v1.0.0) (2026-12-24)


###   BREAKING CHANGES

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
* **launcher:** the studio plays and swaps picks of sound kinds ([e9759c7](https://github.com/gabber235/presentor/commit/e9759c77b8d1c9849660d15ac30755a6dbb1e2bb))
* limit the studio and film mix to -1 dBFS ([3da25c2](https://github.com/gabber235/presentor/commit/3da25c2e5053ce4583f375d3f7a7c067c9fc5d82))
* render a pick's pitch shift once in Dart for the studio and the film ([e4f3e29](https://github.com/gabber235/presentor/commit/e4f3e29fba6548dde2e43fc631c36844588b6956))
* sounds of a beat are code clips, pins name the library ([abfe48e](https://github.com/gabber235/presentor/commit/abfe48e7176aef5f2dd716ea47002f6368de8459))
* **starlink:** time each of the three questions on its own ([5fc2dc9](https://github.com/gabber235/presentor/commit/5fc2dc91ac18744ddda75c1e086c768db5930336))
* **studio:** a studio mode in the launcher with the film's timeline, playback, editing, undo and voice takes ([eb82b2f](https://github.com/gabber235/presentor/commit/eb82b2fe9adf23351a8e70a110db848b70466765))
* **studio:** choose the part of any sound in the waveform editor ([07e12f9](https://github.com/gabber235/presentor/commit/07e12f9d81a0b35021a8ef2a9a046a98a466d7d6))
* **studio:** dock Freesound results, insert them in one press and keep headings in view ([4cf190a](https://github.com/gabber235/presentor/commit/4cf190a61d3026d5ccf90538f8d32004a71e2b9e))
* **studio:** drag notes and their edges as clips are dragged ([5a3ce35](https://github.com/gabber235/presentor/commit/5a3ce350e7de37e9bdf2319a0b305c1125b38742))
* **studio:** fade clips and give the timeline rows room ([4234afe](https://github.com/gabber235/presentor/commit/4234afe9dd104f2191a9b4084c97cf212d10442a))
* **studio:** fold the trim dock, give it a ruler and keep numbered names whole ([ce29ff8](https://github.com/gabber235/presentor/commit/ce29ff8f264fd950f244bb9a9259df81dc60bd95))
* **studio:** hang the note box from its spot and show whole notes on hover ([808e611](https://github.com/gabber235/presentor/commit/808e611d8892d7bcc749cd77da8a4247014fe62c))
* **studio:** hear a sound with the slide before placing it ([197b3cf](https://github.com/gabber235/presentor/commit/197b3cfa342835fc93b2ba7c8368b3ff4eac63c9))
* **studio:** jump inside a Freesound preview and insert from a row ([f45112c](https://github.com/gabber235/presentor/commit/f45112c7b57c5a38d43cb4e0d1ddd3353fd7d52c))
* **studio:** keep rows clear of headings and name the insert track ([95402c9](https://github.com/gabber235/presentor/commit/95402c95ebd06ff599e0c9776f49bec98e9706f6))
* **studio:** land every sound on the moment it is seen ([7913af0](https://github.com/gabber235/presentor/commit/7913af02ffe425bf1cec5530a44b3faaf8c9c9a8))
* **studio:** leave notes on sounds and moments for an agent to answer ([9e75418](https://github.com/gabber235/presentor/commit/9e75418f81d1ce1ad3f7a9bb3b7fb2e2834e76f3))
* **studio:** let a beat wait and link clips by dragging them up ([32a914a](https://github.com/gabber235/presentor/commit/32a914a24210250a35b8c6310bca86869ced89ed))
* **studio:** level sounds and music against the voice ([22a1880](https://github.com/gabber235/presentor/commit/22a1880298143da8c766ed02d2f04de4671538cb))
* **studio:** link audio clips, snap timing and edit waveforms in place ([d13ce73](https://github.com/gabber235/presentor/commit/d13ce73c510e6f06eec8109c77ded87d6af7da12))
* **studio:** move only the border of two stages with Shift ([6825f8f](https://github.com/gabber235/presentor/commit/6825f8f8397b2e70f86fcb8c142df44ace9d6af1))
* **studio:** name sounds by content, describe tables once, and play music on ([54e9f3c](https://github.com/gabber235/presentor/commit/54e9f3c2687c06c6cadf7d7a678af315f6b4f8ef))
* **studio:** name the sound in the trim dock and limit Freesound by length ([22aa2b0](https://github.com/gabber235/presentor/commit/22aa2b06c824121aaabf68ce8ae5d7479bedbd3e))
* **studio:** play a sound slower or faster at its own pitch ([2987bd0](https://github.com/gabber235/presentor/commit/2987bd03c6ac2a6f9f05b7c04ca65d62459cf460))
* **studio:** play linked sound live, fit sounds to beats and choose any sound ([29d2a0c](https://github.com/gabber235/presentor/commit/29d2a0c7791f06738c2730f8917a1b8237e20ffe))
* **studio:** play the slide on after a sound that is tried ([de50016](https://github.com/gabber235/presentor/commit/de50016a4a8192dd5cb17b9730804bf9a38346a4))
* **studio:** read studio.db directly in the launcher, deck tool and builds ([2290a9d](https://github.com/gabber235/presentor/commit/2290a9ddc3f1178e52e524747d18d5f752e4aece))
* **studio:** redesign the audio browser with a trim dock and steady rows ([b864788](https://github.com/gabber235/presentor/commit/b8647885f26dc91abc214cf45a9d7b4e8bdc9bde))
* **studio:** say how far an export is and how long it still takes ([cb7c96c](https://github.com/gabber235/presentor/commit/cb7c96c1223ee8f74a7ef8fbc43da6c780df55f9))
* **studio:** search Freesound in the audio browser and share added sounds through the library ([e6546eb](https://github.com/gabber235/presentor/commit/e6546eb4d7cf7d6289684681f0bf875c003f99c5))
* **studio:** search Freesound while typing and in Media, and jump inside any sound ([27277d7](https://github.com/gabber235/presentor/commit/27277d793d79ab30447078f0fc57ddde7d16ca61))
* **studio:** select several clips to move, note, mute or remove together ([47f038b](https://github.com/gabber235/presentor/commit/47f038b175f3f59fffcc1d4270e1faa061b381bc))
* **studio:** show the dragged side of a range and leave the playhead ([2673575](https://github.com/gabber235/presentor/commit/26735752fa4446ef1e04e98baabb92d723c7a676))
* **studio:** show where a sound belongs and mark Starlink's beats ([008ed4f](https://github.com/gabber235/presentor/commit/008ed4f6c42aacf45701484746ef51863d85cb7e))
* **studio:** speed for a stage, rows for overlapping beats ([53cd55e](https://github.com/gabber235/presentor/commit/53cd55e568c531e55910a2309e05d2ca89d82ef5))
* **studio:** stream Freesound previews and find sounds by purpose ([842b2c7](https://github.com/gabber235/presentor/commit/842b2c7243084ec0eb6846b4fb1bce7ecdbac5eb))


### Bug Fixes

* **animation:** carry the key scope on AnimationRef ([580ea39](https://github.com/gabber235/presentor/commit/580ea3999b2c8f0f9c47f4286193c8c7b629530b))
* **animation:** follow the second review of the stage blocks ([9ebdc8f](https://github.com/gabber235/presentor/commit/9ebdc8f18f30d7aca18e001cca1fa2fd158ecdc5))
* **animation:** one clock on whole frames, with steps that hold frame counts ([3cc43fe](https://github.com/gabber235/presentor/commit/3cc43feea23467fa147039beda52cfd3166f96ae)), refs [#24](https://github.com/gabber235/presentor/issues/24)
* **launcher:** a studio opened before the first read starts on the talk's start rows ([6b24390](https://github.com/gabber235/presentor/commit/6b243908dadf5958d35f483cf07b5aa263c00234))
* **launcher:** a studio that fails to let go still closes, and takes are measured off the UI thread ([bf36f44](https://github.com/gabber235/presentor/commit/bf36f441365e6c1d18dbd0dd7e255233deb6fd0e))
* **launcher:** build the studio timeline once per own edit ([71f44bc](https://github.com/gabber235/presentor/commit/71f44bcf2195df86bf669bcf677bf59b84f9db4f))
* **launcher:** group all film frame rates in one selector ([11591be](https://github.com/gabber235/presentor/commit/11591bed05cfcf88c67b81d25fb27f6041624a61))
* **launcher:** keep a take when the app quits while recording ([12be099](https://github.com/gabber235/presentor/commit/12be099165fde5c7cf890e0a1c0c95d64d9d9036))
* **launcher:** play every studio voice at unity per side ([673ea01](https://github.com/gabber235/presentor/commit/673ea019b5c72c1719cb296e7cffaaa7852101ba))
* **launcher:** show clip gain while dragging the inspector slider ([d5d1d6b](https://github.com/gabber235/presentor/commit/d5d1d6b3f494d23955709a63260abafd1dfc863e))
* **launcher:** studio undo keeps outside changes, missing audio mutes its clip, safe recording and one run path ([c38aa38](https://github.com/gabber235/presentor/commit/c38aa38f5b7f63ab2e8432ba99e37b2513d12438))
* **launcher:** toast an outside change an own studio edit reads first ([82177e0](https://github.com/gabber235/presentor/commit/82177e0b8e86b60bbd078c8cc062ea4b2ef1b50e))
* **launcher:** undo and redo wait for the edits sent before them ([c51c9d6](https://github.com/gabber235/presentor/commit/c51c9d63b0b7bed966e06dc5ff748070e45108d7))
* one pick row lookup for pins, pick cuts checked against the library ([1c6e2e8](https://github.com/gabber235/presentor/commit/1c6e2e8836f1fca94428bb21b613013675bc27e3))
* **release:** raise what the packages ask of each other with every release ([56e6f92](https://github.com/gabber235/presentor/commit/56e6f929085174fcae73cee59a3c089b2f198ed0))
* **studio:** connect macOS audio imports and separate scrubbing from range selection ([006d1c2](https://github.com/gabber235/presentor/commit/006d1c2573fe0f3554caca0d32784e5faa5e1bf0))
* **studio:** hear a sound to its end ([2ae6acf](https://github.com/gabber235/presentor/commit/2ae6acf3cebee6a562aa369a9937fb495c9f5553))
* **studio:** keep answers, conflicts, speeds and fades that edits lost ([b3b6ab9](https://github.com/gabber235/presentor/commit/b3b6ab9d141be8439f05bcb5705098048b0a299b))
* **studio:** keep the keys working after leaving a text field ([bb73953](https://github.com/gabber235/presentor/commit/bb7395371b894f94bbe146d833d0c11cdb0fe5e7))
* **studio:** one owner per studio file, row edits and field patches worked out in the write ([b46607c](https://github.com/gabber235/presentor/commit/b46607ca5825e20696354fcc7ba8e1a1915e673f))
* **studio:** one pure apply of a change for the store and the studio ([4f4854d](https://github.com/gabber235/presentor/commit/4f4854d131bcfbebc96cb2db4e8af05b0e92edb5))
* **studio:** one write model with versions, takes and sessions that outlive failures, the film on the timeline's clips ([753d491](https://github.com/gabber235/presentor/commit/753d491cb24e513c3588ee6d272165f6bfd2c14f))
* **studio:** redesign the Freesound search and show when a key is ready ([eaccf80](https://github.com/gabber235/presentor/commit/eaccf80127841aec453c59f9ef26282cad0fbcaa))
* **studio:** stop a stalled preview at once and keep the sound chooser open on a failure ([f7d2dd4](https://github.com/gabber235/presentor/commit/f7d2dd49ba54d47e69df8d32895b0a5427d22a99))
* **studio:** the studio shows an edit on the rows the file holds ([a6ee121](https://github.com/gabber235/presentor/commit/a6ee121e44b85f7d1525f8057d22e49d9a0e1fd6))


### Performance Improvements

* **studio:** follow a dragged stage in real time ([6d02997](https://github.com/gabber235/presentor/commit/6d0299777d7e77e65408cda5fce41e7ee6130f3a))
* **studio:** keep blocks that only shift along with a drag ([887e4e8](https://github.com/gabber235/presentor/commit/887e4e86748cf5c86eef29de51e863bdedb82421))


### Code Refactoring

* **animation:** merge Timing and knobs into Overrides ([32e01af](https://github.com/gabber235/presentor/commit/32e01af85e6bd92c2d7bc3ea833e52b8842de061))
* **timing:** overrides are one map of cells, from the studio file to the deck ([7240379](https://github.com/gabber235/presentor/commit/7240379c204f8f2bd25821f313a06e5e7fdccb86))
</details>

<details><summary>presentor_timing: 1.0.0</summary>

## [1.0.0](https://github.com/gabber235/presentor/compare/presentor_timing-v0.1.3...presentor_timing-v1.0.0) (2026-12-24)


###   BREAKING CHANGES

* **studio:** AppliedChange holds the rows the file holds after it (rows) and how many rows it put or removed (count); its layer is derived. StudioFileRead carries rows, a StudioFile gives the rows it was last told of, and StudioController takes no live layer.
* **studio:** one pure apply of a change for the store and the studio
* **studio:** StudioVersion, StudioSnapshot, StudioStore.snapshot and StudioChange's whole flag are removed; StudioChange is built from row edits, and StudioStore.changes yields studio layers.
* **studio:** Deck.studio and Deck.withStudio take a StudioLayer, followStudios and studioFromDefine give StudioLayer values, and the PRESENTOR_STUDIO define holds each talk's layer as JSON. StudioSound is keyed by hash, name and format instead of a file path; the sound command and its --ours and --theirs flags are gone; filmClips returns the placed clips and ClipTrack.filmed is now playsOn. Schema 3 files of earlier development builds of this branch need their studio.db written again.
* **studio:** the studio schema 3 is reshaped into sounds and clips with typed conflicts; PresentationCueListener takes (key, kind, at); the clip commands take sound=, in= and out=, and a voice's id is its stage.
* **timing:** Overrides takes one map of cells in place of knobs, beats, marks and holds, such as  Overrides({StudioSetting.hold.on("Launch/liftoff"): 6.seconds}), and is read with valueOf(setting, key). presentor studio set and unset name the setting of each key.

### Features

* beats hit sound kinds that pick from a folder library ([bf25af9](https://github.com/gabber235/presentor/commit/bf25af97fffe68655ed6168a6a72c9c5fc23a36c))
* render a pick's pitch shift once in Dart for the studio and the film ([e4f3e29](https://github.com/gabber235/presentor/commit/e4f3e29fba6548dde2e43fc631c36844588b6956))
* sounds of a beat are code clips, pins name the library ([abfe48e](https://github.com/gabber235/presentor/commit/abfe48e7176aef5f2dd716ea47002f6368de8459))
* **starlink:** time each of the three questions on its own ([5fc2dc9](https://github.com/gabber235/presentor/commit/5fc2dc91ac18744ddda75c1e086c768db5930336))
* **studio:** choose the part of any sound in the waveform editor ([07e12f9](https://github.com/gabber235/presentor/commit/07e12f9d81a0b35021a8ef2a9a046a98a466d7d6))
* **studio:** clips of audio tied to keys, with voice holds ([9c1a6c4](https://github.com/gabber235/presentor/commit/9c1a6c4f3a2c15905dd20a931f1b10e3c48ce674))
* **studio:** fade clips and give the timeline rows room ([4234afe](https://github.com/gabber235/presentor/commit/4234afe9dd104f2191a9b4084c97cf212d10442a))
* **studio:** keep narration and linked clips in sync across edits ([fac40bb](https://github.com/gabber235/presentor/commit/fac40bb0c715367a5fc672ffe3b33009975a1a88))
* **studio:** keep sounds apart from clips, with typed conflicts ([a75f97c](https://github.com/gabber235/presentor/commit/a75f97c2c858e264eb70de132bd851789c531a3d))
* **studio:** keep sounds until a prune and merge by table descriptions ([71f4ea5](https://github.com/gabber235/presentor/commit/71f4ea51bb57ea802008790254190159c3535b56))
* **studio:** land every sound on the moment it is seen ([7913af0](https://github.com/gabber235/presentor/commit/7913af02ffe425bf1cec5530a44b3faaf8c9c9a8))
* **studio:** leave notes on sounds and moments for an agent to answer ([9e75418](https://github.com/gabber235/presentor/commit/9e75418f81d1ce1ad3f7a9bb3b7fb2e2834e76f3))
* **studio:** let a beat wait and link clips by dragging them up ([32a914a](https://github.com/gabber235/presentor/commit/32a914a24210250a35b8c6310bca86869ced89ed))
* **studio:** level sounds and music against the voice ([22a1880](https://github.com/gabber235/presentor/commit/22a1880298143da8c766ed02d2f04de4671538cb))
* **studio:** link audio clips, snap timing and edit waveforms in place ([d13ce73](https://github.com/gabber235/presentor/commit/d13ce73c510e6f06eec8109c77ded87d6af7da12))
* **studio:** name sounds by content, describe tables once, and play music on ([54e9f3c](https://github.com/gabber235/presentor/commit/54e9f3c2687c06c6cadf7d7a678af315f6b4f8ef))
* **studio:** one store write per studio change with its undo, one mix plan and one silence rule ([286afad](https://github.com/gabber235/presentor/commit/286afad447a28f3d62d7b5f97c72a5b76929c950))
* **studio:** play linked sound live, fit sounds to beats and choose any sound ([29d2a0c](https://github.com/gabber235/presentor/commit/29d2a0c7791f06738c2730f8917a1b8237e20ffe))
* **studio:** say how far an export is and how long it still takes ([cb7c96c](https://github.com/gabber235/presentor/commit/cb7c96c1223ee8f74a7ef8fbc43da6c780df55f9))
* **studio:** show where a sound belongs and mark Starlink's beats ([008ed4f](https://github.com/gabber235/presentor/commit/008ed4f6c42aacf45701484746ef51863d85cb7e))
* **studio:** speed for a stage, rows for overlapping beats ([53cd55e](https://github.com/gabber235/presentor/commit/53cd55e568c531e55910a2309e05d2ca89d82ef5))
* **timing:** pure Dart presentor_timing package ([8dbc8ed](https://github.com/gabber235/presentor/commit/8dbc8ed570af00a4a17a66fdcce77776a9d4fdff))


### Bug Fixes

* **launcher:** a studio opened before the first read starts on the talk's start rows ([6b24390](https://github.com/gabber235/presentor/commit/6b243908dadf5958d35f483cf07b5aa263c00234))
* **launcher:** toast an outside change an own studio edit reads first ([82177e0](https://github.com/gabber235/presentor/commit/82177e0b8e86b60bbd078c8cc062ea4b2ef1b50e))
* one pick row lookup for pins, pick cuts checked against the library ([1c6e2e8](https://github.com/gabber235/presentor/commit/1c6e2e8836f1fca94428bb21b613013675bc27e3))
* **studio:** keep answers, conflicts, speeds and fades that edits lost ([b3b6ab9](https://github.com/gabber235/presentor/commit/b3b6ab9d141be8439f05bcb5705098048b0a299b))
* **studio:** keep the waits of the voice out of live presenting ([f70418f](https://github.com/gabber235/presentor/commit/f70418f846328b990944ddf59347f2c97558fd69))
* **studio:** one owner per studio file, row edits and field patches worked out in the write ([b46607c](https://github.com/gabber235/presentor/commit/b46607ca5825e20696354fcc7ba8e1a1915e673f))
* **studio:** one pure apply of a change for the store and the studio ([4f4854d](https://github.com/gabber235/presentor/commit/4f4854d131bcfbebc96cb2db4e8af05b0e92edb5))
* **studio:** one write model with versions, takes and sessions that outlive failures, the film on the timeline's clips ([753d491](https://github.com/gabber235/presentor/commit/753d491cb24e513c3588ee6d272165f6bfd2c14f))
* **studio:** the studio shows an edit on the rows the file holds ([a6ee121](https://github.com/gabber235/presentor/commit/a6ee121e44b85f7d1525f8057d22e49d9a0e1fd6))
* **timing:** a pick's whole level never lifts its peak above -1 dBFS ([92a8ef8](https://github.com/gabber235/presentor/commit/92a8ef8e6f5d15fc128be1ef9f36bbe619502630))
* **timing:** evening a sound never lifts its peak above -1 dBFS ([570455b](https://github.com/gabber235/presentor/commit/570455be964eb7beaa0b063b61f6fe3a356a89c3))


### Code Refactoring

* **timing:** overrides are one map of cells, from the studio file to the deck ([7240379](https://github.com/gabber235/presentor/commit/7240379c204f8f2bd25821f313a06e5e7fdccb86))
</details>

<details><summary>presentor_studio: 1.0.0</summary>

## [1.0.0](https://github.com/gabber235/presentor/compare/presentor_studio-v0.1.3...presentor_studio-v1.0.0) (2026-12-24)


###   BREAKING CHANGES

* **studio:** AppliedChange holds the rows the file holds after it (rows) and how many rows it put or removed (count); its layer is derived. StudioFileRead carries rows, a StudioFile gives the rows it was last told of, and StudioController takes no live layer.
* **studio:** one pure apply of a change for the store and the studio
* **studio:** StudioVersion, StudioSnapshot, StudioStore.snapshot and StudioChange's whole flag are removed; StudioChange is built from row edits, and StudioStore.changes yields studio layers.
* **studio:** Deck.studio and Deck.withStudio take a StudioLayer, followStudios and studioFromDefine give StudioLayer values, and the PRESENTOR_STUDIO define holds each talk's layer as JSON. StudioSound is keyed by hash, name and format instead of a file path; the sound command and its --ours and --theirs flags are gone; filmClips returns the placed clips and ClipTrack.filmed is now playsOn. Schema 3 files of earlier development builds of this branch need their studio.db written again.
* **studio:** the studio schema 3 is reshaped into sounds and clips with typed conflicts; PresentationCueListener takes (key, kind, at); the clip commands take sound=, in= and out=, and a voice's id is its stage.
* **timing:** Overrides takes one map of cells in place of knobs, beats, marks and holds, such as  Overrides({StudioSetting.hold.on("Launch/liftoff"): 6.seconds}), and is read with valueOf(setting, key). presentor studio set and unset name the setting of each key.
* **studio:** StudioKey, StudioTimes and the stages, beats and marks tables are gone; a studio file is read through StudioStore and StudioSetting. The conflicts text file is no longer written, and presentor generate no longer writes studio.g.dart.
* **studio:** StudioStore.open no longer makes a missing file; use StudioStore.create to write a talk's first studio file.

### Features

* beats hit sound kinds that pick from a folder library ([bf25af9](https://github.com/gabber235/presentor/commit/bf25af97fffe68655ed6168a6a72c9c5fc23a36c))
* **cli:** presentor studio clip add, set and rm ([bd26f2e](https://github.com/gabber235/presentor/commit/bd26f2e94904d41a65a59210fc9598df2e2010c0))
* render a pick's pitch shift once in Dart for the studio and the film ([e4f3e29](https://github.com/gabber235/presentor/commit/e4f3e29fba6548dde2e43fc631c36844588b6956))
* sounds of a beat are code clips, pins name the library ([abfe48e](https://github.com/gabber235/presentor/commit/abfe48e7176aef5f2dd716ea47002f6368de8459))
* **studio:** add the studio store package ([8a5d02b](https://github.com/gabber235/presentor/commit/8a5d02b8ea17c8f064123543719e87a45590ea68))
* **studio:** clips of audio tied to keys, with voice holds ([9c1a6c4](https://github.com/gabber235/presentor/commit/9c1a6c4f3a2c15905dd20a931f1b10e3c48ce674))
* **studio:** keep narration and linked clips in sync across edits ([fac40bb](https://github.com/gabber235/presentor/commit/fac40bb0c715367a5fc672ffe3b33009975a1a88))
* **studio:** keep sounds apart from clips, with typed conflicts ([a75f97c](https://github.com/gabber235/presentor/commit/a75f97c2c858e264eb70de132bd851789c531a3d))
* **studio:** keep sounds until a prune and merge by table descriptions ([71f4ea5](https://github.com/gabber235/presentor/commit/71f4ea51bb57ea802008790254190159c3535b56))
* **studio:** land every sound on the moment it is seen ([7913af0](https://github.com/gabber235/presentor/commit/7913af02ffe425bf1cec5530a44b3faaf8c9c9a8))
* **studio:** leave notes on sounds and moments for an agent to answer ([9e75418](https://github.com/gabber235/presentor/commit/9e75418f81d1ce1ad3f7a9bb3b7fb2e2834e76f3))
* **studio:** let a beat wait and link clips by dragging them up ([32a914a](https://github.com/gabber235/presentor/commit/32a914a24210250a35b8c6310bca86869ced89ed))
* **studio:** level sounds and music against the voice ([22a1880](https://github.com/gabber235/presentor/commit/22a1880298143da8c766ed02d2f04de4671538cb))
* **studio:** name sounds by content, describe tables once, and play music on ([54e9f3c](https://github.com/gabber235/presentor/commit/54e9f3c2687c06c6cadf7d7a678af315f6b4f8ef))
* **studio:** one settings table with conflicts kept in the file ([9a03b2c](https://github.com/gabber235/presentor/commit/9a03b2c4b0abfee0e893f8eb468eae39301912d4))
* **studio:** one store write per studio change with its undo, one mix plan and one silence rule ([286afad](https://github.com/gabber235/presentor/commit/286afad447a28f3d62d7b5f97c72a5b76929c950))
* **studio:** play linked sound live, fit sounds to beats and choose any sound ([29d2a0c](https://github.com/gabber235/presentor/commit/29d2a0c7791f06738c2730f8917a1b8237e20ffe))
* **studio:** search Freesound in the audio browser and share added sounds through the library ([e6546eb](https://github.com/gabber235/presentor/commit/e6546eb4d7cf7d6289684681f0bf875c003f99c5))


### Bug Fixes

* **release:** raise what the packages ask of each other with every release ([56e6f92](https://github.com/gabber235/presentor/commit/56e6f929085174fcae73cee59a3c089b2f198ed0))
* **studio:** follow a replaced file without making or migrating it ([4ad93c6](https://github.com/gabber235/presentor/commit/4ad93c66be35382bc0452521b4461e371ec9c423))
* **studio:** keep answers, conflicts, speeds and fades that edits lost ([b3b6ab9](https://github.com/gabber235/presentor/commit/b3b6ab9d141be8439f05bcb5705098048b0a299b))
* **studio:** keep the journal of a write in memory ([1355201](https://github.com/gabber235/presentor/commit/13552010258df6fdfe5f4bc0ebf79fa439c1a979))
* **studio:** measure a mono sound's loudness as both sides ([8b4c97f](https://github.com/gabber235/presentor/commit/8b4c97f224f8af0e62303f84901051bd1c505868))
* **studio:** one owner per studio file, row edits and field patches worked out in the write ([b46607c](https://github.com/gabber235/presentor/commit/b46607ca5825e20696354fcc7ba8e1a1915e673f))
* **studio:** one pure apply of a change for the store and the studio ([4f4854d](https://github.com/gabber235/presentor/commit/4f4854d131bcfbebc96cb2db4e8af05b0e92edb5))
* **studio:** one write model with versions, takes and sessions that outlive failures, the film on the timeline's clips ([753d491](https://github.com/gabber235/presentor/commit/753d491cb24e513c3588ee6d272165f6bfd2c14f))
* **studio:** stop a stalled preview at once and keep the sound chooser open on a failure ([f7d2dd4](https://github.com/gabber235/presentor/commit/f7d2dd49ba54d47e69df8d32895b0a5427d22a99))
* **studio:** the studio shows an edit on the rows the file holds ([a6ee121](https://github.com/gabber235/presentor/commit/a6ee121e44b85f7d1525f8057d22e49d9a0e1fd6))
* **timing:** evening a sound never lifts its peak above -1 dBFS ([570455b](https://github.com/gabber235/presentor/commit/570455be964eb7beaa0b063b61f6fe3a356a89c3))


### Code Refactoring

* **timing:** overrides are one map of cells, from the studio file to the deck ([7240379](https://github.com/gabber235/presentor/commit/7240379c204f8f2bd25821f313a06e5e7fdccb86))
</details>

<details><summary>presentor_test: 1.0.0</summary>

## [1.0.0](https://github.com/gabber235/presentor/compare/presentor_test-v0.1.3...presentor_test-v1.0.0) (2026-12-24)


###   BREAKING CHANGES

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
</details>

---
This PR was generated with [Release Please](https://github.com/googleapis/release-please). See [documentation](https://github.com/googleapis/release-please#release-please).