import "package:flutter/foundation.dart";

/// What a piece of source code is, which decides its color.
enum CodeTokenKind {
  /// A reserved word of the language, such as `final` or `return`.
  keyword,

  /// A type name, such as `String`.
  type,

  /// The name of a function that is called.
  function,

  /// A quoted string.
  string,

  /// A number.
  number,

  /// A comment.
  comment,

  /// Anything else, such as names and punctuation.
  plain,
}

/// A piece of source code of one [kind].
@immutable
class CodeToken {
  /// Creates a token of [text] of [kind].
  const CodeToken(this.kind, this.text);

  /// What the token is, which decides its color.
  final CodeTokenKind kind;

  /// The source text of the token.
  final String text;

  @override
  bool operator ==(Object other) =>
      other is CodeToken && other.kind == kind && other.text == text;

  @override
  int get hashCode => Object.hash(kind, text);

  @override
  String toString() => "${kind.name}($text)";
}

/// The syntax of a programming language, as far as coloring it needs.
///
/// Recognises comments, strings, numbers and [keywords]. Identifiers that
/// start with a capital are types, and identifiers followed by `(` are
/// function calls. This is a highlighter for slides, not a parser: it is
/// right for ordinary code and stays readable for anything else.
@immutable
class CodeLanguage {
  /// Creates a language with [keywords] and its comment and string rules.
  const CodeLanguage({
    this.keywords = const {},
    this.lineComment,
    this.blockComment,
    this.tripleQuotes = false,
  });

  /// The words colored as keywords.
  final Set<String> keywords;

  /// What starts a comment to the end of the line, such as `//`.
  final String? lineComment;

  /// What starts and ends a comment that may span lines, such as `/*` and
  /// `*/`.
  final (String start, String end)? blockComment;

  /// Whether strings may be quoted with three quotes and span lines.
  final bool tripleQuotes;

  /// Code without coloring.
  static const plain = CodeLanguage();

  /// The syntax of Dart.
  static const dart = CodeLanguage(
    lineComment: "//",
    blockComment: ("/*", "*/"),
    tripleQuotes: true,
    keywords: {
      "abstract",
      "as",
      "assert",
      "async",
      "await",
      "base",
      "break",
      "case",
      "catch",
      "class",
      "const",
      "continue",
      "default",
      "do",
      "dynamic",
      "else",
      "enum",
      "export",
      "extends",
      "extension",
      "external",
      "factory",
      "false",
      "final",
      "finally",
      "for",
      "get",
      "if",
      "implements",
      "import",
      "in",
      "interface",
      "is",
      "late",
      "library",
      "mixin",
      "new",
      "null",
      "on",
      "operator",
      "part",
      "required",
      "rethrow",
      "return",
      "sealed",
      "set",
      "static",
      "super",
      "switch",
      "sync",
      "this",
      "throw",
      "true",
      "try",
      "typedef",
      "var",
      "void",
      "when",
      "while",
      "with",
      "yield",
      "int",
      "double",
      "bool",
      "num",
    },
  );

  /// The syntax of Python.
  static const python = CodeLanguage(
    lineComment: "#",
    tripleQuotes: true,
    keywords: {
      "and",
      "as",
      "assert",
      "async",
      "await",
      "break",
      "class",
      "continue",
      "def",
      "del",
      "elif",
      "else",
      "except",
      "False",
      "finally",
      "for",
      "from",
      "global",
      "if",
      "import",
      "in",
      "is",
      "lambda",
      "None",
      "nonlocal",
      "not",
      "or",
      "pass",
      "raise",
      "return",
      "True",
      "try",
      "while",
      "with",
      "yield",
      "print",
      "self",
    },
  );

  /// The syntax of JavaScript.
  static const javascript = CodeLanguage(
    lineComment: "//",
    blockComment: ("/*", "*/"),
    keywords: {
      "async",
      "await",
      "break",
      "case",
      "catch",
      "class",
      "const",
      "continue",
      "default",
      "delete",
      "do",
      "else",
      "export",
      "extends",
      "false",
      "finally",
      "for",
      "function",
      "if",
      "import",
      "in",
      "instanceof",
      "let",
      "new",
      "null",
      "of",
      "return",
      "static",
      "super",
      "switch",
      "this",
      "throw",
      "true",
      "try",
      "typeof",
      "undefined",
      "var",
      "void",
      "while",
      "yield",
    },
  );

