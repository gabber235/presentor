part of "studio_screen.dart";

final _tight = IconButton.styleFrom(
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
);

/// What two people or two branches edited differently, one at a time: what it is
/// and where, and each version to look at on the slide and to choose.
class _ConflictPanel extends StatefulWidget {
  const _ConflictPanel({
    required this.studio,
    required this.conflict,
    super.key,
  });

  final StudioController studio;
  final StudioConflict conflict;

  @override
  State<_ConflictPanel> createState() => _ConflictPanelState();
}

class _ConflictPanelState extends State<_ConflictPanel> {
  /// How long a choice keeps the next one from being made by the same double
  /// click.
  static final _settles = 400.ms;

  ConflictVersion? _picked;
  Timer? _settling;

  StudioController get _studio => widget.studio;

  @override
  void didUpdateWidget(_ConflictPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conflict != widget.conflict) _picked = null;
  }

  @override
  void dispose() {
    _settling?.cancel();
    final studio = _studio;
    WidgetsBinding.instance.addPostFrameCallback((_) => studio.look(null));
    super.dispose();
  }

  void _choose(VoidCallback choose) {
    choose();
    setState(() {
      _settling = Timer(_settles, () => setState(() => _settling = null));
    });
  }

  void _pick(ConflictVersion version) {
    _picked = version;
    _studio.look(version);
  }

  /// Ends the look once the keys go on to something else, which may change
  /// the talk.
  void _focused(bool focused) {
    if (focused) return;
    _picked = null;
    _studio.look(null);
  }

  /// Shows [version] while the pointer or the focus is on it. Leaving it
  /// changes nothing once another version is shown.
  void _point(ConflictVersion version, {required bool on}) {
    if (_studio.playing) return;
    if (on) return _studio.look(version);
    if (_studio.lookedAt == version) _studio.look(_picked);
  }

  String _introduce(List<ConflictVersion> versions) {
    if (!versions.any(
      (one) => one.origin != VersionOrigin.inUse && one.change != null,
    )) {
      return "Only the current version is available. You can decide later.";
    }
    if (_studio.recording) return "You can compare versions after recording.";
    if (_studio.playing) return "Pause to preview the versions.";
    return "Point to a version or use Tab to preview it.";
  }

  @override
  Widget build(BuildContext context) {
    final conflict = widget.conflict;
    if (_studio.lookedAt == null) _picked = null;
    final all = _studio.conflicts;
    final at = all.indexOf(conflict);
    final versions = _studio.versionsOf(conflict);
    final (:what, :where) = _studio.describe(conflict);
    Widget step(String tip, IconData icon, int to) => IconButton(
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 26, height: 32),
      style: _tight,
      tooltip: tip,
      icon: Icon(icon, size: 18),
      color: ChromeColors.text,
      onPressed: () => _studio.openToChoose(all[to % all.length]),
    );
    return AbsorbPointer(
      key: const ValueKey("studio_conflict"),
      absorbing: _settling != null || _studio.recording,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: _focused,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 32,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      "Choose a version",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: 14.0.chrome(
                        weight: 650,
                        color: StudioColors.problem,
                      ),
                    ),
                  ),
                  if (all.length > 1) ...[
                    Text(
                      "${at + 1} of ${all.length}",
                      style: 12.0.chrome(color: ChromeColors.muted),
                    ),
                    step("Previous choice", Icons.chevron_left_rounded, at - 1),
                    step("Next choice", Icons.chevron_right_rounded, at + 1),
                  ],
                ],
              ),
            ),
            Text(
              _introduce(versions),
              style: 12.0.chrome(color: ChromeColors.muted),
            ),
            const SizedBox(height: 12),
            Text(what, style: 17.0.chrome(weight: 650)),
            const SizedBox(height: 2),
            Text(where, style: 12.0.chrome(color: const Color(0xFFC6BAFF))),
            const SizedBox(height: 10),
            for (final version in versions)
              _VersionCard(
                key: ValueKey((conflict, version.name)),
                studio: _studio,
                version: version,
                versions: versions,
                onPoint: (on) => _point(version, on: on),
                onPick: () => _pick(version),
                onChoose: () => _choose(() => _studio.choose(version)),
              ),
            if (all.length > 1) ...[
              const SizedBox(height: 4),
              Text(
                "${all.length} choices left in this talk",
                style: 12.0.chrome(color: ChromeColors.muted),
              ),
              for (final (origin, words) in [
                (VersionOrigin.inUse, "Keep all current versions"),
                (VersionOrigin.other, "Use the other version when possible"),
              ])
                TextButton(
                  key: ValueKey(("every", origin)),
                  style: TextButton.styleFrom(
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    foregroundColor: ChromeColors.text,
                    disabledForegroundColor: ChromeColors.muted.withValues(
                      alpha: 0.55,
                    ),
                    textStyle: 13.0.chrome(weight: 550),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  onPressed: _studio.canChooseEvery(origin)
                      ? () => _choose(() => _studio.chooseEvery(origin))
                      : null,
                  child: Text(words),
                ),
            ],
            const Divider(height: 28, color: ChromeColors.line),
          ],
        ),
      ),
    );
  }
}

