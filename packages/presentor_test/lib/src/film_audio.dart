import "dart:convert";
import "dart:io";
import "dart:math";

import "package:presentor/presentor.dart";
import "package:presentor_studio/presentor_studio.dart";

/// The clips of [timeline], the clips of the timeline of the deck a film
/// films ([StudioTimeline.filmed]), as the film plays them: moved onto the
/// film's clock, which starts at [start] of the talk's clock, each whose
/// stage or beat starts within the film, from its start until [length].
/// Every track is mixed: voices and sounds with their keys, and music from
/// the first start of its key on, until it ends or the next music takes
/// over.
List<PlacedClip> filmedClips(
  Iterable<PlacedClip> timeline, {
  required Duration start,
  required Duration length,
}) => [
  for (final placed in timeline)
    if (placed.movedBy(-start) case final moved
        when moved.key == StudioClip.fixed
            ? moved.start < length && moved.end > Duration.zero
            : !moved.rootAt.isNegative && moved.rootAt < length)
      moved,
];

/// Checks the clips a film mixes, [mixed] ([filmedClips]), against the
/// [cues] the film saw its deck play, on the film's clock: each clip of
/// [clips] and each sound of [kinds] a cue places ([placeClips]) must be
/// mixed playing the same sound, and each clip mixed must be placed by a
/// cue, within [tolerance] of each other, such as a frame. A cue within [tolerance] of [length], the film's end, is left
/// out on both sides, since a frame decides whether it is in the film.
///
/// Throws a [StateError] naming the first clip where the film and the
/// timeline disagree: the deck then plays otherwise than its timeline
/// says, and the film's sound would not be what the studio plays.
void checkFilmCues(
  List<PlacedClip> mixed,
  Iterable<StudioCue> cues,
  List<StudioClip> clips, {
  required Duration length,
  required Duration tolerance,
  Duration start = Duration.zero,
  Map<String, SoundKind> kinds = const {},
  SoundLibrary library = SoundLibrary.none,
}) {
  final edge = length - tolerance;
  final seen = [
    for (final clip in placeClips(
      [
        for (final cue in cues)
          if (!cue.at.isNegative) cue,
      ],
      clips,
      kinds: kinds,
      library: library,
      length: start + length,
    ))
      if (clip.key == StudioClip.fixed || clip.rootAt < edge) clip,
  ];
  final placed = [
    for (final clip in mixed)
      if (clip.key == StudioClip.fixed || clip.rootAt < edge) clip,
  ];
  String name(PlacedClip clip) =>
      "${clip.clip.id} (${clip.sound.name}) on ${clip.key} at "
      "${clip.start.inMilliseconds}ms";
  final left = [...placed];
  for (final candidate in seen) {
    final observed = candidate.key == StudioClip.fixed
        ? candidate.movedBy(-start)
        : candidate;
    if (observed.key == StudioClip.fixed &&
        (observed.start >= length || observed.end <= Duration.zero)) {
      continue;
    }
    final match = left
        .where(
          (clip) =>
              clip.clip.id == observed.clip.id &&
              clip.key == observed.key &&
              clip.sound.hash == observed.sound.hash &&
              (clip.start - observed.start).abs() <= tolerance,
        )
        .firstOrNull;
    if (match == null) {
      throw StateError(
        "The film played ${name(observed)}, which the timeline does not "
        "place within ${tolerance.inMilliseconds}ms; the deck plays "
        "otherwise than its timeline says",
      );
    }
    left.remove(match);
  }
  if (left.isNotEmpty) {
    throw StateError(
      "The timeline places ${name(left.first)}, which the film never "
      "played within ${tolerance.inMilliseconds}ms; the deck plays "
      "otherwise than its timeline says",
    );
  }
}

/// A part of a sound the film could not play: [where] is `start` for a
/// sound that starts before the film, `end` for one that ends after it,
/// and `all` for one that lies wholly outside it and is never heard.
typedef FilmCut = ({PlacedClip sound, Duration cut, String where});

/// The filter that makes a clip stereo at its own level: a mono sound plays
/// whole on both sides, as ffmpeg's own upmix would play it 3 dB quieter,
/// and a stereo sound keeps its sides.
const _toStereo = "pan=stereo|FL=FL+FC|FR=FR+FC";

/// The filters that keep the whole mix under [StudioSound.peakCeiling], as
/// the studio's limiter does: they only lower the moments sounds that play
/// together would go over it, with no gain of its own.
///
/// The limiter looks 5 ms ahead and gives every sample one short of that
/// later ([_limitDelay]). The mix is that much longer and its start is cut,
/// so every sound keeps its sample: the limiter's own option for it is not in
/// every ffmpeg.
final _limit =
    "alimiter=limit=${pow(10, StudioSound.peakCeiling / 20)}:level=false:"
    "attack=5,atrim=start_sample=$_limitDelay,asetpts=PTS-STARTPTS";

