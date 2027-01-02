import "dart:convert";

import "package:crypto/crypto.dart";

/// A Dart file a talk can be made of, cut into what it declares.
class CodeFile {
  /// A file with the [declarations] that [uses] others, or null where that
  /// cannot be told.
  const CodeFile({
    required this.digest,
    required this.uses,
    required this.declarations,
    required this.isPart,
  });

  /// Reads the file with the text [source], which has the [digest] and [uses]
  /// other files.
  factory CodeFile.read(
    String source, {
    required String digest,
    required Set<String>? uses,
  }) {
    final pieces = _Pieces(source).read();
    if (pieces == null) {
      return CodeFile(
        digest: digest,
        uses: uses,
        declarations: [Declaration.unread(source, digest: digest)],
        isPart: _partOf.hasMatch(source),
      );
    }
    final top = [
      for (final piece in pieces)
        if (_directive.hasMatch(piece.outline)) piece.text,
    ].join("\n");
    return CodeFile(
      digest: digest,
      uses: uses,
      declarations: [
        for (final piece in pieces)
          if (!_directive.hasMatch(piece.outline))
            Declaration._of(piece, top: top),
      ],
      isPart: _partOf.hasMatch(source),
    );
  }

  /// Reads what [toJson] wrote.
  factory CodeFile.fromJson(Map<String, Object?> json) => CodeFile(
    digest: json["digest"]! as String,
    uses: (json["uses"] as List?)?.cast<String>().toSet(),
    declarations: [
      for (final declaration in json["declarations"]! as List)
        Declaration.fromJson((declaration as Map).cast<String, Object?>()),
    ],
    isPart: json["isPart"]! as bool,
  );

  static final _partOf = RegExp(r"^part of\b", multiLine: true);
  static final _directive = RegExp(
    r"^(?:@[\w.]+(?:\(\))?\s*)*(?:import|export|part|library)\b(?!\s*=)",
  );

  /// What stands for the text of the file.
  final String digest;

  /// The files it imports, exports or has as parts, or null where that cannot
  /// be told.
  final Set<String>? uses;

  /// What it declares, in order.
  final List<Declaration> declarations;

  /// Whether it is a part of another file.
  final bool isPart;

  /// The file as JSON.
  Map<String, Object?> toJson() => {
    "digest": digest,
    "uses": uses?.toList(),
    "declarations": [
      for (final declaration in declarations) declaration.toJson(),
    ],
    "isPart": isPart,
  };
}

/// A class, function, value or extension at the top of a file.
class Declaration {
  /// A declaration of [names] that holds [words].
  const Declaration({
    required this.digest,
    required this.names,
    required this.words,
    this.type,
  });

  /// A whole file with the text [source], in which nothing can be told apart.
  factory Declaration.unread(String source, {required String digest}) =>
      Declaration(
        digest: digest,
        names: {
          anything,
          for (final found in _type.allMatches(source)) found[1]!,
        },
        words: _wordsIn(source),
      );

  factory Declaration._of(_Piece piece, {required String top}) {
    final type = _type.firstMatch(piece.outline)?[1];
    return Declaration(
      digest: "${md5.convert(utf8.encode("$top\n${piece.text}"))}",
      type: type,
      names: type == null ? _namesOf(piece) : {type},
      words: _wordsIn(piece.text),
    );
  }

  /// Reads what [toJson] wrote.
  factory Declaration.fromJson(Map<String, Object?> json) => Declaration(
    digest: json["digest"]! as String,
    type: json["type"] as String?,
    names: (json["names"]! as List).cast<String>().toSet(),
    words: (json["words"]! as List).cast<String>().toSet(),
  );

  /// A name that may be any: that of a declaration others can use without
  /// naming it.
  static const anything = "*";

  static final _type = RegExp(
    r"\b(?:class|enum|extension\s+type(?:\s+const)?|mixin(?!\s+class\b))\s+(\w+)",
  );
  static final _extension = RegExp(
    r"\bextension\b(?!\s+type\b)(?:\s+(?!on\b)(\w+))?",
  );
  static final _unnamedUse = RegExp(r"\b(?:operator|call)\b");
  static final _word = RegExp(r"\w+");
  static final _generics = RegExp("<[^<>]*>");
  static final _annotation = RegExp(r"@[\w.]+(?:\(\))?");
  static final _named = RegExp(
    r"\b(?!\d)(\w+)\s*(?=\(|=(?!=)|,|;|\{|(?:async|sync)\b|$)",
  );

  static Set<String> _wordsIn(String text) => {
    for (final word in _word.allMatches(text)) word[0]!,
  };