class _VersionCard extends StatelessWidget {
  const _VersionCard({
    required this.studio,
    required this.version,
    required this.versions,
    required this.onPoint,
    required this.onPick,
    required this.onChoose,
    super.key,
  });

  final StudioController studio;
  final ConflictVersion version;
  final List<ConflictVersion> versions;
  final ValueChanged<bool> onPoint;
  final VoidCallback onPick;
  final VoidCallback onChoose;

  bool get _inUse => version.origin == VersionOrigin.inUse;

  List<String> get _titles => switch (version) {
    ConflictVersion(origin: VersionOrigin.inUse) => const [
      "Current version",
      "Current",
    ],
    ConflictVersion(origin: VersionOrigin.before) => const ["Earlier version"],
    ConflictVersion(:final number?) => ["Other version $number"],
    _ => const ["Other version"],
  };

  /// What the version is of where it is one without it: a clip or a note.
  String? get _absent {
    final conflict = version.conflict;
    final isAbsent = conflict.column == null
        ? version.side == null
        : version.isGone;
    return switch (conflict.described) {
      StudioTable.clips when isAbsent => "clip",
      StudioTable.notes when isAbsent => "note",
      _ => null,
    };
  }

  String get _act => switch (_absent) {
    null => _inUse ? "Keep this" : "Use this",
    _ when _inUse => "Leave out",
    final noun => "Remove $noun",
  };

  /// What there is to see of a version other than the one in use.
  String get _seen {
    if (version.change == null) return "No preview";
    final knob = studio.knobOfConflict(version.conflict);
    return knob == null || studio.isRead(knob)
        ? "In preview"
        : "No change here now";
  }

