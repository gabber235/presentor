import "package:presentor_timing/presentor_timing.dart";
import "package:test/test.dart";

final _hash = "a" * 64;

StudioSound _sound({Duration length = const Duration(seconds: 2)}) =>
    StudioSound(hash: _hash, name: "tick", format: "wav", length: length);

/// The clips table with one more column, a fade, as a later Presentor may
/// add it: one new member and nothing else.
enum _FadedClip with StudioColumn {
  id("id", "id", StudioValue.label, isKey: true),
  key("key", "key", StudioValue.label),
  track("track", "track", StudioValue.label),
  sound("sound", "sound", StudioValue.label, references: "sounds"),
  offset("offset_ms", "offset", StudioValue.offset, fallback: Duration.zero),
  gain("gain_db", "gain", StudioValue.decibels, fallback: 0.0),
  cutIn("in_ms", "in", StudioValue.duration, optional: true),
  cutOut("out_ms", "out", StudioValue.duration, optional: true),
  fade("fade_ms", "fade", StudioValue.duration, fallback: Duration.zero);

  const _FadedClip(
    this.columnName,
    this.word,
    this.kind, {
    this.isKey = false,
    this.optional = false,
    this.fallback,
    this.references,
  });

  @override
  final String columnName;
  @override
  final String word;
  @override
  final StudioValue kind;
  @override
  final bool isKey;
  @override
  final bool optional;
  @override
  final Object? fallback;
  @override
  final String? references;
}

void main() {
  group("every studio table described once", () {
    test("each table's schema comes from its columns", () {
      expect(
        StudioTable.settings.schema,
        "CREATE TABLE settings (key TEXT NOT NULL, setting TEXT NOT NULL, "
        "value NOT NULL, PRIMARY KEY (key, setting))",
        reason: "the settings table should keep the schema files have had",
      );
      for (final table in StudioTable.all) {
        for (final column in table.columns) {
          expect(
            table.schema,
            contains(column.columnName),
            reason:
                "the schema of ${table.name} should make ${column.columnName}",
          );
        }
        expect(
          StudioTable.called(table.name),
          same(table),
          reason: "each table should be found by its name",
        );
      }
    });

    test("a clip round trips through its row and JSON by its columns", () {
      final clip = StudioClip(
        id: "tick",
        track: ClipTrack.sound,
        key: "Launch/fall/bounce/drop",
        sound: TalkSound(_sound()),
        offset: -40.ms,
        gain: -6,
        cutIn: 100.ms,
        cutOut: 900.ms,
        fadeIn: 120.ms,
        fadeOut: 250.ms,
      );
      final row = clip.toRow();

      expect(row.keys.toSet(), {
        for (final field in ClipField.values) field.columnName,
      }, reason: "the row should hold one value per described column");
      expect(
        StudioClip.ofRow(row, {_hash: _sound()}),
        clip,
        reason: "the clip should read back from its row",
      );
      final layer = StudioLayer(
        Overrides({StudioSetting.hold.on("Launch/intro"): 2.seconds}),
        [clip],
      );
      expect(
        StudioLayer.fromJson(layer.toJson()),
        layer,
        reason: "the whole layer should read back from its JSON",
      );
    });

    test("a row that does not read names its column", () {
      expect(
        () => StudioTable.clips.valuesOf({
          ...StudioClip(
            track: ClipTrack.voice,
            key: "Launch/intro",
            sound: TalkSound(_sound()),
          ).toRow(),
          "gain_db": "loud",
        }),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            "message",
            contains("gain"),
          ),
        ),
        reason: "an unreadable value should say which column it is",
      );
    });

    test("a column added to a description reaches the schema, an older "
        "file, the row codec, the display and the commands", () {
      const table = StudioTable(
        "clips",
        _FadedClip.values,
        commands: NounCommands("clip"),
      );
      final values = {
        _FadedClip.id: "tick",
        _FadedClip.key: "Launch/intro",
        _FadedClip.track: "sound",
        _FadedClip.sound: _hash,
        _FadedClip.offset: Duration.zero,
        _FadedClip.gain: 0.0,
        _FadedClip.cutIn: null,
        _FadedClip.cutOut: null,
        _FadedClip.fade: 120.ms,
      };

      expect(
        table.schema,
        contains("fade_ms INTEGER NOT NULL DEFAULT 0"),
        reason: "the schema should make the new column",
      );
      expect(
        table.alterations({
          for (final column in StudioTable.clips.columns) column.columnName,
        }),
        ["ALTER TABLE clips ADD COLUMN fade_ms INTEGER NOT NULL DEFAULT 0"],
        reason: "a file without the column should get it added",
      );
      final row = table.rowOf(values);
      expect(
        row["fade_ms"],
        120,
        reason: "the row should store the new column",
      );
      expect(
        table.valuesOf(row),
        values,
        reason: "the row should read back with the new column",
      );
      expect(
        table.valuesOf({...row}..remove("fade_ms"))[_FadedClip.fade],
        Duration.zero,
        reason: "a row of an older file should read the column's fallback",
      );
      expect(
        table.wordsOf(row),
        contains("fade=120ms"),
        reason: "a conflict should show the new column as it is written",
      );
      expect(
        table.putWords("intro", ["tick"], row),
        containsAllInOrder(["clip", "put", "intro", "tick", "fade=120ms"]),
        reason: "the command that writes the row should carry the new column",
      );
      expect(table.cellWords("intro", ["tick"], "fade_ms", 120), [
        "clip",
        "set",
        "intro",
        "tick",
        "fade=120ms",
      ], reason: "the command that sets the new column should name its word");
    });

    test("settings commands name the setting of the key", () {
      final table = StudioTable.settings;

      expect(
        [
          table.cellWords("intro", ["Launch/intro", "hold"], "value", 6000),
          table.removeWords("intro", ["Launch/intro", "hold"]),
          table.putWords(
            "intro",
            ["Launch/intro", "hold"],
            {"key": "Launch/intro", "setting": "hold", "value": 6000},
          ),
        ],
        [
          ["set", "intro", "Launch/intro", "hold=6000ms"],
          ["unset", "intro", "Launch/intro:hold"],
          ["set", "intro", "Launch/intro", "hold=6000ms"],
        ],
        reason: "a setting is set and unset by its key and name",
      );
    });

    test("only the sounds are facts of their key", () {
      expect(
        [
          for (final table in StudioTable.all)
            if (table.facts) table.name,
        ],
        ["sounds"],
        reason: "a sound is its audio, so its row is the same on every branch",
      );
    });
  });

  group("sounds by content", () {
    test("a sound is named by the hash of its audio", () {
      final sound = _sound();

      expect(
        sound.file,
        "audio/$_hash.wav",
        reason: "the audio's file should be named by its hash",
      );
      expect(
        () => StudioSound(
          hash: "liftoff",
          name: "liftoff",
          format: "wav",
          length: 1.seconds,
        ),
        throwsFormatException,
        reason: "a sound is keyed by a sha256 hash, never by a name",
      );
    });
  });
}
