/// The files [source], the text of a Dart file, imports, exports or takes in as
/// parts, as they stand there. A directive that takes another file on some
/// platforms gives each of them.
///
/// Only the top of the file is read, where Dart has its directives: a text
/// further down can hold an import that is none of this file. Escapes in a URI
/// are left as they are.
List<String> directiveUris(String source) => _Directives(source).read();

class _Directives {
  _Directives(this._source);

  final String _source;
  int _at = 0;

  static final _blank = RegExp(r"(?:\s|//.*)+");
  static final _script = RegExp("#!.*");
  static final _commentEdge = RegExp(r"/\*|\*/");
  static final _annotation = RegExp(r"@\s*[\w$.]+");
  static final _keyword = RegExp(r"(?:import|export|part|library)(?![\w$])");
  static final _word = RegExp(r"[\w$]+");
  static final _text = RegExp(
    [
      for (final quote in ['"""', "'''", '"', "'"]) ...[
        "r$quote(${quote.length == 1 ? "[^$quote\\n]*" : "[^]*?"})$quote",
        "$quote((?:\\\\[^]|${quote.length == 1 ? "[^\\\\$quote\\n]" : r"[^\\]"})"
            "*?)$quote",
      ],
    ].join("|"),
  );

  List<String> read() {
    final uris = <String>[];
    _take(_script);
    while (true) {
      _skipBlank();
      if (_take(_annotation) != null) {
        _skipBlank();
        if (_source.startsWith("(", _at)) _skipArguments();
        continue;
      }
      final keyword = _take(_keyword);
      if (keyword == null) return uris;
      uris.addAll(_restOf(keyword));
    }
  }

  /// The URIs up to the end of a directive that starts with [keyword].
  List<String> _restOf(String keyword) {
    final uris = <String>[];
    var isName = keyword == "library";
    var isCondition = false;
    while (_at < _source.length) {
      _skipBlank();
      if (_takeText() case final text?) {
        if (!isName && !isCondition) uris.add(text);
        isCondition = false;
      } else if (_take(_word) case final word?) {
        if (keyword == "part" && word == "of") isName = true;
      } else if (_source.startsWith("==", _at)) {
        isCondition = true;
        _at += 2;
      } else if (_at < _source.length && _source[_at++] == ";") {
        return uris;
      }
    }
    return uris;
  }

  void _skipArguments() {
    var depth = 0;
    while (_at < _source.length) {
      _skipBlank();
      if (_takeText() != null || _at == _source.length) continue;
      final character = _source[_at++];
      if ("([{".contains(character)) depth++;
      if (")]}".contains(character) && --depth == 0) return;
    }
  }

  /// The text that starts here, with any that follow it, which Dart joins.
  String? _takeText() {
    StringBuffer? joined;
    while (true) {
      final found = _text.matchAsPrefix(_source, _at);
      if (found == null) return joined?.toString();
      _at = found.end;
      final groups = found.groups([for (var i = 1; i <= 8; i++) i]);
      (joined ??= StringBuffer()).write(groups.nonNulls.single);
      _skipBlank();
    }
  }

  void _skipBlank() {
    while (true) {
      if (_take(_blank) != null) continue;
      if (!_source.startsWith("/*", _at)) return;
      var depth = 0;
      do {
        final edge = _commentEdge.allMatches(_source, _at).firstOrNull;
        if (edge == null) {
          _at = _source.length;
          return;
        }
        _at = edge.end;
        depth += edge[0] == "/*" ? 1 : -1;
      } while (depth > 0);
    }
  }

  String? _take(Pattern pattern) {
    final found = pattern.matchAsPrefix(_source, _at);
    if (found == null) return null;
    _at = found.end;
    return found[0];
  }
}