  static Set<String> _namesOf(_Piece piece) {
    if (_extension.firstMatch(piece.outline) case final extension?) {
      if (_unnamedUse.hasMatch(piece.text)) return const {anything};
      final body = piece.text.substring(
        piece.text.indexOf("{") + 1,
        piece.text.lastIndexOf("}"),
      );
      final members = _Pieces(body).read();
      if (members == null) return const {anything};
      return {?extension[1], for (final member in members) ..._namesOf(member)};
    }
    var outline = piece.outline.replaceAll(_annotation, "");
    final end = outline.indexOf("=");
    final isOne = end < 0 || !outline.contains(",");
    if (isOne && end >= 0) outline = outline.substring(0, end + 1);
    while (_generics.hasMatch(outline)) {
      outline = outline.replaceAll(_generics, "");
    }
    final names = {for (final name in _named.allMatches(outline)) name[1]!};
    return names.isEmpty ? _wordsIn(piece.text) : names;
  }

  /// What stands for its text and the imports of its file.
  final String digest;

  /// The type it declares, or null when it is no type.
  final String? type;

  /// What others call it by.
  final Set<String> names;

  /// Every word in it outside comments.
  final Set<String> words;

  /// The declaration as JSON.
  Map<String, Object?> toJson() => {
    "digest": digest,
    "type": ?type,
    "names": names.toList(),
    "words": words.toList(),
  };
}

/// One declaration as written without its comments, and its [outline]: the same
/// without what its brackets and texts hold.
typedef _Piece = ({String text, String outline});

/// Cuts the text of a Dart file, or of the body of an extension, into its
/// declarations.
class _Pieces {
  _Pieces(this._source);

  final String _source;
  int _at = 0;

  /// What was read last, or nothing after a comment.
  String _last = "";

  /// What is open here: the brackets that close it, and the quotes of texts.
  final _open = <String>[];
  final _text = StringBuffer();
  final _outline = StringBuffer();

  static final _comment = RegExp(r"//[^\n]*");
  static final _commentEdge = RegExp(r"/\*|\*/");
  static final _raw = RegExp(
    "r(?:\"\"\"[^]*?\"\"\"|'''[^]*?'''|\"[^\"\\n]*\"|'[^'\\n]*')",
  );
  static final _quote = RegExp("\"\"\"|'''|\"|'");
  static final _inText = RegExp("[^\\\\\$\"'\\n]+|\\\\[^]|\\\$\\{|[^]");

  /// As much as means nothing here, or one sign that may.
  static final _token = RegExp("[^/r\"'()\\[\\]{};]+|[^]");
  static const _closing = {"(": ")", "[": "]", "{": "}"};

  bool get _isInText => _open.isNotEmpty && !")]}".contains(_open.last);

  /// The declarations in order, or null when the text cannot be read for sure.
  List<_Piece>? read() {
    final pieces = <_Piece>[];
    while (_at < _source.length) {
      final goesOn = _isInText ? _readText() : _readCode();
      if (!goesOn) return null;
      if (!_isAtEndOfPiece) continue;
      pieces.add((text: "$_text".trim(), outline: "$_outline".trim()));
      _text.clear();
      _outline.clear();
    }
    return _open.isEmpty && "$_text".trim().isEmpty ? pieces : null;
  }

  bool get _isAtEndOfPiece {
    if (_open.isNotEmpty || _text.isEmpty) return false;
    return _last == ";" || _last == "}" && !"$_outline".contains("=");
  }

  bool _readText() {
    final quote = _open.last;
    if (_source.startsWith(quote, _at)) {
      _open.removeLast();
      _take(quote);
      return true;
    }
    final found = _inText.matchAsPrefix(_source, _at)![0]!;
    if (found == "\n" && quote.length == 1) return false;
    _take(found);
    if (found == r"${") _open.add("}");
    return true;
  }

  bool _readCode() {
    if (_comment.matchAsPrefix(_source, _at) case final found?) {
      _last = "";
      _at = found.end;
      return true;
    }
    if (_source.startsWith("/*", _at)) return _skipComment();
    if (_raw.matchAsPrefix(_source, _at) case final found?) {
      _take(found[0]!);
      return true;
    }
    if (_quote.matchAsPrefix(_source, _at) case final found?) {
      _take(found[0]!);
      _open.add(found[0]!);
      return true;
    }
    final found = _token.matchAsPrefix(_source, _at)![0]!;
    if (_closing[found] case final close?) {
      _take(found);
      _open.add(close);
      return true;
    }
    if (")]}".contains(found)) {
      if (_open.isEmpty || _open.removeLast() != found) return false;
    }
    _take(found);
    return true;
  }

  void _take(String found) {
    _last = found;
    _at += found.length;
    _text.write(found);
    if (_open.isEmpty) _outline.write(found);
  }

  bool _skipComment() {
    var depth = 0;
    do {
      final edge = _commentEdge.allMatches(_source, _at).firstOrNull;
      if (edge == null) return false;
      _at = edge.end;
      depth += edge[0] == "/*" ? 1 : -1;
    } while (depth > 0);
    _last = "";
    _text.write(" ");
    if (_open.isEmpty) _outline.write(" ");
    return true;
  }
}
