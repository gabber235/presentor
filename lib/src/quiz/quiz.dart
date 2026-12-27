import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";
import "package:presentor/src/quiz/linked_scores.dart";
import "package:presentor/src/quiz/quiz_outcomes.dart";
import "package:presentor/src/quiz/quiz_scripts.dart" show resumeScores;
import "package:presentor/src/script/script.dart" show CueScript;
import "package:presentor/takes.dart";

/// Optional scoring, presentation controls and celebration behavior.
///
/// On a slide with a question, the digit of a player marks them, and once
/// more takes the mark back. A digit without a player starts a slide number,
/// as it does on other slides. N, or Go to slide in the presenter view, makes
/// the next digit a slide number whoever it belongs to.
class Quiz extends PresentationExtension with QuizOutcomes {
  /// Adds a quiz to a deck through its extensions.
  const Quiz({
    required this.players,
    this.memory,
    this.start = ScoreStart.fresh,
    this.celebration,
    this.showsStandings = true,
  });

  /// Who can answer, in digit key order.
  @override
  final List<Player> players;

  /// Where scores survive a relaunch, or the deck's default when null.
  final ScoreMemory? memory;

  /// What a show does with the scores of the last one.
  final ScoreStart start;

  /// The audience celebration for an accepted answer.
  final CelebrationBuilder? celebration;

  /// Whether the presenter view has a panel with the [QuizStandings].
  final bool showsStandings;

  /// The quiz configured on [deck], when it has one.
  static Quiz? of(Deck deck) => deck.extensions.whereType<Quiz>().firstOrNull;

  @override
  Iterable<SoundTrack> liveEffects(Deck deck) sync* {
    if (players.isEmpty) return;
    for (final slide in deck.slides) {
      if (slide.question?.landing case CueScript(
        payload: final SoundTrack track,
      )) {
        yield track;
      }
    }
  }

  @override
  Map<SoundTrack, String> recurringEffects(Deck deck) => {
    if (players.length >= 3)
      for (final slide in deck.slides)
        if (slide.question?.landing case CueScript(
          payload: final SoundTrack track,
        ))
          track: slide.id,
  };

  @override
  Widget build(
    BuildContext context, {
    required Presentor presentor,
    required String? title,
    required Widget child,
  }) => players.isEmpty
      ? child
      : _QuizSession(
          quiz: this,
          presentor: presentor,
          title: title,
          child: child,
        );

