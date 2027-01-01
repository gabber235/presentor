part of "studio_controller.dart";

/// What someone types in one field of Studio, from when it is begun until it is
/// kept or dropped.
///
/// It belongs to what the field was about and to the talk as it was when it was
/// begun, whatever is selected or saved since. However the field is left, by a
/// key, a click, a selection, or Studio that closes, it ends here, and only
/// once. A text that does not read does not end: it waits in
/// [StudioTyping.unreadIn] until it is corrected or dropped.
class TypedText {
  TypedText._(
    this._studio,
    this._field,
    this.label,
    this.place,
    this._onKeep,
    this._onEnd,
  ) : _seen = _studio.seen;

  final StudioController _studio;
  final Object _field;

  /// What the field is called.
  final String label;

  /// Where the field is, or null for one that is on screen until it ends, such
  /// as in a dialog.
  final TypedPlace? place;

  final FutureOr<void> Function(String text) _onKeep;
  final VoidCallback? _onEnd;
  final SeenTalk _seen;

  /// What is typed until now.
  String text = "";

  bool _isOver = false;

  /// Whether it was kept or dropped, after which neither does anything.
  bool get isOver => _isOver;

  /// Keeps the text and ends it. One that does not read stays, and throws the
  /// [FormatException] that says why.
  void keep() {
    if (_isOver) return;
    _isOver = true;
    try {
      final saving = _seen.edit(() => _onKeep(text));
      if (saving is Future<void>) _studio._savesTyped(saving);
    } on FormatException catch (error) {
      _isOver = false;
      _studio.unreadIn(_field)[label] = UnreadText(text, error.message);
      rethrow;
    }
    _end();
  }

  /// Gives the text up and ends it.
  void drop() {
    if (_isOver) return;
    _isOver = true;
    _end();
  }

  void _end() {
    _studio
      .._typed.remove(_field)
      .._unread.remove(_field);
    _onEnd?.call();
    _studio._notify();
  }
}

/// Where a field of Studio is.
typedef TypedPlace = ({
  /// What the field is about, such as `Stage "start"`, or null where the name of
  /// the field says it already.
  String? name,

  /// Whether the field can still be shown.
  bool Function() isThere,

  /// Brings back what the field is about.
  VoidCallback show,
});

/// A text of some field that does not read ([TypedText], [KnobEdit.unread]).
typedef UnreadField = ({
  /// What the text was typed for: a [StudioControl], or the field itself.
  Object field,

  /// What the field is called.
  String label,
  UnreadText unread,
});

/// What is being typed in Studio.
extension StudioTyping on StudioController {
  /// What is typed in [field], called [label], begun now unless it was already.
  ///
  /// A field is told apart by what it is about, so the same field of another
  /// stage is another one. [onKeep] gets the text where it is kept, and gives
  /// when it is saved where Studio has to wait for that, and [onEnd] is called
  /// once the text was kept or dropped. [place] is where the field is, if it can
  /// go out of sight.
  TypedText typing(
    Object field, {
    required String label,
    required FutureOr<void> Function(String text) onKeep,
    TypedPlace? place,
    VoidCallback? onEnd,
  }) => _typed.putIfAbsent(
    field,
    () => TypedText._(this, field, label, place, onKeep, onEnd),
  );

  /// What is typed in [field] and not ended yet, or null.
  TypedText? typedIn(Object field) => _typed[field];

  /// The texts of [field] that do not read, for its [KnobEdit.unread].
  Map<String, UnreadText> unreadIn(Object field) =>
      _unread.putIfAbsent(field, () => {});

  /// Every text that does not read.
  List<UnreadField> get unreadTexts => [
    for (final MapEntry(key: field, value: texts) in _unread.entries)
      for (final MapEntry(key: label, value: unread) in texts.entries)
        (field: field, label: label, unread: unread),
  ];

  /// How often it was asked what to do with [unreadTexts] before Studio is
  /// left ([StudioController.settle]), or 0 when there is nothing to ask.
  int get asksAboutText => unreadTexts.isEmpty ? 0 : _asks;

  /// Whether the field of [text] can still be shown.
  bool canShow(UnreadField text) => switch (text.field) {
    final StudioControl control =>
      _talkControls.contains(control) || _slideOf(control) != null,
    final field => _typed[field]?.place?.isThere() ?? true,
  };

  /// The slide that lists [control], the one shown before any other.
  int? _slideOf(StudioControl control) => [
    ?shownSlide,
    for (var slide = 0; slide < deck.slides.length; slide++) slide,
  ].firstWhereOrNull((slide) => controlsOf(slide).contains(control));

  /// Shows what [text] was typed for, where that is still there.
  void showUnread(UnreadField text) {
    if (!canShow(text)) return;
    switch (text.field) {
      case final StudioControl control:
        final at = _slideOf(control);
        if (at != null && at != shownSlide) goToSlide(at);
        select(null);
      case final field:
        _typed[field]?.place?.show();
    }
  }

  /// Gives [text] up.
  void dropUnread(UnreadField text) {
    _unread[text.field]?.remove(text.label);
    _typed[text.field]?.drop();
    _notify();
  }

  void _savesTyped(Future<void> saving) {
    _savingTyped.add(saving);
    unawaited(saving.whenComplete(() => _savingTyped.remove(saving)));
  }

  /// Keeps what is typed, as leaving each field would. What does not read stays
  /// in its field.
  void _keepTyped() {
    for (final typed in [..._typed.values]) {
      try {
        typed.keep();
      } on FormatException {
        continue;
      }
    }
    _keepKnobs();
  }
}
