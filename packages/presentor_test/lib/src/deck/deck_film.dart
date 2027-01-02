import "dart:convert";
import "dart:io";
import "dart:math";
import "dart:ui" as ui;

import "package:clock/clock.dart";
import "package:flutter/rendering.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:path/path.dart" as p;
import "package:presentor/presentor.dart";
import "package:presentor_cli/presentor_cli.dart";
import "package:presentor_test/src/deck/deck_session.dart";
import "package:presentor_test/src/deck/film_lights.dart";
import "package:presentor_test/src/film_audio.dart";
import "package:presentor_test/src/film_encoder.dart";
import "package:presentor_test/src/film_frames.dart";
import "package:presentor_test/src/lint_level.dart";
import "package:presentor_test/src/moment.dart";
import "package:presentor_test/src/motion/motion_watch.dart";
import "package:presentor_test/src/requested_sound.dart";
import "package:presentor_test/src/take.dart";
import "package:presentor_test/src/take_film.dart";
import "package:presentor_test/src/view_size.dart";
import "package:presentor_timing/host.dart";

const _filmKey = ValueKey("film");

/// `presentor film`.
extension DeckFilm on DeckSession {
  /// Writes how far the film is for whoever waits for it. The film goes on
  /// when that fails, and does not wait until the disk has it.
  void _tell(FilmProgress progress) {
    try {
      File("${out.path}/${FilmProgress.file}").replaceWith(
        (part) => part.writeAsStringSync(jsonEncode(progress.toJson())),
      );
    } on FileSystemException {
      return;
    }
  }

  /// Puts the finished [film] where the request wants it. Until then a film
  /// that is there already stays.
  void _place(File film) =>
      File(request.output!).replaceWith((part) => film.copySync(part.path));

  /// Writes what the film says beside it, when asked to.
  void _writeCaptions(
    Iterable<CaptionedStretch> stages, {
    required Duration from,
    required Duration until,
  }) {
    if (!request.captions) return;
    final captions = stages
        .captions(includeSecrets: request.reveal)
        .within(from, until);
    final name = p.withoutExtension(request.output!);
    File("$name.srt").replaceWithString(captions.toSrt());
    File("$name.vtt").replaceWithString(captions.toVtt());
  }

  AudioFolders get _folders => AudioFolders(
    talk: request.studioFile == null
        ? ""
        : File(request.studioFile!).parent.path,
    library: request.libraryFile == null
        ? ""
        : File(request.libraryFile!).parent.path,
  );

  RenderRepaintBoundary get _boundary =>
      tester.renderObject<RenderRepaintBoundary>(find.byKey(_filmKey));

  /// The first frame that is drawn for a film that starts at frame [skip], a
  /// second earlier. Light in a drawing with depth goes on from picture to
  /// picture, so it needs a few before the one that shows. What comes earlier
  /// is played without drawing it, as the film does not show it.
  int _drawnFrom(int skip) => max(0, skip - request.fps);

