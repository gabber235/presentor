# Changelog

## [1.0.0](https://github.com/gabber235/presentor/compare/presentor_timing-v0.1.3...presentor_timing-v1.0.0) (2026-12-24)


### ⚠ BREAKING CHANGES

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

## 0.1.3

* First release: script keys, the settings a key can take and `Overrides`, the one map of cells a deck plays with.
