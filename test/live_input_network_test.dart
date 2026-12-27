import "dart:convert";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/live_input.dart";
import "package:presentor/presentor.dart";
import "package:presentor/takes.dart";

// ignore: avoid_relative_lib_imports
import "../examples/simple_presentation/lib/live_network.dart";

class _NetworkTake implements TakeSink {
  _NetworkTake(this.manifest);

  final TakeManifest manifest;
  final records = <TakeRecord>[];

  @override
  void add(TakeRecord record) => records.add(record);

  @override
  Future<void> close() async {}

  @override
  void abandon() {}

  ResolvedTake read() {
    final log = readTakeLog(
      utf8.encode(encodeTakeHeader(manifest) + encodeTakeBatch(records)),
    );
    expect(
      log.problems,
      isEmpty,
      reason: "The simulation must survive saving the take",
    );
    return ResolvedTake(log.take!);
  }
}

void main() {
  setUp(Playthrough.forgetShared);

  Future<void> pass(WidgetTester tester, Duration time) async {
    for (var left = time; left > Duration.zero; left -= 50.ms) {
      await tester.pump(left < 50.ms ? left : 50.ms);
    }
  }

  Future<Presentor> open(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(1920, 1080)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final deck = liveNetworkDeck();
    await tester.pumpWidget(
      MaterialApp(
        theme: deck.effectiveTheme,
        home: Presentation(
          slides: deck.slides,
          designSize: deck.designSize,
          positionMemory: PositionMemory.none,
        ),
      ),
    );
    await pass(tester, 3.seconds);
    return Presentation.maybePresentorOf(tester.element(find.byType(Slider)))!;
  }

  Slider slider(WidgetTester tester) => tester.widget(find.byType(Slider));

  Transfer now(Presentor presentor) => presentor.signals
      .read(linkHistory)!
      .stateAt(presentor.signals.read(transferClock));

  Duration clock(Presentor presentor) => presentor.signals.read(transferClock);

  testWidgets("a take restores the transfer clock and graph after live input", (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1920, 1080)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final deck = liveNetworkDeck();
    late _NetworkTake recording;
    final recorder = TakeRecorder(
      id: "network",
      talk: "live_network",
      title: deck.title,
      open: (manifest) => recording = _NetworkTake(manifest),
    );
    addTearDown(recorder.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: deck.effectiveTheme,
        home: TakeRecorderScope(
          recorder: recorder,
          child: Builder(builder: deck.build),
        ),
      ),
    );
    await pass(tester, 3.seconds);
    final show = Presentation.maybePresentorOf(
      tester.element(find.byType(Slider)),
    )!;
    final play = show.playthrough;
    show.nextStage();
    await pass(tester, 1.seconds);
    NetworkLab.of(show)
      ..setBandwidth(24)
      ..startVideo();
    await pass(tester, 1.seconds);
    final during = recorder.elapsed;
    final elapsed = clock(show);
    final delivered = now(show).megabits;
    await pass(tester, 5.seconds);
    show.nextStage();
    await pass(tester, 2.seconds);
    final end = clock(show);
    final inputs = show.signals.read(linkHistory)!.inputs;
    await recorder.close();
    final replay = recording.read();

    Future<Presentor> seek(Duration at) async {
      final (:visit, :within) = replay.shownAt(at)!;
      await tester.pumpWidget(
        MaterialApp(
          theme: deck.effectiveTheme,
          home: TakeSlide(
            deck: deck,
            slide: visit.slide,
            stage: visit.stage,
            time: within,
            playthrough: play,
            resolved: replay,
            at: at,
          ),
        ),
      );
      await tester.pump();
      return tester
          .widget<PresentationData>(find.byType(PresentationData).first)
          .presentor;
    }

    final graph = await seek(replay.length);
    expect(
      graph.currentSlide,
      isA<ResultSlide>(),
      reason: "The take should end on the graph",
    );
    expect(
      clock(graph),
      end,
      reason: "Leaving early must freeze the graph at the actual end",
    );
    expect(
      graph.signals.read(linkHistory)?.inputs,
      inputs,
      reason: "The graph needs the whole slider and video history",
    );
    final download = await seek(during);
    expect(
      find.byType(Slider).hitTestable(),
      findsNothing,
      reason: "A recorded control should not accept input during playback",
    );
    expect(
      slider(tester).value,
      24,
      reason: "The slider should show the accepted bandwidth",
    );
    expect(
      clock(download),
      elapsed,
      reason: "Seeking back should restore the simulation clock",
    );
    expect(
      now(download).videos,
      1,
      reason: "The duplicate message should still represent just one video",
    );
    expect(
      now(download).megabits,
      delivered,
      reason: "Delivery should include time at the original rate",
    );
    await tester.pump(1.seconds);
    expect(
      clock(download),
      elapsed,
      reason: "A still frame should not run the lab",
    );
  });

  testWidgets("without anyone stepping in the plan plays out", (tester) async {
    final presentor = await open(tester);
    expect(
      slider(tester).onChanged,
      isNull,
      reason: "there is nothing to control before the transfer starts",
    );

    presentor.nextStage();
    await pass(tester, 21.seconds);

    expect(clock(presentor), transferLength, reason: "the transfer is over");
    expect(
      presentor.signals.read(linkHistory)!.inputs,
      plannedChanges,
      reason: "the script should change the link at its exact moments",
    );
    expect(
      now(presentor).megabytes,
      plannedLink.stateAt(transferLength).megabytes,
      reason: "the frames drawn should not change what was delivered",
    );
    expect(
      now(presentor).isComplete,
      isFalse,
      reason: "the plan should leave the file unfinished",
    );
    expect(
      presentor.awake.value,
      isFalse,
      reason: "a transfer that is over should not keep the deck drawing",
    );
  });

  testWidgets("the slider takes over in the middle of the slowdown", (
    tester,
  ) async {
    final presentor = await open(tester);
    presentor.nextStage();
    await pass(tester, 6.seconds);
    final before = now(presentor);
    expect(
      before.bandwidth,
      inExclusiveRange(6, 40),
      reason: "the scripted slowdown should be halfway",
    );

    await tester.tapAt(tester.getCenter(find.byType(Slider)));
    await pass(tester, 2.seconds);

    final after = now(presentor);
    expect(
      after.bandwidth,
      closeTo(51, 1),
      reason: "the rest of the slowdown should not move the slider back",
    );
    expect(
      after.megabytes,
      greaterThan(before.megabytes),
      reason: "what was delivered before the change should stay",
    );
    await pass(tester, 13.seconds);
    expect(clock(presentor), transferLength, reason: "it should run on");
    expect(now(presentor).isComplete, isTrue, reason: "the file should fit");
    expect(
      now(presentor).speed,
      0,
      reason: "a file that is there should not use the link any more",
    );
  });

  testWidgets("a video that is announced twice plays once, for a while", (
    tester,
  ) async {
    final presentor = await open(tester);
    presentor.nextStage();
    await pass(tester, 1.seconds);

    await tester.tap(find.text("Start a video"));
    await tester.pump();
    expect(now(presentor).videos, 1, reason: "the retry is not a second one");

    await tester.tap(find.text("Start a video"));
    await pass(tester, 1.seconds);
    expect(now(presentor).videos, 2, reason: "a second click is a second one");
    expect(
      now(presentor).speed,
      closeTo(30, 0.1),
      reason: "the download should get what the videos leave",
    );

    await pass(tester, 5.seconds);
    expect(now(presentor).videos, 0, reason: "both videos should have ended");
  });

  testWidgets("starting again leaves nothing of the transfer before", (
    tester,
  ) async {
    final presentor = await open(tester);
    presentor.nextStage();
    await pass(tester, 1.seconds);
    await tester.tap(find.text("Start a video"));
    await pass(tester, 1.seconds);

    await tester.tap(find.text("Again"));
    await tester.pump();
    expect(clock(presentor), lessThan(100.ms), reason: "it starts over");
    expect(now(presentor).videos, 0, reason: "the video was cut short");
    expect(
      NetworkLab.of(presentor).setBandwidth(500),
      isA<LiveRefused>(),
      reason: "the link cannot be faster than the slider goes",
    );

    await pass(tester, 21.seconds);
    expect(
      presentor.signals.read(linkHistory)!.inputs,
      plannedChanges,
      reason: "the old video should not end in the new transfer",
    );
  });

  testWidgets("looking back holds the transfer and coming back goes on", (
    tester,
  ) async {
    final presentor = await open(tester);
    presentor.nextStage();
    await pass(tester, 3.seconds);
    final left = clock(presentor);

    presentor.previousStage();
    await pass(tester, 4.seconds);
    expect(
      NetworkLab.of(presentor).setBandwidth(80),
      isA<LiveRefused>(),
      reason: "nothing should change a transfer nobody sees",
    );

    presentor.nextStage();
    await tester.pump();
    expect(
      clock(presentor) - left,
      lessThan(100.ms),
      reason: "the time spent looking back should not count",
    );
    await pass(tester, 1.seconds);
    expect(
      clock(presentor) - left,
      greaterThan(900.ms),
      reason: "the transfer should go on",
    );
  });

  testWidgets("the arrow keys move the talk after a click on the slider", (
    tester,
  ) async {
    final presentor = await open(tester);
    presentor.nextStage();
    await pass(tester, 1.seconds);
    await tester.tapAt(tester.getCenter(find.byType(Slider)));
    await tester.pump();
    final set = now(presentor).bandwidth;

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();

    expect(presentor.position.value.slide, 1, reason: "the talk moves on");
    expect(now(presentor).bandwidth, set, reason: "the slider stays put");
  });

  testWidgets("a transfer started by touch keeps every change to its graph", (
    tester,
  ) async {
    final presentor = await open(tester);
    await tester.tap(find.text("Start"));
    await pass(tester, 1.seconds);
    expect(
      presentor.position.value,
      const PresentationPosition(0, 1),
      reason: "Start should bring the talk to its transfer step",
    );
    NetworkLab.of(presentor).setBandwidth(16);
    await pass(tester, 2.seconds);
    NetworkLab.of(presentor).setBandwidth(24);
    await pass(tester, 2.seconds);
    final left = clock(presentor);
    final delivered = now(presentor).megabytes;

    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await tester.pump();

    expect(presentor.position.value.slide, 1, reason: "the graph is next");
    expect(
      clock(presentor),
      greaterThanOrEqualTo(left),
      reason: "the clicker should not start the transfer over",
    );
    expect(
      now(presentor).megabytes,
      closeTo(delivered, 0.5),
      reason: "what the learner got delivered should stay",
    );
    expect(
      presentor.signals.read(linkHistory)!.inputs.map((change) => change.input),
      equals(const [BandwidthSet(16), BandwidthSet(24)]),
      reason: "the graph should show both speeds the learner chose",
    );
  });

  testWidgets("the controls work from the keyboard", (tester) async {
    final presentor = await open(tester);
    Future<void> tabTo(Finder control) async {
      bool isFocused() => Focus.of(tester.element(control)).hasPrimaryFocus;
      for (var tab = 0; tab < 12 && !isFocused(); tab++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(isFocused(), isTrue, reason: "Tab should reach $control");
    }

    await tabTo(find.text("Start"));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await pass(tester, 1.seconds);
    expect(
      presentor.position.value,
      const PresentationPosition(0, 1),
      reason: "Enter on Start should start the transfer",
    );

    await tabTo(
      find.descendant(
        of: find.byType(Slider),
        matching: find.byType(CompositedTransformTarget),
      ),
    );
    final before = now(presentor).bandwidth;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(
      now(presentor).bandwidth,
      greaterThan(before),
      reason: "a slider the presenter tabbed to should get its arrow keys",
    );
    expect(presentor.position.value.slide, 0, reason: "the talk stays put");

    await tabTo(find.text("Start a video"));
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(now(presentor).videos, 1, reason: "Space starts a video");
    expect(
      presentor.position.value.slide,
      0,
      reason: "Space belongs to the button",
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await pass(tester, 1.seconds);
    expect(
      presentor.position.value.slide,
      1,
      reason: "the clicker should move the talk whatever has the focus",
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(
      presentor.position.value.slide,
      0,
      reason: "the arrow keys should be the talk's again on the next slide",
    );
  });

  testWidgets("moving on early keeps the result for the graph", (tester) async {
    final presentor = await open(tester);
    presentor.nextStage();
    await pass(tester, 4.seconds);
    final left = clock(presentor);

    presentor.nextStage();
    await pass(tester, 4.seconds);

    expect(presentor.position.value.slide, 1, reason: "the graph is up");
    expect(
      clock(presentor) - left,
      lessThan(100.ms),
      reason: "the transfer should end when its slide does",
    );
    expect(
      now(presentor).megabytes,
      closeTo(20, 0.6),
      reason: "four seconds at 40 megabits should be 20 megabytes",
    );
    expect(tester.takeException(), isNull, reason: "the graph should draw");
  });

  testWidgets("showing a position starts no transfer", (tester) async {
    final presentor = await open(tester);
    presentor.jumpTo(const PresentationPosition(0, 1));
    await pass(tester, 1.seconds);

    expect(
      presentor.signals.read(linkHistory),
      isNull,
      reason: "a thumbnail or a jump is not a performance",
    );
    await tester.tap(find.text("Start"));
    await pass(tester, 1.seconds);
    expect(
      clock(presentor),
      greaterThan(900.ms),
      reason: "the button should start it from there",
    );
  });
}
