part of "studio_screen.dart";

class _TakeList extends StatelessWidget {
  const _TakeList({
    required this.takes,
    required this.onPerform,
    required this.onRemove,
  });

  final StudioTakes takes;
  final VoidCallback? onPerform;
  final ValueChanged<TakeEntry> onRemove;

  static String _nameOf(TakeEntry entry) => entry.started?.stamp ?? entry.id;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFF15181F),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: _ChromeButton(
            key: const ValueKey("take_record"),
            label: "Record performance",
            icon: Icons.fiber_manual_record_rounded,
            on: true,
            onPressed: onPerform,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          child: Text(
            "Each one keeps a copy of the code, pictures and sounds of this "
            "talk on this computer, so it plays the same later.",
            style: 12.0.chrome(color: ChromeColors.muted, height: 1.4),
          ),
        ),
        if (takes.opened == null)
          if (takes.message case final message?)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Text(message, style: 13.0.chrome(color: _problemInk)),
            ),
        Expanded(
          child: takes.entries.isEmpty
              ? Center(
                  child: Text(
                    "No performances yet",
                    style: 13.0.chrome(color: ChromeColors.muted),
                  ),
                )
              : ListView(
                  children: [
                    for (final entry in takes.entries)
                      _TakeRow(
                        key: ValueKey("take:${entry.id}"),
                        entry: entry,
                        name: _nameOf(entry),
                        isOpen: takes.opened?.take.id == entry.id,
                        onOpen: () => unawaited(takes.open(entry.id)),
                        onRemove: () => onRemove(entry),
                      ),
                  ],
                ),
        ),
      ],
    ),
  );
}

class _TakeRow extends StatelessWidget {
  const _TakeRow({
    required this.entry,
    required this.name,
    required this.isOpen,
    required this.onOpen,
    required this.onRemove,
    super.key,
  });

  final TakeEntry entry;
  final String name;
  final bool isOpen;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Material(
    color: isOpen ? const Color(0xFF2C303A) : Colors.transparent,
    child: InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: 14.0.chrome(weight: 600)),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (entry.length case final length?) length.browserLabel,
                      if (entry.length != null) "${entry.visits} visits",
                      if (entry.bytes > 0) entry.bytes.asFileSize,
                      if (entry.isRecording)
                        "being recorded"
                      else if (!entry.isWhole)
                        "not whole",
                    ].join(", "),
                    style: 12.0.chrome(
                      color: entry.isWhole || entry.isRecording
                          ? ChromeColors.muted
                          : _problemInk,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: "Remove this performance",
              icon: const Icon(Icons.delete_outline_rounded, size: 17),
              color: ChromeColors.muted,
              onPressed: onRemove,
            ),
          ],
        ),
      ),
    ),
  );
}
