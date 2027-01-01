/// The files [source], the text of a Dart file, imports, exports or takes in as
/// parts. A directive that takes another file on some platforms gives each of
/// them.
///
/// Only the top of the file is read, where Dart has its directives: a text
/// further down can hold an import that is none of this file. Null when the top
/// cannot be read to its end, so nobody takes that for a file without imports.
List<String>? directiveUris(String source) {
  try {
    return _Directives(source).read();
  } on _Unclear {
    return null;
  }
}

typedef _Text = ({String written, bool isRaw});

class _Directives {
  _Directives(this._source);

  final String _source;
  int _at = 0;

  static final _blank = RegExp(r"(?:\s|//.*)+");
  static final _script = RegExp("#!.*");
  static final _commentEdge = RegExp(r"/\*|\*/");
  static final _keyword = RegExp(r"(?:import|export|part|library)(?![\w$])");
  static final _word = RegExp(r"[\w$]+");
  static final _declaration = RegExp(r"[\w$(]");
  static final _inDirective = RegExp("[,.()]");
  static final _quote = RegExp("[\"']");
  static final _text = RegExp(
    [
      for (final quote in ['"""', "'''", '"', "'"]) ...[
        "r$quote(${quote.length == 1 ? "[^$quote\\n]*" : "[^]*?"})$quote",
        "$quote((?:\\\\[^]|${quote.length == 1 ? "[^\\\\$quote\\n]" : r"[^\\]"})"
            "*?)$quote",
      ],
    ].join("|"),
  );
  static final _ofSeveralLines = RegExp("r?(?:\"\"\"|''')");
  static final _firstBlankLine = RegExp(r"^[ \t\r]*\n");
  static final _special = RegExp(
    r"\\(?:x([0-9a-fA-F]{2})|u\{([0-9a-fA-F]{1,6})\}|u([0-9a-fA-F]{4})|([^]))"
    r"|\$\{?",
  );
  static const _controls = {
    "n": "\n",
    "r": "\r",
    "f": "\f",
    "b": "\b",
    "t": "\t",
    "v": "\v",
  };
  static const _closing = {"(": ")", "[": "]", "{": "}", "<": ">"};

  List<String> read() {
    final uris = <String>[];
    _take(_script);
    while (true) {
      _skipBlank();
      if (_take("@") != null) {
        _skipAnnotation();
        continue;
      }
      final keyword = _take(_keyword);
      if (keyword != null) {
        uris.addAll(_restOf(keyword));
        continue;
      }
      if (_isAtEnd || _source.startsWith(_declaration, _at)) return uris;
      throw const _Unclear();
    }
  }

  /// The URIs up to the end of a directive that starts with [keyword].
  List<String> _restOf(String keyword) {
    final uris = <String>[];
    var isName = keyword == "library";
    while (true) {
      _skipBlank();
      if (_takeTexts() case final texts?) {
        if (!isName) uris.add(texts.map(_valueOf).join());
      } else if (_take(_word) case final word?) {
        if (keyword == "part" && word == "of") isName = true;
      } else if (_take("==") != null) {
        _skipBlank();
        if (_takeTexts() == null) throw const _Unclear();
      } else if (_take(";") != null) {
        if (!isName && uris.isEmpty) throw const _Unclear();
        return uris;
      } else if (_take(_inDirective) == null) {
        throw const _Unclear();
      }
    }
  }

  /// Skips an annotation from after its `@`: a name of one or more parts, with
  /// the types and the arguments it is given.
  void _skipAnnotation() {
    _skipWord();
    while (true) {
      _skipBlank();
      if (_take(".") != null) {
        _skipWord();
      } else if (_source.startsWith("<", _at)) {
        _skipGroup();
      } else {
        if (_source.startsWith("(", _at)) _skipGroup();
        return;
      }
    }
  }

  void _skipWord() {
    _skipBlank();
    if (_take(_word) == null) throw const _Unclear();
  }

  /// Skips from the bracket that stands here to the one that closes it. An angle
  /// bracket counts only right between types, since it also compares.
  void _skipGroup() {
    final open = <String>[];
    do {
      _skipBlank();
      if (_takeTexts() != null) continue;
      if (_isAtEnd) throw const _Unclear();
      final character = _source[_at++];
      final isBetweenTypes = open.isEmpty || open.last == ">";
      if ("<>".contains(character) && !isBetweenTypes) continue;
      if (_closing[character] case final close?) {
        open.add(close);
      } else if (")]}>".contains(character)) {
        if (open.removeLast() != character) throw const _Unclear();
      }
    } while (open.isNotEmpty);
  }

  /// The texts that start here, which Dart joins when one follows another.
  List<_Text>? _takeTexts() {
    final texts = <_Text>[];
    while (true) {
      final found = _text.matchAsPrefix(_source, _at);
      if (found == null) break;
      final isRaw = _source.startsWith("r", _at);
      var written = found
          .groups([for (var i = 1; i <= 8; i++) i])
          .nonNulls
          .single;
      if (_source.startsWith(_ofSeveralLines, _at)) {
        written = written.replaceFirst(_firstBlankLine, "");
      }
      final hasCode = _special.allMatches(written).any((m) => m[0] == r"${");
      if (!isRaw && hasCode) throw const _Unclear();
      texts.add((written: written, isRaw: isRaw));
      _at = found.end;
      _skipBlank();
    }
    if (_source.startsWith(_quote, _at)) throw const _Unclear();
    return texts.isEmpty ? null : texts;
  }

  /// What [text] stands for, with its escapes read.
  static String _valueOf(_Text text) {
    if (text.isRaw) return text.written;
    return text.written.replaceAllMapped(_special, (found) {
      if (found[4] case final character? when !"xu".contains(character)) {
        return _controls[character] ?? character;
      }
      final digits = found[1] ?? found[2] ?? found[3];
      final code = digits == null ? null : int.parse(digits, radix: 16);
      if (code == null || code > 0x10ffff) throw const _Unclear();
      return String.fromCharCode(code);
    });
  }

  void _skipBlank() {
    while (true) {
      if (_take(_blank) != null) continue;
      if (!_source.startsWith("/*", _at)) return;
      var depth = 0;
      do {
        final edge = _commentEdge.allMatches(_source, _at).firstOrNull;
        if (edge == null) throw const _Unclear();
        _at = edge.end;
        depth += edge[0] == "/*" ? 1 : -1;
      } while (depth > 0);
    }
  }

  bool get _isAtEnd => _at == _source.length;

  String? _take(Pattern pattern) {
    final found = pattern.matchAsPrefix(_source, _at);
    if (found == null) return null;
    _at = found.end;
    return found[0];
  }
}

/// The top of a file holds something [_Directives] does not know.
class _Unclear implements Exception {
  const _Unclear();
}