  /// Draws the frames from [skip] until [stop] and joins them into a film
  /// without sound in the folder the workers share, or returns `null` when
  /// another worker leads. With [play] it plays on from frame [from].
  Future<({int count, List<FilmedStage> steps, FilmLights lights, File film})?>
  _drawFilm({
    required int skip,
    required int stop,
    required PresentationPosition? Function(int) positionAt,
    int from = 0,
    Future<void> Function(int)? play,
    Future<void> Function(int)? draw,
  }) async {
    final extension = isLosslessFilm(request.output!) ? ".mkv" : ".mp4";
    final stretches = FilmStretches(skip: skip, stop: stop, fps: request.fps);
    final names = List.generate(stretches.count, stretches.name);
    if (!work.leads && work.allClaimed(names)) return null;

    File stretchFile(int stretch) =>
        File("${work.folder.path}/${stretches.name(stretch)}$extension");
    final steps = <FilmedStage>[];
    final lights = FilmLights(work.folder);
    var count = play == null ? skip : from;
    var drawn = 0;
    FilmEncoder? encoder;
    // An encoder still has a second of frames to work through when its
    // stretch is drawn, which it does while the next one is.
    final finishing = <Future<void>>[];
    (Object, StackTrace)? failed;
    Future<void> finish(int stretch) => really(() async {
      lights.finish(names[stretch]);
      final done = encoder!;
      encoder = null;
      finishing.add(
        done.finish().then(
          (_) => work.finish(names[stretch], "${done.frames}"),
          onError: (Object error, StackTrace stack) =>
              failed ??= (error, stack),
        ),
      );
    });

    try {
      final since = Stopwatch()..start();
      void report(int current) {
        if (current != 0 && current != skip && since.elapsed < 250.ms) return;
        since.reset();
        work
          ..check()
          ..note(drawn);
        if (!work.leads) return;
        _tell(
          current < skip
              ? FilmProgress(FilmStep.seeking, frame: current, total: skip)
              : FilmProgress(
                  FilmStep.drawing,
                  frame: min(work.progress, stop - skip),
                  total: stop - skip,
                ),
        );
      }

      PresentationPosition? last;
      int? current;
      var mine = false;
      for (; count < stop; count++) {
        report(count);
        final position = positionAt(count);
        if (position == null) break;
        if (count < skip) {
          await really(() => Future<void>.delayed(Duration.zero));
          await play?.call(count);
          continue;
        }
        final stretch = stretches.of(count);
        if (stretch != current) {
          current = stretch;
          mine = work.claim(names[stretch]);
          if (!mine && !work.leads && work.allClaimed(names.skip(stretch))) {
            break;
          }
        }
        if (position != last) {
          steps.add(
            FilmedStage(position, frame: count - skip, fps: request.fps),
          );
          last = position;
        }
        if (mine && draw != null) await draw(count);
        if (mine || play != null) await tester.loadImages();
        if (!mine) {
          if (play == null) continue;
          await really(() => Future<void>.delayed(Duration.zero));
          await play(count);
          continue;
        }
        final boundary = _boundary;
        await tester.waitUntilReady(boundary);
        await really(() async {
          final image = await boundary.toImage(
            pixelRatio: scaleOf(request.width) ?? 1,
          );
          try {
            final encoding = encoder ??= await FilmEncoder.start(
              stretchFile(stretch),
              size: Size(image.width.toDouble(), image.height.toDouble()),
              fps: request.fps,
            );
            final data = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            await encoding.add(data!.buffer.asUint8List());
          } finally {
            image.dispose();
          }
          if (_watchesMotion) {
            await lights.add(boundary, width: deck.canvasSize.width);
          }
        });
        work.reach(FilmProgress.showed);
        drawn++;
        if (stretches.endsAt(count)) {
          await finish(stretch);
        }
        await play?.call(count);
      }
      if (encoder != null) await finish(current!);
      await really(() => finishing.wait);
      if (failed case (final error, final stack)) {
        Error.throwWithStackTrace(error, stack);
      }
      work.note(drawn);
      if (!work.leads) return null;
      if (count <= skip) throw StateError("No frames in the selected range");
      var encoded = 0;
      final files = <File>[];
      for (var stretch = 0; stretch <= stretches.of(count - 1); stretch++) {
        encoded += int.parse(
          await resultOf(names[stretch], waiting: () => report(count)),
        );
        files.add(stretchFile(stretch));
      }
      if (encoded != count - skip) {
        throw StateError(
          "The workers drew $encoded frames of the ${count - skip} the film has",
        );
      }
      _tell(const FilmProgress(FilmStep.finishing));
      final film = File("${work.folder.path}/film$extension");
      await really(() => joinFilm(files, film));
      return (count: count, steps: steps, lights: lights, film: film);
    } finally {
      if (encoder case final left?) await really(left.abandon);
      await really(() => finishing.wait);
    }
  }

  /// Whether the film has the frames a check of its motion needs: some flicker
  /// shows only at the pace the talk plays at.
  bool get _watchesMotion => request.fps >= _leastWatched;
  static const _leastWatched = 30;

  /// What is wrong with the motion of the film that [drawn] holds, whose first
  /// frame is [from] on its clock.
  Map<String, Object?> _motionOf(
    ({int count, List<FilmedStage> steps, FilmLights lights, File film})
    drawn, {
    required int skip,
  }) {
    if (!_watchesMotion) {
      return {
        "unchecked":
            "motion, as a film of ${request.fps} frames a second has too few",
      };
    }
    final count = drawn.count - skip;
    final stretches = FilmStretches(skip: 0, stop: count, fps: request.fps);
    final findings = <CheckFinding>[];
    final frames = drawn.lights.read([
      for (var stretch = 0; stretch < stretches.count; stretch++)
        stretches.name(stretch),
    ]).iterator;
    for (final (index, step) in drawn.steps.indexed) {
      final end = drawn.steps.elementAtOrNull(index + 1)?.frame ?? count;
      final watch = MotionWatch(fps: request.fps);
      for (var frame = step.frame; frame < end && frames.moveNext(); frame++) {
        watch.add(frames.current);
      }
      final place = places.placeOf(step.position.slide, step.position.stage);
      for (final found in watch.finish()) {
        String at(int frame) =>
            formatSeconds(filmFrameTime(step.frame + frame, request.fps));
        findings.add(
          CheckFinding(
            switch (found.level) {
              LintLevel.problem => CheckLevel.problem,
              LintLevel.warning => CheckLevel.look,
            },
            place: place,
            message: "${found.rule.name}: ${found.message}",
            time: found.first == found.last
                ? "${at(found.first)} of the film"
                : "${at(found.first)} to ${at(found.last)} of the film",
          ),
        );
      }
    }
    return {
      "findings": [for (final finding in findings) finding.toJson()],
    };
  }

