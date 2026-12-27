import "package:flutter/foundation.dart";
import "package:flutter/services.dart";
import "package:flutter_hooks/flutter_hooks.dart";
import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// What a deck adds to the presenter's tools ([Deck.presenter]): [actions]
/// with a button and a shortcut, [panels] next to the notes, or a [layout]
/// of its own.
///
/// ```dart
/// final spin = PresenterAction(
///   id: "spin",
///   label: "Spin the wheel",
///   icon: Icons.casino_rounded,
///   shortcuts: const [SingleActivator(LogicalKeyboardKey.keyS)],
///   isAvailable: (presentor) => presentor.currentSlide?.id == "wheel",
///   onInvoke: (presentor) => presentor.signals.set(spins, 1),
/// );
///
/// Deck(
///   presenter: PresenterInterface(
///     actions: [spin],
///     panels: [
///       PresenterPanel(title: "Standings", builder: (_) => Scoreboard()),
///     ],
///   ),
///   ...
/// )
/// ```
///
/// All of it stays in the presenter's window; the audience's dock never
/// shows an action or a panel.
@immutable
class PresenterInterface {
  /// Adds [actions] and [panels] to the presenter view, or lays the whole
  /// view out with [layout].
  const PresenterInterface({
    this.actions = const [],
    this.parameters = const [],
    this.outcomeFields = const {},
    this.panels = const [],
    this.layout,
  });

  /// The presenter view as Presentor lays it out, with nothing added.
  static const standard = PresenterInterface();

  /// What the presenter can do besides moving through the deck.
  final List<PresenterAction> actions;

  /// The controls in Studio that tune this talk's behavior.
  final List<StudioParameter<Object>> parameters;

  /// Editable fields of recorded results, keyed by versioned operation.
  /// Only the named fields may be changed. Other data stays as recorded.
  final Map<String, List<StudioParameter<Object>>> outcomeFields;

  /// Panels beside the notes, from top to bottom.
  final List<PresenterPanel> panels;

  /// Builds the presenter view in place of [DefaultPresenterLayout], from
  /// widgets of its own and the parts of the default one, such as
  /// [PresenterLivePicture], [PresenterNextPicture], [PresenterNotes],
  /// [PresenterClock], [PresenterSlideStrip] and [PresenterToolbar]. What it
  /// shows of the presentation comes from [PresenterScene.of].
  ///
  /// The keys, and the question before an action with a
  /// [PresenterAction.confirmation], work whatever the layout leaves out.
  final WidgetBuilder? layout;

  /// The interface of the deck around [context], or [standard].
  static PresenterInterface of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<PresenterInterfaceScope>()
          ?.interface ??
      standard;

  /// The action with [id], or `null` when there is none.
  PresenterAction? actionOf(String id) {
    for (final action in actions) {
      if (action.id == id) return action;
    }
    return null;
  }

  /// The shortcuts that invoke [action]: all but those that are taken, by
  /// the presentation or by an action before it. See [conflicts].
  List<SingleActivator> shortcutsOf(PresenterAction action) {
    final taken = <SingleActivator>[];
    for (final each in actions) {
      final free = [
        for (final shortcut in each.shortcuts)
          if (!Interaction.reserves(shortcut) &&
              !taken.any(shortcut.sameKeysAs))
            shortcut,
      ];
      if (each.id == action.id) return free;
      taken.addAll(free);
    }
    return const [];
  }

  /// What is wrong with the [actions], in words for the author of the deck:
  /// ids used twice and shortcuts that are taken.
  List<String> get conflicts {
    final ids = <String>{};
    final names = <String>{};
    return [
      for (final parameter in parameters)
        if (!names.add(parameter.name))
          'Two Studio parameters have the name "${parameter.name}"',
      for (final action in actions)
        if (!ids.add(action.id))
          'Two presenter actions have the id "${action.id}"'
        else
          for (final shortcut in action.shortcuts)
            if (!shortcutsOf(action).any(shortcut.sameKeysAs))
              '${shortcut.keyLabels.join(" + ")} of the presenter action '
                  '"${action.id}" is already taken',
    ];
  }
}

/// Gives [interface] to the presentation below. A [Deck] places one with
/// its [Deck.presenter]; use one around a [Presentation] made without a
/// deck.
class PresenterInterfaceScope extends InheritedWidget {
  /// Provides [interface] to [child].
  const PresenterInterfaceScope({
    required this.interface,
    required super.child,
    super.key,
  });

  /// What the presenter gets.
  final PresenterInterface interface;

  @override
  bool updateShouldNotify(PresenterInterfaceScope oldWidget) =>
      interface != oldWidget.interface;
}

