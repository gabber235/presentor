part of "studio_screen.dart";

class _KeyHints extends StatelessWidget {
  const _KeyHints({required this.studio});
  final StudioController studio;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: ChromeColors.line)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Wrap(
          spacing: 18,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const ChromeKeyHint(keys: ["Space"], label: "play / stop"),
            ChromeKeyHint(
              keys: const ["M"],
              label: switch (studio.placements.length) {
                _ when studio.playing => "note",
                0 => "note",
                1 => "note on this sound",
                final count => "note on these $count sounds",
              },
            ),
            if (studio.notes.isNotEmpty)
              ChromeKeyHint(
                keys: const ["Shift", "M"],
                label: studio.notesToCheck.isEmpty
                    ? "next note"
                    : "next answer",
              ),
            if (studio.selected is SelectedClips) ...const [
              ChromeKeyHint(keys: ["Shift", "click"], label: "add or drop one"),
              ChromeKeyHint(keys: ["Del"], label: "remove all"),
            ] else if (studio.placement case final p?) ...[
              if (studio.waveform == null)
                const ChromeKeyHint(
                  keys: ["Shift", "click"],
                  label: "select more",
                ),
              if (studio.waveform == null && !p.clip.track.onePerKey)
                const ChromeKeyHint(
                  keys: ["Shift", "drag"],
                  label: "link to a sound",
                ),
              if (studio.canSplit)
                ChromeKeyHint(
                  keys: [
                    if (Theme.of(context).platform == TargetPlatform.macOS)
                      "Cmd"
                    else
                      "Ctrl",
                    "B",
                  ],
                  label: "split",
                ),
              if (studio.canLift)
                const ChromeKeyHint(keys: ["Del"], label: "lift range"),
              if (studio.waveform != null)
                const ChromeKeyHint(keys: ["Esc"], label: "back"),
            ] else if (studio.selectedStage != null) ...const [
              ChromeKeyHint(
                keys: ["Shift", "drag end"],
                label: "keep the rest in place",
              ),
              ChromeKeyHint(keys: ["R"], label: "record"),
            ] else ...[
              const ChromeKeyHint(keys: ["G"], label: "go to time"),
              const ChromeKeyHint(keys: ["I", "O"], label: "mark range"),
              ChromeKeyHint(
                keys: [
                  if (Theme.of(context).platform == TargetPlatform.macOS)
                    "Option"
                  else
                    "Alt",
                  "scroll",
                ],
                label: "row height",
              ),
            ],
            if (studio.waveform != null)
              const ChromeKeyHint(keys: [",", "."], label: "slip 10 ms")
            else if (studio.selected != null)
              const ChromeKeyHint(keys: [",", "."], label: "nudge 10 ms"),
            if (studio.canUndo) const ChromeKeyHint(keys: ["Z"], label: "undo"),
            if (studio.canRedo)
              const ChromeKeyHint(keys: ["Shift", "Z"], label: "redo"),
          ],
        ),
      ),
    );
  }
}

class _TakeKeyHints extends StatelessWidget {
  const _TakeKeyHints();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: ChromeColors.line)),
    ),
    child: const SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Wrap(
        spacing: 18,
        children: [
          ChromeKeyHint(keys: ["Space"], label: "play / stop"),
          ChromeKeyHint(keys: ["Shift", "Left"], label: "visit before"),
          ChromeKeyHint(keys: ["Shift", "Right"], label: "next visit"),
          ChromeKeyHint(keys: ["I", "O"], label: "start / end here"),
          ChromeKeyHint(keys: ["Delete"], label: "leave out"),
          ChromeKeyHint(keys: ["Z"], label: "undo"),
          ChromeKeyHint(keys: ["Esc"], label: "back to the talk"),
        ],
      ),
    ),
  );
}
