import "package:presentor/presentor.dart";
import "package:presentor_cli/presentor_cli.dart";

/// A stage that was asked for: [stage] of [slide], both counting from 0, and
/// where in it to look when a time was given: from [from] until [until] after
/// its press, or only [from].
typedef AskedStage = ({int slide, int stage, Duration? from, Duration? until});

/// Finds the places people write ([DeckPlace]) in a deck.
class DeckPlaces {
  /// The places in [deck], with its stages as [play] has them and its times as
  /// [timeline] gives them. A person calls it [talk].
  const DeckPlaces(
    this.deck, {
    required this.play,
    required this.timeline,
    this.talk,
  });

  /// The id of the talk, or null for a draft.
  final String? talk;

  /// The deck.
  final Deck deck;

  /// A play of the deck.
  final Playthrough play;

  /// When everything comes as a film plays it.
  final StudioTimeline Function() timeline;

  /// The stages [written] name, in the order of the talk and each once, or
  /// every stage without any.
  ///
  /// Throws an [ArgumentError] that says what there is for a place that is not
  /// in the deck.
  List<AskedStage> find(List<String> written) {
    if (written.isEmpty) {
      return [for (final slide in deck.slides.indexed) ..._slide(slide.$1)];
    }
    final found = [
      for (final text in written)
        for (final place in DeckPlace.parse(text)) ..._of(place),
    ];
    final once = <(int, int, Duration?), AskedStage>{
      for (final asked in found) (asked.slide, asked.stage, asked.from): asked,
    };
    return once.values.toList()..sort(
      (a, b) => a.slide != b.slide
          ? a.slide.compareTo(b.slide)
          : a.stage != b.stage
          ? a.stage.compareTo(b.stage)
          : (a.from ?? Duration.zero).compareTo(b.from ?? Duration.zero),
    );
  }

  Iterable<AskedStage> _of(DeckPlace place) => switch (place) {
    NumberedPlace() => _numbered(place),
    NamedPlace(:final name) => _named(name),
    PlaceInTime(:final start, end: null) => [_at(start)],
    PlaceInTime(:final start, :final end?) => _between(start, end),
  };

  Iterable<AskedStage> _slide(int slide) => [
    for (var stage = 0; stage < play.stageCount(slide); stage++)
      (slide: slide, stage: stage, from: null, until: null),
  ];

  Iterable<AskedStage> _numbered(NumberedPlace place) {
    final (first: slide, last: lastSlide) = place.slides;
    if (lastSlide > deck.slides.length) {
      throw ArgumentError(
        "There is no slide $lastSlide: ${deck.title} has "
        "${deck.slides.length} slides",
      );
    }
    if (place.stages case (:final first, :final last)) {
      final count = play.stageCount(slide - 1);
      if (last > count) {
        throw ArgumentError(
          "There is no $slide/$last: slide $slide, ${nameOf(slide - 1)}, has "
          "$count ${count == 1 ? "stage" : "stages"}",
        );
      }
      return _slide(slide - 1).toList().sublist(first - 1, last);
    }
    return [
      for (var index = slide - 1; index < lastSlide; index++) ..._slide(index),
    ];
  }

  Iterable<AskedStage> _named(String name) {
    final all = [for (final slide in deck.slides.indexed) ..._slide(slide.$1)];
    String keyOf(AskedStage asked) => play.stageKey(asked.slide, asked.stage);
    final byKey = all.where((asked) => keyOf(asked) == name);
    if (byKey.isNotEmpty) return byKey;
    final bySlide = all.where((asked) => deck.slides[asked.slide].id == name);
    if (bySlide.isNotEmpty) return bySlide;
    final ofBeat = all.where(
      (asked) =>
          name.startsWith("${keyOf(asked)}/") ||
          name.startsWith("${keyOf(asked)}@"),
    );
    if (ofBeat.isNotEmpty) return ofBeat;
    final words = name.toLowerCase();
    final byTitle = all.where(
      (asked) => nameOf(asked.slide).toLowerCase().contains(words),
    );
    if (byTitle.isNotEmpty) return byTitle;
    throw ArgumentError(
      'Nothing in ${deck.title} is called "$name": no key and no title of a '
      "slide. presentor list ${talk ?? "<file>"} "
      "gives all of them",
    );
  }

  AskedStage _at(Duration time) {
    final timeline = this.timeline();
    final there = time > timeline.length ? null : timeline.at(time);
    if (there == null) throw _pastEnd(time, timeline);
    return (
      slide: there.stage.slide,
      stage: there.stage.index,
      from: there.within.onFrame,
      until: null,
    );
  }

  Iterable<AskedStage> _between(Duration start, Duration end) {
    final timeline = this.timeline();
    if (start >= timeline.length) throw _pastEnd(start, timeline);
    return [
      for (final stage in timeline.stages)
        if (stage.start < end && stage.end > start)
          (
            slide: stage.slide,
            stage: stage.index,
            from: start > stage.start ? start - stage.start : Duration.zero,
            until: end < stage.end ? end - stage.start : stage.length,
          ),
    ];
  }

  ArgumentError _pastEnd(Duration time, StudioTimeline timeline) =>
      ArgumentError(
        "${_seconds(time)} lies past the end of ${deck.title}, which plays "
        "${_seconds(timeline.length)}",
      );

  /// How a report calls the slide at [index]: its label with its id, or its id.
  String nameOf(int index) {
    final slide = deck.slides[index];
    return switch (slide.label) {
      final label? => "$label [${slide.id}]",
      null => slide.id,
    };
  }

  /// How a report names [stage] of [slide] both ways, such as
  /// `7/3 BandwidthSlide/pressure`.
  String placeOf(int slide, int stage) =>
      "${slide + 1}/${stage + 1} ${play.stageKey(slide, stage)}";

  /// The one stretch of the film [asked] stand for.
  ///
  /// Throws an [ArgumentError] when something lies between them.
  ({Duration start, Duration end}) stretchOf(List<AskedStage> asked) {
    final timeline = this.timeline();
    final order = timeline.stages.toList();
    final first = order.indexWhere((stage) => stage._is(asked.first));
    for (final (index, stage) in asked.indexed) {
      if (order[first + index]._is(stage)) continue;
      throw ArgumentError(
        "A film is one piece, and ${placeOf(asked[index - 1].slide, asked[index - 1].stage)} "
        "and ${placeOf(stage.slide, stage.stage)} do not follow each other. "
        "Film them one by one",
      );
    }
    return (
      start: order[first].start,
      end: order[first + asked.length - 1].end,
    );
  }
}

extension on TimelineStage {
  bool _is(AskedStage asked) => slide == asked.slide && index == asked.stage;
}

String _seconds(Duration time) =>
    "${(time.inMilliseconds / 1000).toStringAsFixed(1)} s";