  /// Films a recording with its edits.
  Future<ToolReport?> filmTake() async {
    if (work.leads) _tell(const FilmProgress(FilmStep.timing));
    final film = TakeFilm.open(deck, request);
    const revision = "take_revision";
    if (work.claim(revision)) {
      work.finish(revision, "${film.revision}");
    } else if (await resultOf(revision) != "${film.revision}") {
      throw StateError("The take changed during export. Please try again");
    }
    final theme = themes.single;
    final (:skip, :stop) = film.frames(request);
    final output = File(request.output!);
    final length = filmFrameTime(stop - skip, request.fps);
    Duration at(int count) => filmFrameTime(count, request.fps);
    final mix = work.leads
        ? film.mix(request, at(skip), at(stop))
        : const <ClipMix>[];
    final folders = film.audioFolders(request, mix, _folders);
    tester.sizeView(deck.canvasSize);
    final hasDepth = request.hasDepth;
    Future<void> show(int count) async {
      await withClock(
        Clock.fixed(film.resolved.take.manifest.started),
        () => tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: film.deck.themeFor(theme),
            home: RepaintBoundary(
              key: _filmKey,
              child: DrawingFor(
                DrawnFor.film,
                child: film.pictureAt(at(count)),
              ),
            ),
          ),
          duration: hasDepth ? filmFrameTime(1, request.fps) : null,
        ),
      );
      if (hasDepth) await tester.waitUntilReady(_boundary);
    }

    final from = _drawnFrom(skip);
    if (hasDepth) await show(from);
    final drawn = await _drawFilm(
      skip: skip,
      stop: stop,
      from: from,
      positionAt: (count) => film.positionAt(at(count)),
      play: hasDepth
          ? (count) async {
              if (count + 1 < stop) await show(count + 1);
            }
          : null,
      draw: hasDepth ? null : show,
    );
    if (drawn == null) return null;
    if (mix.isNotEmpty) {
      await really(
        () => mixFilm(
          drawn.film,
          const [],
          folders: folders,
          length: length,
          beds: mix,
        ),
      );
    }
    _place(drawn.film);
    _writeCaptions(film.spoken, from: at(skip), until: at(stop));
    final frames = stop - skip;
    final seconds = length.inMicroseconds / Duration.microsecondsPerSecond;
    return ToolReport(
      "Edited take, $frames frames at ${request.fps} fps "
      "(${seconds.toStringAsFixed(2)}s), ${mix.length} audio clips\n${output.path}",
      {
        "film": output.path,
        "theme": theme.name,
        "fps": request.fps,
        "frames": frames,
        "seconds": seconds,
        "steps": [for (final step in drawn.steps) step.toJson()],
        "motion": _motionOf(drawn, skip: skip),
        "audio": {"count": mix.length},
      },
    );
  }

  /// The deck as the film plays it: with every stage up until [DeckRequest.after]
  /// past its motion when that is asked for, and else as its studio file and
  /// its plan say.
  Deck get _paced {
    final after = request.after;
    if (after == null) return deck;
    final play = filmed.play;
    return deck.withStudio(
      StudioLayer(
        studio.settings.merge(
          Overrides({
            for (var slide = 0; slide < deck.slides.length; slide++)
              for (final (stage, step) in play.steps(slide).indexed)
                StudioSetting.hold.on(play.stageKey(slide, stage)):
                    step.duration + after,
          }),
        ),
        studio.clips,
        library: studio.library,
      ),
    );
  }

  /// Films one loop of the deck as its [Deck.autoplay] plays it, through
  /// the real [Presentation] on a fixed frame grid, into the request's
  /// [DeckRequest.output]. Every worker plays the film from its start, so
  /// each frame is what one player shows, and draws and encodes only the
  /// stretches it claims ([FilmStretches]), since drawing a frame takes far
  /// longer than playing it. The one that leads plays all of it, joins the
  /// stretches and mixes the sound.
  ///
  /// Light in a drawing with depth goes on from picture to picture, so every
  /// frame gets ready before the next one plays, also those that another worker
  /// draws and the last ones before the film starts ([_drawnFrom]). What comes
  /// before those plays at an opacity of 0, which draws nothing of it: a script
  /// that counts frames and a widget that moves by itself are then as far as in
  /// the whole film.
  ///
  /// The film starts on the deck's first frame and stops on the frame before
  /// the deck starts over, so a player that loops it makes the same cut the
  /// autoplay loop makes. A deck without autoplay plays with the default
  /// [Autoplay]; one that does not loop is filmed as if it did.
  ///
  /// Its sound mixes the clips of the deck's timeline
  /// ([StudioTimeline.filmed]), the ones the launcher's studio plays, on
  /// the film's clock ([filmedClips]). The stages and beats the film saw
  /// start only check them: the film fails when the two disagree by more
  /// than a frame ([checkFilmCues]).
  Future<ToolReport?> filmLoop() async {
    final autoplay = deck.autoplay ?? const Autoplay();
    final today = request.today ?? Take.now;
    final looping = _paced.copyWith(autoplay: Autoplay(step: autoplay.step));
    final theme = themes.single;
    final size = deck.canvasSize;
    final range =
        request.range ??
        (request.places.isEmpty ? null : places.stretchOf(asked));
    if (work.leads) _tell(const FilmProgress(FilmStep.timing));
    final timeline = StudioTimeline.filmed(looping);
    final (:skip, :stop) = timeline.filmFrames(request.fps, range: range);
    final key = _filmKey;
    final folders = _folders;
    final output = File(request.output!);
    final cues = <StudioCue>[];
    Presentor? listening;
    VoidCallback? stopListening;
    late final Duration start;
    final frame = filmFrameTime(1, request.fps);
    final isSeen = ValueNotifier(_drawnFrom(skip) == 0);
    tester.sizeView(size);
    late int count;
    late List<FilmedStage> steps;
    late Map<String, Object?> motion;
    late File film;
    try {
      await withClock(Clock.fixed(today), () async {
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: looping.themeFor(theme),
            home: RepaintBoundary(
              key: key,
              child: DrawingFor(
                DrawnFor.film,
                child: ValueListenableBuilder(
                  valueListenable: isSeen,
                  builder: (_, seen, talk) =>
                      Opacity(opacity: seen ? 1 : 0, child: talk),
                  child: Builder(builder: looping.build),
                ),
              ),
            ),
          ),
        );
        final presentor = listening = tester
            .widget<PresentationData>(find.byType(PresentationData))
            .presentor;
        stopListening = presentor.listen((event) {
          if (event case PresentationCue(:final cue)) cues.add(cue);
        });
        // The presentation starts ticking after its first frame, so that
        // frame is still empty; the film starts on the one after it, at the
        // same moment of the deck.
        await tester.pump();
        if (_drawnFrom(skip) == 0) await tester.waitUntilReady(_boundary);
      });
      final presentor = listening!;
      final filmed = tester
          .widget<PresentationData>(find.byType(PresentationData))
          .presentor;
      if (!identical(filmed, presentor)) {
        throw StateError("The presentation was made anew while it was filmed");
      }
      // A film at 30 frames a second still plays every one of the talk's 60:
      // an actor that waits for its world looks once a frame, so on fewer
      // frames it would act later than the timeline says.
      final each = talkFramesPerFilmFrame(request.fps);
      start = presentor.elapsed;
      final drawnFrom = _drawnFrom(skip) * each;
      Future<void> play(int count) => withClock(Clock.fixed(today), () async {
        for (var talk = count * each; talk < (count + 1) * each; talk++) {
          final step = (talk + 1).frames - talk.frames;
          isSeen.value = talk + 1 >= drawnFrom;
          await tester.pump(step);
          if (!isSeen.value) continue;
          await tester.waitUntilReady(_boundary);
        }
      });

      const opening = PresentationPosition.start;
      var left = presentor.position.value != opening;
      final drawn = await _drawFilm(
        skip: skip,
        stop: stop,
        positionAt: (_) {
          final position = presentor.position.value;
          if (position != opening) left = true;
          return left && position == opening ? null : position;
        },
        play: play,
      );
      if (drawn == null) return null;
      count = drawn.count;
      steps = drawn.steps;
      film = drawn.film;
      motion = _motionOf(drawn, skip: skip);
    } finally {
      isSeen.dispose();
      stopListening?.call();
    }
    final elapsed = filmFrameTime(count, request.fps);
    final offset = filmFrameTime(skip, request.fps);
    count -= skip;
    final length = filmFrameTime(count, request.fps);
    final seconds = length.inMicroseconds / 1000000;
    final observed = filmedClips(timeline.clips, start: start, length: elapsed);
    checkFilmCues(
      observed,
      [
        for (final (:key, :kind, :at) in cues)
          (key: key, kind: kind, at: at - start),
      ],
      studio.clips,
      start: start,
      kinds: timeline.kinds,
      library: studio.library,
      length: elapsed,
      tolerance: frame,
    );
    final candidates = range == null
        ? observed
        : timeline.clips.map((clip) => clip.movedBy(-start));
    final beds = TalkBeds(
      timeline.play.laneMoments.map((moment) => moment.movedBy(-start)),
      SoundBook(studio),
      playable: (source) =>
          File(folders.sourceOf(source.placedAt(Duration.zero))).existsSync(),
      voices: request.plays(LiveSoundPart.voice) ? observed : const [],
      includeSecrets: request.reveal,
    );
    final sounds = [
      for (final placed in beds.beside(candidates))
        if (request.plays(placed.clip.track.heardOn) &&
            (range == null || (placed.end > offset && placed.start < elapsed)))
          placed.movedBy(-offset),
    ];
    final bedMix = beds.mixFrom(
      offset,
      until: elapsed,
      parts: {...LiveSoundPart.values.where(request.plays)},
    );
    final audio = sounds.isEmpty && bedMix.isEmpty
        ? null
        : await really(
            () => mixFilm(
              film,
              sounds,
              folders: folders,
              length: length,
              beds: bedMix,
            ),
          );
    _place(film);
    _writeCaptions(
      [
        for (final stage in timeline.stages)
          (
            start: stage.start - start,
            end: stage.end - start,
            notes: timeline.play.steps(stage.slide)[stage.index].notes,
          ),
      ],
      from: offset,
      until: elapsed,
    );
    final lines = [
      "${deck.title}: ${range == null ? "one loop" : "selection"}, ${theme.name}, $count frames at "
          "${request.fps} fps (${seconds.toStringAsFixed(2)}s)",
      for (final step in steps)
        "  ${formatSeconds(step.time).padLeft(8)}  "
            "${places.placeOf(step.position.slide, step.position.stage)}",
      if (audio != null) ...[
        "  audio: ${sounds.length} clips mixed",
        for (final mix in bedMix)
          "  ${"${mix.delay.inMilliseconds / 1000}s".padLeft(8)}  "
              "bed ${mix.placed.sound.name} from "
              "${mix.seek.inMilliseconds / 1000}s",
        for (final track in beds.missing)
          "  missing: no sound with its file is called ${track.name}",
        for (final sound in sounds)
          "  ${"${sound.start.inMilliseconds / 1000}s".padLeft(8)}  "
              "${sound.clip.track.name} ${sound.clip.id} on ${sound.key}"
              "${sound.kind == null ? "" : " (${sound.kind!.name} ${sound.sound.name}, ${sound.level.toStringAsFixed(1)}dB${sound.cents == 0 ? "" : ", ${sound.cents} cents"})"}"
              "${sound.fadeAt == null ? "" : ", fades out at ${sound.fadeAt!.inMilliseconds / 1000}s"}",
        for (final (:sound, :cut, :where) in audio)
          if (where == "all")
            "  cut: ${sound.clip.id} on ${sound.key} is never heard: "
                "all ${cut.inMilliseconds}ms of it lie outside the film"
          else
            "  cut: ${sound.clip.id} on ${sound.key} loses "
                "${cut.inMilliseconds}ms at its $where, past the film",
      ],
      "  ${output.path}",
    ];
    return ToolReport(lines.join("\n"), {
      "film": output.path,
      "theme": theme.name,
      "fps": request.fps,
      "frames": count,
      "seconds": seconds,
      "steps": [for (final step in steps) step.toJson()],
      "motion": motion,
      if (audio != null)
        "audio": {
          "events": [for (final sound in sounds) sound.toJson()],
          "cut": [
            for (final (:sound, :cut, :where) in audio)
              {
                "clip": sound.clip.id,
                "key": sound.key,
                "cutMs": cut.inMilliseconds,
                "where": where,
              },
          ],
        },
    });
  }
}
