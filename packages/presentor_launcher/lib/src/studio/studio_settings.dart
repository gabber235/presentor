part of "studio_screen.dart";

/// What the talk lets the presenter change: of the slide shown first, then of
/// the whole talk, and the way to the other slides.
class _Settings extends StatefulWidget {
  const _Settings({required this.studio});

  final StudioController studio;

  @override
  State<_Settings> createState() => _SettingsState();
}

class _SettingsState extends State<_Settings> {
  /// How many controls fit without a search.
  static const _few = 8;

  String _query = "";

  StudioController get _studio => widget.studio;

  bool _finds(StudioControl control) =>
      control.label.toLowerCase().contains(_query) ||
      control.knobs.any((knob) => knob.label.toLowerCase().contains(_query));

  List<Widget> _section(
    String title,
    Iterable<StudioControl> controls, {
    String? of,
  }) {
    final found = controls.where(_finds).toList();
    if (found.isEmpty) return const [];
    return [
      _SettingsHeading(title, of: of),
      for (final control in found)
        _ControlLine(
          key: ObjectKey(control),
          studio: _studio,
          control: control,
        ),
    ];
  }

  /// [sections] with the signals of the slide that is shown, which their
  /// controls can follow. They wait for the first slide.
  List<Widget> _withSlide(List<Widget> sections) => switch (_studio.slideData) {
    null when _studio.shownSlide != null => const [],
    null => sections,
    final data => [
      PresentationData(
        presentor: data.presentor,
        signals: data.signals,
        isBeside: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: sections,
        ),
      ),
    ],
  };

  @override
  Widget build(BuildContext context) {
    final here = _studio.shownSlide;
    final mine = here == null
        ? const <StudioControl>[]
        : _studio.controlsOf(here);
    final others = {
      for (var slide = 0; slide < _studio.deck.slides.length; slide++)
        if (slide != here && _studio.controlsOf(slide).any(_finds))
          slide: _studio.controlsOf(slide).where(_finds).toList(),
    };
    final count = [
      mine.length,
      _studio.controlsOfTalk.length,
      for (final controls in others.values) controls.length,
    ].sum;
    final shared = _studio.sharedKnobNames;
    final unoffered = _studio.unofferedKnobs;
    final sections = [
      if (here != null)
        ..._section("This slide", mine, of: _studio.nameOfSlide(here)),
      ..._section("Whole talk", _studio.controlsOfTalk),
      if (others.isNotEmpty) ...[
        const _SettingsHeading("Other slides"),
        for (final MapEntry(key: slide, value: controls) in others.entries)
          _SlideLine(
            name: _studio.nameOfSlide(slide),
            finds: _query.isEmpty
                ? "${controls.length}"
                : controls.map((control) => control.label).join(", "),
            changed: controls.any(_studio.isChanged),
            onOpen: () => _studio.goToSlide(slide),
          ),
      ],
    ];
    return Column(
      key: const ValueKey("studio_settings"),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text("Settings", style: 14.0.chrome(weight: 650))),
            IconButton(
              key: const ValueKey("studio_handles"),
              visualDensity: VisualDensity.compact,
              tooltip: _studio.showsHandles
                  ? "Hide slide handles"
                  : "Show slide handles",
              icon: Icon(
                _studio.showsHandles
                    ? Icons.control_camera_rounded
                    : Icons.visibility_off_outlined,
                size: 17,
              ),
              color: _studio.showsHandles
                  ? StudioColors.accent
                  : ChromeColors.muted,
              onPressed: () => _studio.showsHandles = !_studio.showsHandles,
            ),
          ],
        ),
        if (count > _few || _query.isNotEmpty)
          _SettingsSearch(
            onChanged: (text) =>
                setState(() => _query = text.trim().toLowerCase()),
          ),
        for (final name in shared)
          _SettingsNote(
            'Settings named "$name" change together. Give each a unique name '
            "in the code.",
          ),
        if (sections.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              "No matching settings",
              style: 13.0.chrome(color: ChromeColors.muted),
            ),
          ),
        ..._withSlide(sections),
        if (unoffered.isNotEmpty && _query.isEmpty) ...[
          const _SettingsHeading("Saved settings without controls"),
          for (final MapEntry(key: name, :value) in unoffered.entries)
            _UnofferedLine(
              name: name,
              value: "$value",
              onForget: () => _studio.forgetKnob(name),
            ),
        ],
        const Divider(height: 28, color: ChromeColors.line),
      ],
    );
  }
}

/// One control of the talk, in Studio's look. It stands out while the pointer
/// is on its handle on the slide, and comes into view once that is taken.
class _ControlLine extends StatefulWidget {
  const _ControlLine({required this.studio, required this.control, super.key});

  final StudioController studio;
  final StudioControl control;

  @override
  State<_ControlLine> createState() => _ControlLineState();
}

class _ControlLineState extends State<_ControlLine> {
  bool _wasTaken = false;
  bool _under = false;

  bool get _active => widget.studio.activeControl == widget.control;

  void _pointer({required bool under}) {
    setState(() => _under = under);
    widget.studio.pointAt(under ? widget.control : null);
  }

