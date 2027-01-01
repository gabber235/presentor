import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

const _drop = "Launch/fall/drop";

StudioSound _sound(String letter, String name, {Duration? hit}) => StudioSound(
  hash: letter * 64,
  name: name,
  format: "wav",
  length: 900.ms,
  hit: hit,
);

final _thud = _sound("a", "thud", hit: 100.ms);
final _knock = _sound("b", "knock", hit: 300.ms);
final _boom = _sound("c", "boom", hit: 50.ms);

final _library = SoundLibrary(
  {
    for (final sound in [_thud, _knock, _boom]) sound.hash: sound,
  },
  {
    "impact": [_thud.hash],
  },
);

StudioRows _rows({
  List<StudioClip> clips = const [],
  List<StudioNote> notes = const [],
}) => StudioRows({
  StudioTable.sounds.name: [_thud.toRow()],
  StudioTable.clips.name: [for (final clip in clips) clip.toRow()],
  StudioTable.notes.name: [for (final note in notes) note.toRow()],
});

String _audio(StudioSound sound) => "sounds/${sound.file}";

extension on StudioRows {
  StudioChange offer(String id, List<StudioSound> sounds) => offering(
    note(id)!,
    sounds,
    library: _library,
    audio: _audio,
    reply: "Shorter",
  );

  StudioChange choose(String id, StudioSound? sound) =>
      choosing(note(id)!, sound, library: _library, audio: _audio);

  StudioRows after(StudioChange change) => apply(change).rows;
}

