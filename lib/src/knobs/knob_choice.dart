import "package:material_ui/material_ui.dart";
import "package:presentor/presentor.dart";

/// A switch for something that is on or off.
class KnobSwitch extends StatelessWidget {
  /// Creates the switch of [edit].
  const KnobSwitch(this.edit, {super.key});

  /// What to turn on or off.
  final KnobEdit<bool> edit;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    heightFactor: 1,
    child: SizedBox(
      height: 24,
      child: FittedBox(
        child: MergeSemantics(
          child: Semantics(
            label: edit.spoken,
            child: Switch(
              value: edit.value,
              activeThumbColor: const Color(0xFF191C23),
              activeTrackColor: StudioColors.accent,
              onChanged: edit.set,
            ),
          ),
        ),
      ),
    ),
  );
}

/// A choice between a few ids with their words: beside each other where they
/// fit, and in a menu where they do not.
class KnobChoice extends StatelessWidget {
  /// Creates the choice of [edit] between [choices].
  const KnobChoice(this.edit, this.choices, {super.key});

  /// The id to change.
  final KnobEdit<String> edit;

  /// The words of each choice, by its id.
  final Map<String, String> choices;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: edit.spoken,
    child: LayoutBuilder(builder: _fitting),
  );

  Widget _fitting(BuildContext context, BoxConstraints box) {
    final letters = choices.values.fold(0, (sum, words) => sum + words.length);
    final fits = letters * 7.5 + choices.length * 20 <= box.maxWidth;
    return fits && choices.length <= 4
        ? _ChoiceButtons(edit, choices)
        : _ChoiceMenu(edit, choices);
  }
}

/// A small button in a control, such as for a set of values that go well
/// together. Set them from [onPressed] with [KnobEdit.set].
class KnobButton extends StatelessWidget {
  /// Creates a button called [label].
  const KnobButton(this.label, {required this.onPressed, this.icon, super.key});

  /// What the button says.
  final String label;

  /// The icon before it, or null.
  final IconData? icon;

  /// What it does, or null while it cannot be used.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    style: TextButton.styleFrom(
      foregroundColor: ChromeColors.text,
      backgroundColor: StudioColors.field,
      textStyle: 13.0.chrome(weight: 600),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      minimumSize: const Size(0, 30),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    ),
    icon: icon == null ? null : Icon(icon, size: 16),
    label: Text(label),
    onPressed: onPressed,
  );
}

class _ChoiceButtons extends StatelessWidget {
  const _ChoiceButtons(this.edit, this.choices);

  final KnobEdit<String> edit;
  final Map<String, String> choices;

  @override
  Widget build(BuildContext context) => Container(
    height: 32,
    padding: const EdgeInsets.all(2),
    decoration: BoxDecoration(
      color: StudioColors.field,
      borderRadius: BorderRadius.circular(7),
    ),
    child: Row(
      children: [
        for (final MapEntry(key: id, value: words) in choices.entries)
          Expanded(
            flex: words.length + 3,
            child: Semantics(
              button: true,
              selected: id == edit.value,
              child: Material(
                color: id == edit.value
                    ? StudioColors.raised
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(5),
                child: InkWell(
                  borderRadius: BorderRadius.circular(5),
                  onTap: () => edit.set(id),
                  child: Center(
                    child: Text(
                      words,
                      maxLines: 1,
                      style: 13.0.chrome(
                        weight: id == edit.value ? 600 : 500,
                        color: id == edit.value
                            ? ChromeColors.text
                            : ChromeColors.muted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _ChoiceMenu extends StatelessWidget {
  const _ChoiceMenu(this.edit, this.choices);

  final KnobEdit<String> edit;
  final Map<String, String> choices;

  @override
  Widget build(BuildContext context) => Container(
    height: 32,
    padding: const EdgeInsets.only(left: 9, right: 4),
    decoration: BoxDecoration(
      color: StudioColors.field,
      borderRadius: BorderRadius.circular(6),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: choices.containsKey(edit.value) ? edit.value : null,
        isExpanded: true,
        isDense: true,
        dropdownColor: StudioColors.field,
        borderRadius: BorderRadius.circular(8),
        style: 13.0.chrome(),
        iconEnabledColor: ChromeColors.muted,
        iconSize: 20,
        items: [
          for (final MapEntry(key: id, value: words) in choices.entries)
            DropdownMenuItem(
              value: id,
              child: Text(words, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (id) {
          if (id != null) edit.set(id);
        },
      ),
    ),
  );
}