  @override
  Widget preview(
    BuildContext context, {
    required Deck deck,
    required Widget child,
  }) {
    if (players.isEmpty) return child;
    final replay = TakeReplayScope.maybeOf(context);
    final scores = replay == null
        ? Scores.forDeck(players: players, slides: deck.slides)
        : TakeScores.at(replay.resolved, replay.at, deck);
    final celebrations = replay == null
        ? const <TakeCelebration>[]
        : TakeScores.celebrationsAt(replay.resolved, replay.at, scores);
    return PresentationContributions(
      state: {quizScores: quizScores.dataOf(scores)},
      child: ScoresScope(
        scores: scores,
        recorded: replay == null
            ? const RecordedScores(progress: {}, changes: [])
            : RecordedScores(
                progress: {
                  for (final item in celebrations)
                    ?item.celebration.award: item.progress,
                },
                changes: TakeScores.changesAt(replay.resolved, replay.at, deck),
              ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            child,
            for (final item in celebrations)
              IgnorePointer(
                child: Builder(
                  builder: (context) {
                    final progress = AlwaysStoppedAnimation(item.progress);
                    return celebration?.call(
                          context,
                          item.celebration,
                          progress,
                        ) ??
                        PlayerCelebration(
                          celebration: item.celebration,
                          progress: progress,
                        );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// An input that awards or corrects a player's current answer.
class ToggleAnswer extends Intent {
  /// Toggles [player] on the current question.
  const ToggleAnswer(this.player);

  /// Who answered.
  final Player player;
}

class _QuizSession extends StatefulWidget {
  const _QuizSession({
    required this.quiz,
    required this.presentor,
    required this.title,
    required this.child,
  });

  final Quiz quiz;
  final Presentor presentor;
  final String? title;
  final Widget child;

  @override
  State<_QuizSession> createState() => _QuizSessionState();
}

class _QuizSessionState extends State<_QuizSession> {
  late final ScoreKeeper keeper = ScoreKeeper(
    players: widget.quiz.players,
    slides: widget.presentor.slides,
    memory: widget.quiz.memory ?? ScoreMemory.userFile(widget.title ?? "quiz"),
    start: widget.quiz.start,
  );
  String? numberingOn;
  VoidCallback? detach;
  TakeSources? inheritedSources;
  late List<LinkedScores> linked = [LinkedScores(keeper, widget.presentor)];

  List<TakeSource> sources(Presentor presentor) => [
    TakeScores(keeper, presentor: presentor),
    ...?inheritedSources?.create(presentor),
  ];

  @override
  void initState() {
    super.initState();
    detach = keeper.attach(widget.presentor.signals);
  }

  @override
  void didUpdateWidget(_QuizSession oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.presentor != widget.presentor ||
        oldWidget.quiz != widget.quiz) {
      detach?.call();
      linked = [LinkedScores(keeper, widget.presentor)];
      keeper.updateDeck(
        players: widget.quiz.players,
        slides: widget.presentor.slides,
      );
      detach = keeper.attach(widget.presentor.signals);
    }
  }

  @override
  void dispose() {
    detach?.call();
    keeper.dispose();
    super.dispose();
  }

  void toggle(Player player) {
    final slide = widget.presentor.currentSlide;
    if (slide == null || keeper.value.questionOf(slide.id) == null) return;
    widget.presentor.scripts.play(toggleAnswer(slide.id, player));
  }

  bool numbers(Presentor presentor) =>
      numberingOn != null && numberingOn == presentor.currentSlide?.id;

  void toggleNumbering(Presentor presentor) {
    numberingOn = numbers(presentor) ? null : presentor.currentSlide?.id;
  }

  bool key(KeyEvent event) {
    if (numbers(widget.presentor)) {
      numberingOn = null;
      return event.logicalKey == LogicalKeyboardKey.escape;
    }
    final digit = event.digit;
    if (digit == null) return false;
    final slide = widget.presentor.currentSlide;
    if (slide == null || keeper.value.questionOf(slide.id) == null) {
      return false;
    }
    final player = keeper.value.playerOfDigit(digit);
    if (player == null) return false;
    toggle(player);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final interface = PresenterInterface.of(context);
    inheritedSources = TakeSources.maybeOf(context);
    return ValueListenableBuilder<Scores>(
      valueListenable: keeper,
      builder: (context, scores, _) => ScoresScope(
        scores: scores,
        keeper: keeper,
        child: PresenterInterfaceScope(
          interface: PresenterInterface(
            actions: [
              ...interface.actions,
              PresenterAction(
                id: "quiz.clear",
                label: "Clear every score",
                icon: Icons.restart_alt,
                shortcuts: const [
                  SingleActivator(
                    LogicalKeyboardKey.backspace,
                    shift: true,
                    includeRepeats: false,
                  ),
                ],
                confirmation: "Clear every score?",
                publicConfirmation: "Clear all scores?",
                isAvailable: (_) => scores.players.isNotEmpty,
                onInvoke: (presentor) => presentor.scripts.play(clearScores()),
              ),
              PresenterAction(
                id: "quiz.goToSlide",
                label: "Go to slide",
                icon: Icons.pin_outlined,
                shortcuts: const [
                  SingleActivator(
                    LogicalKeyboardKey.keyN,
                    includeRepeats: false,
                  ),
                ],
                isActive: numbers,
                isLocal: true,
                onInvoke: toggleNumbering,
              ),
              if (keeper.last case final last?)
                PresenterAction(
                  id: "quiz.resume",
                  label: "Resume last scores",
                  icon: Icons.restore,
                  onInvoke: (presentor) =>
                      presentor.scripts.play(resumeScores(last)),
                ),
            ],
            panels: [
              ...interface.panels,
              if (widget.quiz.showsStandings)
                PresenterPanel(
                  title: "Standings",
                  builder: (_) => const QuizStandings(),
                ),
              if (keeper.saveProblem != null)
                PresenterPanel(
                  title: "Scores are not saved",
                  builder: (_) => Text(
                    "The show goes on, but a restart would lose them. "
                    "Presentor tries again at the next point.",
                    style: 15.0.chrome(weight: 400),
                  ),
                ),
            ],
            layout: interface.layout,
            parameters: interface.parameters,
            outcomeFields: interface.outcomeFields,
          ),
          child: TakeSources(
            create: sources,
            child: Actions(
              actions: {
                ToggleAnswer: CallbackAction<ToggleAnswer>(
                  onInvoke: (intent) => toggle(intent.player),
                ),
              },
              child: PresentationContributions(
                onKey: key,
                dock: QuizBoard(
                  slideId: widget.presentor.currentSlide?.id ?? "",
                ),
                linked: linked,
                overlay: QuizCelebrations(builder: widget.quiz.celebration),
                presenterHeader: QuizAnswers(
                  slideId: widget.presentor.currentSlide?.id ?? "",
                ),
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