/// Something the presenter can do in a deck, with one definition for its
/// shortcut and its button ([PresenterActionButton]).
///
/// Both ask [isAvailable] again at the moment they are used, and once more
/// when the presenter answers the [confirmation], so a button that is a
/// frame behind does nothing it should not.
@immutable
class PresenterAction {
  /// Creates an action that calls [onInvoke].
  const PresenterAction({
    required this.id,
    required this.label,
    required this.icon,
    required this.onInvoke,
    this.shortcuts = const [],
    this.isAvailable = _always,
    this.isActive = _never,
    this.confirmation,
    this.publicConfirmation,
    this.isLocal = false,
  });

  static bool _always(Presentor presentor) => true;
  static bool _never(Presentor presentor) => false;

  /// Names the action among those of the deck.
  final String id;

  /// What the button says.
  final String label;

  /// The icon on the button.
  final IconData icon;

  /// The keys that do it, in either window. They rest while a text field is
  /// edited or a blank screen is up.
  ///
  /// A key of the presentation itself, such as Space or B, cannot be taken.
  /// The digits can: while the action [isAvailable], its digit no longer
  /// marks a player or types a slide number.
  final List<SingleActivator> shortcuts;

  /// Whether it can be done now. Called every frame while its button shows,
  /// so it should only read.
  final bool Function(Presentor presentor) isAvailable;

  /// Whether what it toggles is on, which lights its button. Called every
  /// frame while its button shows, so it should only read.
  final bool Function(Presentor presentor) isActive;

  /// What to ask before doing it, such as "End the round?", or `null` to do
  /// it at once. The presenter answers by using the action again or with
  /// the button in the question, within a few seconds and on the same step.
  final String? confirmation;

  /// An audience safe question for a shared screen. Defaults to a generic prompt.
  final String? publicConfirmation;

  /// Whether it only changes what the next key means, such as an action after
  /// which digits type a slide number.
  ///
  /// In a browser the presenter view has a tab of its own and has the slides
  /// do an action. A local one is done in the tab that is used, because that
  /// is where the next key comes.
  final bool isLocal;

  /// Does it, on the presentation as it runs now.
  final void Function(Presentor presentor) onInvoke;
}

/// A panel beside the notes in the presenter view, with [title] over what
/// [builder] builds.
@immutable
class PresenterPanel {
  /// Creates a panel called [title].
  const PresenterPanel({required this.title, required this.builder});

  /// The words over the panel.
  final String title;

  /// Builds the panel at a fixed width and the height it asks for; the
  /// panels scroll together. The context has a [PresenterScene]. Text fields
  /// and other controls belong in a [ChromeTheme].
  final WidgetBuilder builder;
}

/// Does a [PresenterAction] of the deck, as its shortcut and its button do.
class InvokePresenterAction extends Intent {
  /// Creates the intent for the action called [id].
  const InvokePresenterAction(this.id);

  /// The [PresenterAction.id].
  final String id;
}

/// Something that waits for the presenter to say it again before it
/// happens. The presentation makes and answers them.
class PendingConfirmation {
  /// Asks [question] before calling [onConfirmed].
  PendingConfirmation({
    required this.operation,
    required this.question,
    required this.publicQuestion,
    required this.keys,
    required this.again,
    required this.presentor,
    required this.onConfirmed,
    this.position,
  });

  /// What waits, such as an action's id: asking for it again confirms it.
  final String operation;

  /// The question in the presenter's own window.
  final String question;

  /// The question where the audience may read along, which gives nothing
  /// private away.
  final String publicQuestion;

  /// The keys that say it again, or none when only the button does.
  final List<String> keys;

  /// What the keys do, such as "again to reveal".
  final String again;

  /// The presentation it was asked in; the answer counts for no other.
  final Presentor presentor;

  /// The step it was asked at, when it is void at any other.
  final PresentationPosition? position;

  /// Does what was asked.
  final VoidCallback onConfirmed;
}

/// Answers [pending] with yes. Does nothing once another question, or none,
/// is up.
class ConfirmPending extends Intent {
  /// Creates the intent to confirm [pending].
  const ConfirmPending(this.pending);

  /// The question that is answered.
  final PendingConfirmation pending;
}

/// Takes the question that is up away without doing what it asks.
class CancelPending extends Intent {
  /// Creates the intent.
  const CancelPending();
}

/// Asks a [PendingConfirmation], with its keys and buttons to answer it.
class ConfirmationPrompt extends StatelessWidget {
  /// Asks [pending] in the presenter's own window, or in the words fit for
  /// the audience when [public].
  const ConfirmationPrompt({
    required this.pending,
    this.public = false,
    super.key,
  });

  /// What is asked.
  final PendingConfirmation pending;

  /// Whether the audience may see the prompt.
  final bool public;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                public ? pending.publicQuestion : pending.question,
                style: 17.0.chrome(weight: 650),
              ),
            ),
            const SizedBox(width: 14),
            if (pending.keys.isNotEmpty) ...[
              ChromeKeyHint(keys: pending.keys, label: pending.again),
              const SizedBox(width: 14),
            ],
            _PromptButton(
              label: "Confirm",
              color: ChromeColors.accent,
              intent: ConfirmPending(pending),
            ),
            const SizedBox(width: 8),
            const _PromptButton(
              label: "Cancel",
              color: ChromeColors.raised,
              intent: CancelPending(),
            ),
          ],
        ),
      ),
    );
  }
}