/// The samples a second of the mix.
const _rate = 48000;

/// How many samples later the limiter gives what it gets.
const _limitDelay = _rate * 5 ~/ 1000 - 1;

/// Mixes [sounds] into the film at [film], whose video is [length] long,
/// with the audio files of [folders], the talk's folder and the folder's
/// sound library ([AudioFolders.pathOf]), and writes the film with its
/// audio in its place. Each sound plays as the studio plays it
/// ([ClipMixing.mixFrom], the one mix plan): from its trim, at its gain
/// and level ([PlacedClip.gain]), one shifted by its cents or stretched from
/// the rendering of that the studio plays too ([StudioReadyAudio.readyPathOf]),
/// placed on the sample of its start, until its end, with its
/// fades ([PlacedClip.fades]): its own, and for a piece of music a later one
/// took over a fade out over its [StudioClip.handover] from where the later one
/// starts. The audio lasts as long as the video:
/// silence fills it, and a sound that starts before the film or ends after
/// it is cut there, which the cuts returned say, as they say a sound that
/// lies wholly outside the film and is never heard. The whole mix is
/// limited to [StudioSound.peakCeiling], so sounds that play together never
/// clip. A wav file is read as a wav, never by ffmpeg's guess, which can
/// take a short tone for another format. The video stream is copied as it
/// is.
///
/// The [beds] of the talk, mixed from the start of the film
/// ([BedMixing.mixFrom]), play with them.
///
/// Throws a [StateError] with what ffmpeg said when it fails, and a
/// [FileSystemException] for an audio file that is not there.
Future<List<FilmCut>> mixFilm(
  File film,
  List<PlacedClip> sounds, {
  required AudioFolders folders,
  required Duration length,
  List<ClipMix> beds = const [],
}) async {
  const rate = _rate;
  final cuts = <FilmCut>[];
  final files = <String>[];
  final uses = <String, List<String>>{};
  final placed = <String>[];
  final mixes = [...sounds.mixFrom(Duration.zero, until: length), ...beds]
    ..sort((a, b) => a.delay.compareTo(b.delay));
  final ofBeds = Set<ClipMix>.identity()..addAll(beds);
  final heard = Set<PlacedClip>.identity()
    ..addAll(mixes.map((mix) => mix.placed));
  final rows = <List<int>>[];
  int start(int i) => mixes[i].delayIn(rate);
  int end(int i) =>
      start(i) + (mixes[i].plays.inMicroseconds * rate / 1000000).round();
  for (final index in Iterable<int>.generate(mixes.length)) {
    final row = rows.where((row) => end(row.last) <= start(index)).firstOrNull;
    if (row == null) {
      rows.add([index]);
    } else {
      row.add(index);
    }
  }
  for (final sound in sounds) {
    if (heard.contains(sound)) continue;
    cuts.add((sound: sound, cut: sound.end - sound.start, where: "all"));
  }
  for (final (index, mix) in mixes.indexed) {
    final sound = mix.placed;
    final source = folders.sourceOf(sound);
    if (!File(source).existsSync()) {
      throw FileSystemException(
        "No audio file for clip ${sound.clip.id}",
        source,
      );
    }
    final path = folders.readyPathOf(sound);
    if (!uses.containsKey(path)) files.add(path);
    final label = "u$index";
    (uses[path] ??= []).add(label);
    if (mix.cutBefore > Duration.zero && !ofBeds.contains(mix)) {
      cuts.add((sound: sound, cut: mix.cutBefore, where: "start"));
    }
    if (mix.cutAfter > Duration.zero && !ofBeds.contains(mix)) {
      cuts.add((sound: sound, cut: mix.cutAfter, where: "end"));
    }
    placed.add(
      "[$label]asetpts=N/SR/TB,atrim=start=${_seconds(mix.seek)}:end=${_seconds(mix.seekEnd)},"
      "asetpts=PTS-STARTPTS,aresample=$rate,"
      "$_toStereo,aformat=sample_fmts=fltp:channel_layouts=stereo,"
      "volume=${mix.gain}dB,"
      "${_fadesOf(mix)}",
    );
  }
  final split = [
    for (final (input, path) in files.indexed)
      switch (uses[path]!) {
        [final only] => "[${input + 1}:a]anull[$only]",
        final labels =>
          "[${input + 1}:a]asplit=${labels.length}"
              "${labels.map((label) => "[$label]").join()}",
      },
  ];
  final graph = [...split];
  final mixed = StringBuffer();
  for (final (row, clips) in rows.indexed) {
    final inputs = StringBuffer();
    for (final (position, index) in clips.indexed) {
      final last = position == clips.length - 1;
      final samples = max(
        1,
        (last ? end(index) : start(clips[position + 1])) - start(index),
      );
      graph.add(
        "${placed[index]}apad=whole_len=$samples,atrim=end_sample=$samples[p$index]",
      );
      inputs.write("[p$index]");
    }
    final join = clips.length == 1 ? "" : "concat=n=${clips.length}:v=0:a=1,";
    graph.add(
      "$inputs${join}adelay=delays=${start(clips.first)}S:all=1[row$row]",
    );
    mixed.write("[row$row]");
  }
  graph.addAll([
    "anullsrc=r=$rate:cl=stereo,atrim=end=${_seconds(length)},"
        "apad=pad_len=$_limitDelay[silence]",
    "[silence]${mixed}amix=inputs=${rows.length + 1}:normalize=0:duration=first,"
        "$_limit,atrim=end=${_seconds(length)}[a]",
  ]);
  final lossless = film.path.toLowerCase().endsWith(".mkv");
  final extension = film.path.substring(film.path.lastIndexOf("."));
  final mixedFile = File("${film.path}.mix$extension");
  final result = await _renderMix(
    graph.join(";"),
    [
      ...["-y", "-nostdin", "-loglevel", "error", "-i", film.path],
      for (final path in files) ...[
        if (path.toLowerCase().endsWith(".wav")) ...["-f", "wav"],
        ...["-i", path],
      ],
    ],
    [
      ...["-map", "0:v", "-map", "[a]", "-c:v", "copy"],
      if (lossless) ...["-c:a", "flac"] else ...["-c:a", "aac", "-b:a", "192k"],
      if (!lossless) ...["-movflags", "+faststart"],
      mixedFile.path,
    ],
  );
  if (result != null) {
    if (mixedFile.existsSync()) mixedFile.deleteSync();
    throw StateError("ffmpeg could not mix the film: $result");
  }
  mixedFile.renameSync(film.path);
  return cuts;
}