  @override
  Widget build(BuildContext context) {
    final shown = _inUse
        ? !studio.looking
        : studio.looking && studio.lookedAt == version;
    final isUnavailable = version.change == null;
    final sounds =
        version.conflict.table == StudioTable.clips.name &&
        version.change != null &&
        !version.isGone &&
        (version.conflict.column != null || version.side != null);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: onPoint,
        child: Material(
          color: StudioColors.field,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: shown
                ? const BorderSide(color: StudioColors.accent)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            canRequestFocus: false,
            focusColor: Colors.transparent,
            onHover: onPoint,
            onTap: onPick,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  Row(
                    spacing: 6,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _FirstThatFits(
                              _titles,
                              style: 12.0.chrome(
                                weight: 600,
                                color: ChromeColors.muted,
                              ),
                            ),
                            if (!_inUse)
                              Visibility(
                                visible: shown || isUnavailable,
                                maintainSize: true,
                                maintainAnimation: true,
                                maintainState: true,
                                child: Text(
                                  _seen,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: 11.0.chrome(
                                    color: isUnavailable
                                        ? ChromeColors.muted
                                        : StudioColors.accent,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (sounds)
                        IconButton(
                          key: ValueKey(("listen", version.name)),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(
                            width: 32,
                            height: 32,
                          ),
                          style: _tight,
                          tooltip: "Listen to this version",
                          icon: const Icon(Icons.headphones_rounded, size: 17),
                          color: ChromeColors.text,
                          onPressed: () => studio.listenToVersion(version),
                        ),
                      _ChromeButton(
                        key: ValueKey(("choose", version.name)),
                        label: _act,
                        on: true,
                        onPressed: version.change == null ? null : onChoose,
                      ),
                    ],
                  ),
                  _VersionValue(
                    studio: studio,
                    version: version,
                    versions: versions,
                  ),
                  if (version.ends case final ends when ends.isNotEmpty)
                    Text(
                      "This also clears the choice"
                      "${ends.length == 1 ? "" : "s"} for "
                      "${_listed([for (final one in ends) studio.describe(one).what])}.",
                      style: 12.0.chrome(color: StudioColors.problem),
                    ),
                  if (version.problem case final problem?)
                    Text(
                      "This version is unavailable. $problem",
                      style: 12.0.chrome(color: StudioColors.problem),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The first of [texts] there is room for on one line, or the last.
class _FirstThatFits extends StatelessWidget {
  const _FirstThatFits(this.texts, {required this.style});

  final List<String> texts;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Text(
      texts.firstWhere(
        (text) => !_isCut(context, text, style, box.maxWidth, lines: 1),
        orElse: () => texts.last,
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    ),
  );
}

/// Whether [text] needs more than [lines] of [width].
bool _isCut(
  BuildContext context,
  String text,
  TextStyle style,
  double width, {
  required int lines,
}) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: lines,
  )..layout(maxWidth: width);
  final cut = painter.didExceedMaxLines;
  painter.dispose();
  return cut;
}

String _listed(List<String> names) => names.length < 2
    ? names.join()
    : "${names.take(names.length - 1).join(", ")} and ${names.last}";

/// The [child] of the inspector, which scrolls, and under it how many versions
/// of the choice in [panel] are still below what is in view.
class _VersionsBelow extends StatefulWidget {
  const _VersionsBelow({required this.panel, required this.child});

  final GlobalKey panel;
  final Widget child;

  @override
  State<_VersionsBelow> createState() => _VersionsBelowState();
}

class _VersionsBelowState extends State<_VersionsBelow> {
  /// How much of a card has to be in view to see that it is there: its title.
  static const _head = 24.0;

  final _view = GlobalKey();
  final _scroll = ScrollController();
  final _below = ValueNotifier(0);

  @override
  void initState() {
    super.initState();
    _countSoon();
  }

  @override
  void didUpdateWidget(_VersionsBelow oldWidget) {
    super.didUpdateWidget(oldWidget);
    _countSoon();
  }

  @override
  void dispose() {
    _scroll.dispose();
    _below.dispose();
    super.dispose();
  }

  void _countSoon() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _below.value = _hidden.length;
  });

  /// The cards whose title is below what is in view, the nearest first.
  List<RenderBox> get _hidden {
    final view = _view.currentContext!.findRenderObject()! as RenderBox;
    final cards = <RenderBox>[];
    void find(Element element) {
      if (element.widget is! _VersionCard) {
        return element.visitChildElements(find);
      }
      final card = element.renderObject! as RenderBox;
      final head = card.localToGlobal(const Offset(0, _head), ancestor: view);
      if (head.dy > view.size.height) cards.add(card);
    }

    widget.panel.currentContext?.visitChildElements(find);
    return cards;
  }

  void _goOn() {
    final next = _hidden.firstOrNull;
    if (next == null) return;
    final view = RenderAbstractViewport.of(next);
    final to = min(
      view.getOffsetToReveal(next, 1).offset,
      view.getOffsetToReveal(next, 0).offset,
    );
    unawaited(
      _scroll.animateTo(
        min(to, _scroll.position.maxScrollExtent),
        duration: 180.ms,
        curve: Curves.easeOut,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => NotificationListener<Notification>(
    onNotification: (notification) {
      if (notification is ScrollUpdateNotification ||
          notification is ScrollMetricsNotification) {
        _countSoon();
      }
      return false;
    },
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            key: _view,
            controller: _scroll,
            child: widget.child,
          ),
        ),
        ValueListenableBuilder(
          valueListenable: _below,
          builder: (context, below, _) => below == 0
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Material(
                    key: const ValueKey("versions_below"),
                    color: StudioColors.field,
                    borderRadius: BorderRadius.circular(8),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      canRequestFocus: false,
                      onTap: _goOn,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          spacing: 4,
                          children: [
                            Text(
                              below == 1
                                  ? "1 more version below"
                                  : "$below more versions below",
                              style: 12.0.chrome(weight: 600),
                            ),
                            const Icon(
                              Icons.arrow_downward_rounded,
                              size: 14,
                              color: ChromeColors.text,
                            ),
                          ],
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
