import "dart:math";
import "dart:typed_data";

/// Half open source interval in milliseconds.
typedef MediaRange = ({int start, int end});

/// Descriptive words are independent of groups that choose sounds for cues.
Set<String> mediaWords(String name) {
  const aliases = {
    "swoosh": "whoosh",
    "swish": "whoosh",
    "sweep": "whoosh",
    "sweeps": "whoosh",
    "swooshes": "whoosh",
    "riser": "rise",
    "woosh": "whoosh",
    "powerup": "rise",
    "phaserup": "rise",
    "drop": "pop",
    "vox": "voice",
    "vo": "voice",
    "bgm": "music",
    "sfx": "effect",
    "hit": "impact",
    "punch": "punch",
    "footsteps": "footsteps",
  };
  const words = {
    "air",
    "ping",
    "gust",
    "drone",
    "launch",
    "countdown",
    "engine",
    "alarm",
    "vocal",
    "instrumental",
    "background",
    "cinematic",
    "electronic",
    "acoustic",
    "percussion",
    "logo",
    "pulse",
    "sparkle",
    "fade",
    "reverb",
    "static",
    "noise",
    "interface",
    "mechanical",
    "glitchy",
    "click",
    "impact",
    "pop",
    "rise",
    "tick",
    "whoosh",
    "transition",
    "reveal",
    "move",
    "wipe",
    "grow",
    "fall",
    "slide",
    "zoom",
    "spin",
    "bounce",
    "snap",
    "open",
    "close",
    "success",
    "error",
    "notification",
    "alert",
    "chime",
    "bell",
    "beep",
    "blip",
    "tap",
    "button",
    "switch",
    "keyboard",
    "typing",
    "glitch",
    "explosion",
    "rumble",
    "boom",
    "crash",
    "thud",
    "drum",
    "bass",
    "piano",
    "wood",
    "metal",
    "glass",
    "paper",
    "plastic",
    "water",
    "wind",
    "rain",
    "fire",
    "nature",
    "birds",
    "crowd",
    "applause",
    "traffic",
    "space",
    "rocket",
    "laser",
    "voice",
    "narration",
    "speech",
    "dialogue",
    "music",
    "loop",
    "bed",
    "ambient",
    "ambience",
    "intro",
    "outro",
    "stinger",
    "effect",
    "ui",
    "sci-fi",
    "digital",
    "soft",
    "heavy",
    "light",
    "sharp",
    "deep",
    "bright",
    "dark",
    "warm",
    "airy",
    "short",
    "long",
    "fast",
    "slow",
    "reverse",
    "clean",
    "distorted",
    "echo",
  };
  final parts = name
      .replaceAllMapped(RegExp("([a-z])([A-Z])"), (m) => "${m[1]} ${m[2]}")
      .toLowerCase()
      .split(RegExp("[^a-z]+"));
  return {
    for (final word in [
      ...parts,
      for (var i = 1; i < parts.length; i++) parts[i - 1] + parts[i],
    ])
      if (words.contains(word) || aliases.containsKey(word))
        aliases[word] ?? word,
    if (parts.contains("sci") && parts.contains("fi")) "sci-fi",
  };
}

/// Derived from mono PCM at 16 kHz. Times are milliseconds in the original.
class MediaProfile {
  /// Creates a reusable acoustic index entry.
  const MediaProfile(this.features, this.ranges);

  /// Decodes a cached analysis.
  factory MediaProfile.read(Map<String, dynamic> json) => MediaProfile(
    (json["features"] as List).cast<num>().map((v) => v.toDouble()).toList(),
    [
      for (final r in json["ranges"] as List)
        (start: r[0] as int, end: r[1] as int),
    ],
  );