Future<String?> _renderMix(
  String graph,
  List<String> inputs,
  List<String> outputs,
) async {
  Future<String?> render(String option) async {
    final process = await Process.start("ffmpeg", [
      ...inputs,
      option,
      "pipe:0",
      ...outputs,
    ]);
    final errors = process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .join();
    final drained = process.stdout.drain<void>();
    try {
      process.stdin.write(graph);
      await process.stdin.close();
    } on IOException {
      if (await process.exitCode == 0) rethrow;
    }
    await drained;
    final code = await process.exitCode;
    final message = await errors;
    return code == 0 ? null : message;
  }

  final error = await render("-/filter_complex");
  if (error != null &&
      error.contains("Unrecognized option") &&
      error.contains("/filter_complex")) {
    return render("-filter_complex_script");
  }
  return error;
}

/// The filters that fade [mix], each straight from one share of its volume
/// to the next as the studio fades it: ffmpeg's `tri` curve, its own, for
/// fades between silence and full volume, and else its levels ([_levelsOf]).
String _fadesOf(ClipMix mix) {
  final whole = mix.fades.every(
    (fade) =>
        (fade.from == 0 && fade.to == 1) || (fade.from == 1 && fade.to == 0),
  );
  final once = mix.fades.where((fade) => fade.to > fade.from).length <= 1;
  if (!whole || !once || mix.fades.isEmpty) return _levelsOf(mix);
  return [
    for (final fade in mix.fades)
      "afade=t=${fade.to > fade.from ? "in" : "out"}:"
          "st=${_seconds(fade.after)}:d=${_seconds(fade.length)},",
  ].join();
}

/// The filters that give [mix] its levels when they go up and down any number
/// of times or between any two of them: one volume worked out anew for every
/// millisecond.
String _levelsOf(ClipMix mix) {
  if (mix.fades.isEmpty) {
    return mix.startsAt == 1 ? "" : "volume=${mix.startsAt},";
  }
  final parts = <String>[];
  var level = mix.startsAt;
  var from = Duration.zero;
  void part(Duration until, String value) =>
      parts.add("gte(t,${_seconds(from)})*lt(t,${_seconds(until)})*($value)");
  for (final fade in mix.fades) {
    if (fade.after > from) part(fade.after, "$level");
    from = fade.after;
    final rise = (fade.to - fade.from) / _inSeconds(fade.length);
    part(
      fade.end,
      "${fade.from}+(${rise.toStringAsFixed(9)})*(t-${_seconds(from)})",
    );
    from = fade.end;
    level = fade.to;
  }
  parts.add("gte(t,${_seconds(from)})*$level");
  return "asetnsamples=n=48:p=0,volume='${parts.join("+")}':eval=frame,";
}

double _inSeconds(Duration time) => time.inMicroseconds / 1000000;

String _seconds(Duration time) => "${_inSeconds(time)}";