class _PromptButton extends StatelessWidget {
  const _PromptButton({
    required this.label,
    required this.color,
    required this.intent,
  });

  final String label;
  final Color color;
  final Intent intent;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Material(
      color: color,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: () => Actions.maybeInvoke(context, intent),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Text(label, style: 15.0.chrome(weight: 600)),
        ),
      ),
    ),
  );
}

/// The presentation as the presenter view shows it, for the widgets of a
/// [PresenterInterface.layout] or [PresenterPanel].
///
/// Whoever reads it rebuilds on every step.
class PresenterScene extends InheritedWidget {
  /// Provides the scene at [slide] and [stage] to [child].
  const PresenterScene({
    required this.presentor,
    required this.slide,
    required this.stage,
    required this.steps,
    required this.next,
    required this.canvasSize,
    required this.title,
    required this.audience,
    required this.ink,
    required super.child,
    super.key,
  });

  /// The running presentation.
  final Presentor presentor;

  /// The index of the slide shown, from 0; the last slide after the end.
  final int slide;

  /// The step of [slide] shown, from 0.
  final int stage;

  /// Every step of [slide], with its notes.
  final List<ScriptStep> steps;

  /// The step after this one, or `null` at the end of the deck.
  final PresentationPosition? next;

  /// The size slides are laid out at before they are scaled down.
  final Size canvasSize;

  /// The name of the deck.
  final String? title;

  /// What the audience sees besides the slide.
  final AudienceView audience;

  /// The drawings and laser dot of the slides, if any.
  final SlideInk? ink;

  /// The step shown.
  ScriptStep get step => steps[stage];

  /// The scene around [context]; throws outside a [PresenterView].
  static PresenterScene of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PresenterScene>() ??
      (throw FlutterError(
        "This widget is part of the presenter view. Use it in "
        "PresenterInterface.layout or in a PresenterPanel.",
      ));

  @override
  bool updateShouldNotify(PresenterScene oldWidget) => true;
}

/// The button of [action], greyed out while it cannot be done and lit while
/// what it toggles is on. The action must be one of the deck's
/// [PresenterInterface.actions].
class PresenterActionButton extends HookWidget {
  /// Creates the button of [action].
  const PresenterActionButton(this.action, {super.key});

  /// What the button does.
  final PresenterAction action;

  @override
  Widget build(BuildContext context) {
    final interface = PresenterInterface.of(context);
    final registered = interface.actionOf(action.id);
    assert(
      registered != null,
      'Add the presenter action "${action.id}" to PresenterInterface.actions',
    );
    final current = registered ?? action;
    final presentor = PresenterScene.of(context).presentor;
    (bool, bool) read() => (
      registered != null && current.isAvailable(presentor),
      current.isActive(presentor),
    );

    final (available, active) = read();
    final shown = useRef((available, active))..value = (available, active);
    final refresh = useState(0);
    useTicker((_) {
      if (read() != shown.value) refresh.value++;
    });
    final shortcut = interface.shortcutsOf(current).firstOrNull;

    return Semantics(
      button: true,
      enabled: available,
      toggled: active ? true : null,
      child: Material(
        color: active ? ChromeColors.accent : ChromeColors.raised,
        borderRadius: BorderRadius.circular(11),
        child: InkWell(
          onTap: available
              ? () => Actions.maybeInvoke(
                  context,
                  InvokePresenterAction(current.id),
                )
              : null,
          borderRadius: BorderRadius.circular(11),
          hoverColor: ChromeColors.line,
          child: Opacity(
            opacity: available ? 1 : 0.4,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(current.icon, size: 20, color: ChromeColors.text),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      current.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: 15.0.chrome(weight: 600),
                    ),
                  ),
                  if (shortcut != null) ...[
                    const SizedBox(width: 12),
                    ExcludeSemantics(
                      child: ChromeKeyCap(shortcut.keyLabels.join(" + ")),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The keys of a shortcut, to compare and to show.
extension ShortcutKeys on SingleActivator {
  /// Whether [other] is pressed with the same keys.
  bool sameKeysAs(SingleActivator other) =>
      trigger == other.trigger &&
      control == other.control &&
      shift == other.shift &&
      alt == other.alt &&
      meta == other.meta;

  /// The keys in words, such as Shift and G.
  List<String> get keyLabels => [
    if (control) "Ctrl",
    if (meta && defaultTargetPlatform == TargetPlatform.macOS)
      "Cmd"
    else if (meta)
      "Meta",
    if (alt) "Alt",
    if (shift) "Shift",
    if (trigger == LogicalKeyboardKey.space) "Space" else trigger.keyLabel,
  ];
}