  /// Measures the envelope, attack and spectral characteristics of a source.
  factory MediaProfile.measure(Int16List samples) {
    const block = 80;
    final energy = <double>[];
    for (var i = 0; i < samples.length; i += block) {
      var sum = 0.0;
      final end = min(i + block, samples.length);
      for (var j = i; j < end; j++) {
        sum += samples[j] * samples[j];
      }
      energy.add(sqrt(sum / (end - i)));
    }
    final peak = energy.fold<double>(0, max);
    if (peak < 1) return const MediaProfile([], []);
    final sorted = energy.toList()..sort();
    final gate = max(
      peak * .025,
      min(peak * .15, sorted[sorted.length ~/ 10] * 3),
    );
    final spans = <MediaRange>[];
    for (var i = 0; i < energy.length; i++) {
      if (energy[i] < gate) continue;
      final start = spans.isEmpty || i - spans.last.end >= 24
          ? i
          : spans.removeLast().start;
      spans.add((start: start, end: i + 1));
    }
    final regions = [
      for (final span in spans)
        (
          start: max(0, span.start * 5 - 10),
          end: min(samples.length ~/ 16, span.end * 5 + 45),
        ),
    ];
    final a = spans.first.start;
    final b = spans.last.end;
    final envelope = energy.sublist(a, b);
    double total = 0;
    double moment = 0;
    double difference = 0;
    double power = 0;
    var crossings = 0;
    for (var i = 0; i < envelope.length; i++) {
      final e = envelope[i] * envelope[i];
      moment += e * i;
      total += e;
    }
    final end = min(samples.length, b * block);
    for (var i = a * block; i < end; i++) {
      final v = samples[i];
      power += v * v;
      if (i == a * block) continue;
      final prev = samples[i - 1];
      if (v * prev < 0) crossings++;
      difference += (v - prev) * (v - prev);
    }
    final n = end - a * block;
    return MediaProfile([
      log(n),
      crossings / n,
      sqrt(difference / power),
      peak / sqrt(power / n),
      moment / total / envelope.length,
      envelope.indexOf(peak) / envelope.length,
    ], regions.length > 1 ? regions : []);
  }

  /// Duration, crossing rate, relative difference, crest, energy center and peak position.
  final List<double> features;

  /// Candidate takes separated by a quiet interval.
  final List<MediaRange> ranges;

  /// Serializes this analysis for the local cache.
  Map<String, Object> toJson() => {
    "features": features,
    "ranges": [
      for (final r in ranges) [r.start, r.end],
    ],
  };

  /// Searchable acoustic descriptors that do not imply a semantic category.
  Set<String> get descriptors => features.isEmpty
      ? {}
      : {
          if (features[0] < log(4000)) "short",
          if (features[1] > .22) "bright",
          if (features[5] < .1) "fast attack",
          if (features[4] < .25) "decaying",
        };

  /// Orders candidates by distance in standardized acoustic features.
  List<String> nearest(Map<String, MediaProfile> profiles) {
    if (features.isEmpty) return [];
    final valid = profiles.entries
        .where((e) => e.value.features.length == features.length)
        .toList();
    if (valid.isEmpty) return [];
    final variance = <double>[];
    for (var i = 0; i < features.length; i++) {
      final values = valid.map((e) => e.value.features[i]);
      final mean = values.reduce((a, b) => a + b) / valid.length;
      variance.add(
        max(
          1e-10,
          values.fold<double>(0, (s, v) => s + (v - mean) * (v - mean)) /
              valid.length,
        ),
      );
    }
    final scores = <String, double>{};
    for (final e in valid) {
      if (identical(e.value, this)) continue;
      double score = 0;
      for (var i = 0; i < features.length; i++) {
        final delta = features[i] - e.value.features[i];
        score += delta * delta / variance[i];
      }
      scores[e.key] = score;
    }
    return scores.keys.toList()
      ..sort((a, b) => scores[a]!.compareTo(scores[b]!));
  }
}

/// Explicit choices survive reanalysis, including an intentionally empty tag set.
class MediaLabels {
  /// Creates the annotations for a source.
  const MediaLabels({
    this.tags,
    this.collections = const {},
    this.saved = const {},
  });

  /// Reads the annotations for a source.
  factory MediaLabels.read(Map<String, dynamic> json) => MediaLabels(
    tags: (json["tags"] as List?)?.cast<String>().toSet(),
    collections: (json["collections"] as List).cast<String>().toSet(),
    saved: {
      for (final e in (json["saved"] as Map).entries)
        e.key as String: (start: e.value[0] as int, end: e.value[1] as int),
    },
  );

  /// User chosen tags, or null to display suggestions.
  final Set<String>? tags;

  /// Named collections that include this source.
  final Set<String> collections;

  /// Named reusable selections.
  final Map<String, MediaRange> saved;

  /// The same annotations with the given parts replaced.
  MediaLabels copyWith({
    Set<String>? tags,
    Set<String>? collections,
    Map<String, MediaRange>? saved,
  }) => MediaLabels(
    tags: tags ?? this.tags,
    collections: collections ?? this.collections,
    saved: saved ?? this.saved,
  );

  /// Serializes the annotations independently of the analysis.
  Map<String, Object?> toJson() => {
    "tags": tags?.toList(),
    "collections": collections.toList(),
    "saved": {
      for (final e in saved.entries) e.key: [e.value.start, e.value.end],
    },
  };
}
