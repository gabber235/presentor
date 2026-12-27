import "package:flutter/services.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";
import "package:presentor/quiz.dart";
import "package:presentor/src/quiz/quiz_outcomes.dart";
import "package:presentor/src/script/script.dart" show CueScript;
import "package:presentor/takes.dart";

/// Optional scoring, presentation controls and celebration behavior.
class Quiz extends PresentationExtension with QuizOutcomes {
  /// Adds a quiz to a deck through its extensions.
  const Quiz({required this.players, this.memory, this.celebration});

  /// Who can answer, in digit key order.
  @override
  final List<Player> players;

  /// Where scores survive a relaunch, or the deck's default when null.
  final ScoreMemory? memory;

  /// The audience celebration for an accepted answer.
  final CelebrationBuilder? celebration;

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
        recordedProgress: {
          for (final item in celebrations)
            ?item.celebration.award: item.progress,
        },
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
  );
  VoidCallback? detach;
  TakeSources? inheritedSources;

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

  bool key(KeyEvent event) {
    final digit = event.digit;
    if (digit == null) return false;
    final slide = widget.presentor.currentSlide;
    if (slide == null || keeper.value.questionOf(slide.id) == null) {
      return false;
    }
    final player = keeper.value.playerOfDigit(digit);
    if (player != null) toggle(player);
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
            ],
            panels: interface.panels,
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