  /// Splits [source] into tokens, which joined give [source] back.
  List<CodeToken> tokenize(String source) {
    final tokens = <CodeToken>[];
    var plain = StringBuffer();
    void add(CodeTokenKind kind, String text) {
      if (plain.isNotEmpty) {
        tokens.add(CodeToken(CodeTokenKind.plain, "$plain"));
        plain = StringBuffer();
      }
      tokens.add(CodeToken(kind, text));
    }

    var index = 0;
    while (index < source.length) {
      final end = _tokenEnd(source, index);
      if (end == null) {
        plain.write(source[index]);
        index++;
        continue;
      }
      add(end.kind, source.substring(index, end.index));
      index = end.index;
    }
    if (plain.isNotEmpty) tokens.add(CodeToken(CodeTokenKind.plain, "$plain"));
    return tokens;
  }

  /// [source] split into lines of tokens, with tokens that span lines,
  /// such as block comments, split at each line break.
  List<List<CodeToken>> highlight(String source) {
    final lines = <List<CodeToken>>[[]];
    for (final token in tokenize(source)) {
      final parts = token.text.split("\n");
      for (final (index, part) in parts.indexed) {
        if (index > 0) lines.add([]);
        if (part.isNotEmpty) lines.last.add(CodeToken(token.kind, part));
      }
    }
    return lines;
  }

  /// Where the token starting at [start] ends, or `null` for a character
  /// that is plain text.
  ({CodeTokenKind kind, int index})? _tokenEnd(String source, int start) {
    final rest = source.substring(start);
    if (lineComment case final marker? when rest.startsWith(marker)) {
      return (kind: CodeTokenKind.comment, index: _lineEnd(source, start));
    }
    if (blockComment case (
      final open,
      final close,
    ) when rest.startsWith(open)) {
      final end = source.indexOf(close, start + open.length);
      return (
        kind: CodeTokenKind.comment,
        index: end == -1 ? source.length : end + close.length,
      );
    }
    if (_string(source, start) case final end?) {
      return (kind: CodeTokenKind.string, index: end);
    }
    if (_number.matchAsPrefix(source, start) case final match?) {
      return (kind: CodeTokenKind.number, index: match.end);
    }
    if (_identifier.matchAsPrefix(source, start) case final match?) {
      final word = match[0]!;
      final kind = switch (word) {
        _ when keywords.contains(word) => CodeTokenKind.keyword,
        _ when _callFollows.matchAsPrefix(source, match.end) != null =>
          CodeTokenKind.function,
        _ when word.startsWith(RegExp("[A-Z]")) => CodeTokenKind.type,
        _ => CodeTokenKind.plain,
      };
      return (kind: kind, index: match.end);
    }
    return null;
  }

  /// The end of a string starting at [start], or `null` when no string
  /// starts there. A string without its closing quote ends with its line.
  int? _string(String source, int start) {
    final quote = source[start];
    if (quote != '"' && quote != "'" && quote != "`") return null;
    final triple = quote * 3;
    if (tripleQuotes && source.startsWith(triple, start)) {
      final end = source.indexOf(triple, start + 3);
      return end == -1 ? source.length : end + 3;
    }
    for (var index = start + 1; index < source.length; index++) {
      final character = source[index];
      if (character == r"\") {
        index++;
      } else if (character == quote) {
        return index + 1;
      } else if (character == "\n" && quote != "`") {
        return index;
      }
    }
    return source.length;
  }

  int _lineEnd(String source, int start) {
    final end = source.indexOf("\n", start);
    return end == -1 ? source.length : end;
  }
}

final _number = RegExp(r"0[xX][\da-fA-F]+|\d[\d_]*(\.\d+)?([eE][+-]?\d+)?");
final _identifier = RegExp(r"[A-Za-z_$][\w$]*");
final _callFollows = RegExp(r"\s*(<[^<>()]*>)?\s*\(");
