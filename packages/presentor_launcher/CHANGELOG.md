# Changelog

## [1.0.0](https://github.com/gabber235/presentor/compare/presentor_launcher-v0.1.3...presentor_launcher-v1.0.0) (2026-12-24)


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