void main() {
  final placed = StudioClip(
    id: "thud",
    track: ClipTrack.sound,
    key: _drop,
    offset: 400.ms,
    gain: -3,
    sound: TalkSound(_thud),
  );

  test("a note reads back from its row, and an empty text is none", () {
    final note = StudioNote(
      id: "4",
      key: _drop,
      offset: -20.ms,
      length: 2.seconds,
      clip: "thud",
      text: "too loud",
      state: NoteState.check,
      reply: "a softer one",
      before: StudioNote.nothing,
      sounds: [_knock.hash, _boom.hash],
    );

    expect(
      StudioNote.ofRow(note.toRow()),
      note,
      reason: "every value of a note should survive the file",
    );
    expect(
      StudioNote.ofRow(note.copyWith(text: () => "  ").toRow()).text,
      isNull,
      reason: "a note without words should say to just replace the sound",
    );
  });

  test("a note row that does not read is reported and left out", () {
    final row = StudioNote(id: "1", key: _drop).toRow()
      ..[NoteField.state.columnName] = "later";
    final rows = StudioRows({
      StudioTable.notes.name: [row],
    });

    expect(rows.notes, isEmpty, reason: "an unknown state should not read");
    expect(
      rows.unread.single.table.name,
      StudioTable.notes.name,
      reason: "the row should be named as one that does not read",
    );
  });

  test("notes count on from the highest number", () {
    expect(_rows().nextNoteId, "1", reason: "the first note should be 1");
    final rows = _rows(
      notes: [
        for (final id in ["10", "2"]) StudioNote(id: id, key: _drop),
      ],
    );
    expect(rows.nextNoteId, "11", reason: "10 is the highest number in use");
    expect(
      [for (final note in rows.notes) note.id],
      ["2", "10"],
      reason: "notes should be in the order of their numbers",
    );
  });

  test("a note moves with its beat, and falls back to what is around it", () {
    final note = StudioNote(id: "1", key: "$_drop@land", offset: 30.ms);

    expect(
      note.startIn({"Launch/fall": 1.seconds, "$_drop@land": 5.seconds}),
      5.seconds + 30.ms,
      reason: "a note should be its offset after its key",
    );
    expect(
      note.startIn({"Launch/fall": 1.seconds}),
      1.seconds,
      reason: "a note whose beat is gone should stay with its stage",
    );
  });

  test("an offer replaces a placed sound and keeps the moment it hits", () {
    final rows = _rows(
      clips: [placed],
      notes: [StudioNote(id: "1", key: _drop, offset: 400.ms, clip: "thud")],
    );

    final change = rows.offer("1", [_knock, _boom]);
    final offered = rows.after(change);
    final clip = offered.layer.clips.single;

    expect(clip.sound, TalkSound(_knock), reason: "the best sound should play");
    expect(
      clip.offset,
      200.ms,
      reason: "the knock hits 200 ms later in its file, so it starts earlier",
    );
    expect(clip.gain, -3, reason: "the level of the clip should stay");
    expect(change.audio, {
      _knock.hash: _audio(_knock),
    }, reason: "the talk should take a copy of the audio it plays itself");
    final note = offered.note("1")!;
    expect(note.state, NoteState.check, reason: "the presenter is up next");
    expect(note.reply, "Shorter", reason: "the note should hold the reply");
    expect(note.keeps, {
      _knock.hash,
      _boom.hash,
      _thud.hash,
    }, reason: "a prune should keep the offered sounds and the one before");

    final other = offered.after(offered.choose("1", _boom));
    expect(
      other.layer.clips.single.offset,
      450.ms,
      reason: "the runner up should hit at the same moment",
    );
    expect(
      other.after(other.choose("1", null)).layer.clips.single,
      placed,
      reason: "the clip from before should come back exactly",
    );
  });

  test("an offer pins the pick of a beat, and going back unpins it", () {
    final rows = _rows(
      notes: [StudioNote(id: "1", key: _drop, clip: _drop)],
    );

    final offered = rows.after(rows.offer("1", [_boom]));

    expect(
      offered.layer.clips.single.sound,
      PinnedSound(_boom.hash),
      reason: "a pick should be pinned to the library's sound",
    );
    expect(
      offered.after(offered.choose("1", null)).layer.clips,
      isEmpty,
      reason: "without a row before, the library should pick again",
    );
  });

  test("an offer for a missing sound adds one that hits at the note", () {
    final rows = _rows(
      clips: [placed],
      notes: [StudioNote(id: "1", key: _drop, offset: 1.seconds)],
    );

    final offered = rows.after(rows.offer("1", [_thud, _boom]));
    final added = offered.layer.clips.last;

    expect(added.id, "thud_2", reason: "the id thud is taken");
    expect(added.offset, 900.ms, reason: "its hit should land on the note");
    expect(
      offered.note("1")!.clip,
      "thud_2",
      reason: "the note should now be about the new sound",
    );
    final silent = offered.after(offered.choose("1", null));
    expect(silent.layer.clips, [
      placed,
    ], reason: "without the answer there should be no new sound");
    expect(
      silent.after(silent.choose("1", _boom)).layer.clips.first.sound,
      TalkSound(_boom),
      reason: "a runner up should be tried from silence too",
    );
  });

  test("a second answer keeps what was there before the first", () {
    final rows = _rows(
      clips: [placed],
      notes: [StudioNote(id: "1", key: _drop, clip: "thud")],
    );

    final once = rows.after(rows.offer("1", [_knock]));
    final twice = once.after(once.offer("1", [_boom]));

    expect(
      twice.after(twice.choose("1", null)).layer.clips.single,
      placed,
      reason: "going back should skip every answer",
    );
  });

  test("a note changed while an agent answers it keeps the answer", () {
    final asked = StudioNote(id: "1", key: _drop, clip: "thud", text: "Lower");
    final rows = _rows(clips: [placed], notes: [asked]);
    final answered = rows.after(rows.offer("1", [_knock]));

    final later = answered.after(
      StudioChange([
        RowEdit.noteChange(asked, asked.copyWith(text: () => "Much lower")),
      ]),
    );

    final note = later.note("1")!;
    expect(note.text, "Much lower", reason: "the new words should be written");
    expect(note.state, NoteState.check, reason: "the answer should stand");
    expect(note.sounds, [_knock.hash], reason: "the offer should stay");

    final moved = answered.apply(
      StudioChange([
        RowEdit.noteChange(asked, asked.copyWith(clip: () => "other")),
      ]),
    );
    expect(
      moved.skipped.edits,
      hasLength(1),
      reason: "what was there before the answer belongs to the clip it is on",
    );
  });

  test("a key without a round stops music at its first round after it", () {
    final song = StudioClip(
      id: "song",
      key: "Launch/intro",
      track: ClipTrack.music,
      sound: TalkSound(_thud),
      until: "Launch/fall/bounce/drop",
    );
    final starts = {
      "Launch/intro": 0.ms,
      "Launch/fall/bounce#2/drop": 900.ms,
      "Launch/fall/bounce#1/drop": 600.ms,
    };

    expect(
      [
        for (final start in [0.ms, 700.ms])
          song.stopAfter(start, starts, key: "Launch/intro")?.value,
      ],
      [600.ms, 900.ms],
      reason: "each round counts, the first after the music started",
    );
    expect(
      song.stopAfter(1.seconds, starts, key: "Launch/intro"),
      isNull,
      reason: "a round before the music starts should not stop it",
    );
  });

  test("a note is about its clip and every round of its pick", () {
    final note = StudioNote(id: "1", key: _drop, clip: "Launch/fall/hop/land");

    expect(
      note.isOn(clip: "x", key: "Launch/fall/hop#2/land", pick: true),
      isTrue,
      reason: "a pick without rounds should cover each round",
    );
    expect(
      note.isOn(clip: "x", key: "Launch/fall/hop#2/land", pick: false),
      isFalse,
      reason: "another clip on that beat is not what the note is about",
    );
  });
}