  void _comeIntoView() {
    final taken = _active && widget.studio.takesControl;
    if (taken && !_wasTaken) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        // Of one that does not fit the top is worth more than the end.
        final fits =
            context.size!.height <=
            Scrollable.of(context).position.viewportDimension;
        unawaited(
          Scrollable.ensureVisible(
            context,
            duration: 180.ms,
            alignmentPolicy: fits
                ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
                : ScrollPositionAlignmentPolicy.explicit,
          ),
        );
      });
    }
    _wasTaken = taken;
  }

  @override
  Widget build(BuildContext context) {
    _comeIntoView();
    final control = widget.control;
    final edit = widget.studio.editOf(control);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: MouseRegion(
        onEnter: (_) => _pointer(under: true),
        onExit: (_) => _pointer(under: false),
        child: AnimatedContainer(
          duration: 120.ms,
          padding: const EdgeInsets.fromLTRB(9, 5, 9, 9),
          decoration: BoxDecoration(
            color: control.knobs.length > 1 ? const Color(0xFF1F232C) : null,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: _active && !_under
                  ? const Color(0x66C4B8FF)
                  : Colors.transparent,
            ),
          ),
          child: StudioWatch(
            shows: (control, edit.value, edit.problem),
            builder: () => ControlGuard(
              label: control.label,
              onGone: edit.done,
              builder: (context) => control.build(context, edit),
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsHeading extends StatelessWidget {
  const _SettingsHeading(this.title, {this.of});

  final String title;
  final String? of;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10, bottom: 6),
    child: Row(
      children: [
        Text(
          title,
          style: 12.0.chrome(weight: 600, color: const Color(0xFFC6BAFF)),
        ),
        if (of case final of?) ...[
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              of,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: 12.0.chrome(color: ChromeColors.muted),
            ),
          ),
        ],
      ],
    ),
  );
}

class _SlideLine extends StatelessWidget {
  const _SlideLine({
    required this.name,
    required this.finds,
    required this.changed,
    required this.onOpen,
  });

  final String name;
  final String finds;
  final bool changed;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onOpen,
    borderRadius: BorderRadius.circular(5),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
      child: Row(
        spacing: 7,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: 13.0.chrome(weight: 550),
            ),
          ),
          if (changed)
            const DecoratedBox(
              decoration: BoxDecoration(
                color: StudioColors.accent,
                shape: BoxShape.circle,
              ),
              child: SizedBox.square(dimension: 6),
            ),
          Expanded(
            child: Text(
              finds,
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: 12.0.chrome(color: ChromeColors.muted),
            ),
          ),
          const Icon(
            Icons.chevron_right_rounded,
            size: 16,
            color: ChromeColors.muted,
          ),
        ],
      ),
    ),
  );
}

class _UnofferedLine extends StatelessWidget {
  const _UnofferedLine({
    required this.name,
    required this.value,
    required this.onForget,
  });

  final String name;
  final String value;
  final VoidCallback onForget;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 8,
    children: [
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 130),
        child: Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: 13.0.chrome(weight: 550),
        ),
      ),
      Expanded(
        child: Text(
          value,
          textAlign: TextAlign.end,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: 12.0.chrome(color: ChromeColors.muted),
        ),
      ),
      IconButton(
        visualDensity: VisualDensity.compact,
        tooltip: "Remove the saved value for $name",
        icon: const Icon(Icons.close_rounded, size: 15),
        color: ChromeColors.muted,
        onPressed: onForget,
      ),
    ],
  );
}

class _SettingsNote extends StatelessWidget {
  const _SettingsNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text(text, style: 12.0.chrome(color: StudioColors.problem)),
  );
}

class _SettingsSearch extends StatelessWidget {
  const _SettingsSearch({required this.onChanged});

  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: TextField(
      key: const ValueKey("settings_search"),
      style: 13.0.chrome(),
      cursorColor: StudioColors.accent,
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: StudioColors.field,
        hintText: "Find a setting",
        hintStyle: 13.0.chrome(color: ChromeColors.muted),
        prefixIcon: const Icon(
          Icons.search_rounded,
          size: 16,
          color: ChromeColors.muted,
        ),
        prefixIconConstraints: const BoxConstraints(
          minWidth: 32,
          minHeight: 32,
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 8),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide.none,
        ),
      ),
      onChanged: onChanged,
    ),
  );
}

/// What the controls draw on the slide. It follows the studio by itself, so
/// pointing at a handle does not build the slide again. It tells the studio
/// which slide it lies over, for the controls beside it.
class _SlideHandles extends StatelessWidget {
  const _SlideHandles({required this.studio});

  final StudioController studio;

  @override
  Widget build(BuildContext context) {
    final data = context
        .dependOnInheritedWidgetOfExactType<PresentationData>()!;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted) studio.showsSlide(data);
    });
    return ListenableBuilder(
      listenable: studio,
      builder: (context, _) => KnobHandles(
        controls: studio.handled,
        active: studio.activeControl,
        onActive: studio.pointAt,
      ),
    );
  }
}
