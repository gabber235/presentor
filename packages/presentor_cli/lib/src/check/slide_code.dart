/// A Dart file a talk can be made of.
class CodeFile {
  /// A file that [uses] others, or null where that cannot be told, and that
  /// declares [names] for them.
  const CodeFile({
    required this.digest,
    required this.uses,
    required this.types,
    required this.names,
    required this.words,
    required this.isPart,
  });

  /// Reads the file with the text [source], which has the [digest] and [uses]
  /// other files.
  factory CodeFile.read(
    String source, {
    required String digest,
    required Set<String>? uses,
  }) {
    final types = <String>{};
    final names = <String>{};
    for (final line in source.split("\n")) {
      if (line.isEmpty || !_declares.hasMatch(line)) continue;
      if (_type.firstMatch(line) case final match?) {
        types.add(match[1]!);
        continue;
      }
      if (_extension.firstMatch(line) case final match?) {
        final name = match[1]!;
        if (name != "on" && !name.startsWith("_")) names.add(anything);
        continue;
      }
      names.addAll(_named(line));
    }
    return CodeFile(
      digest: digest,
      uses: uses,
      types: types,
      names: names,
      words: {
        for (final word in _word.allMatches(source.replaceAll(_comment, "")))
          word[0]!,
      },
      isPart: _partOf.hasMatch(source),
    );
  }

  /// Reads what [toJson] wrote.
  factory CodeFile.fromJson(Map<String, Object?> json) {
    Set<String> read(String key) => (json[key]! as List).cast<String>().toSet();
    return CodeFile(
      digest: json["digest"]! as String,
      uses: json["uses"] == null ? null : read("uses"),
      types: read("types"),
      names: read("names"),
      words: read("words"),
      isPart: json["isPart"]! as bool,
    );
  }

  static final _declares = RegExp(r"^(?!import\b|export\b|part\b|library\b)\w");
  static final _type = RegExp(
    "^(?:(?:abstract|base|final|sealed|interface|mixin) )*"
    r"(?:class|enum|mixin|typedef|extension type(?: const)?) (\w+)",
  );
  static final _extension = RegExp(r"^extension (\w+)");
  static final _word = RegExp(r"\w+");
  static final _comment = RegExp("//.*");
  static final _partOf = RegExp(r"^part of\b", multiLine: true);
  static final _end = RegExp("[=;({]");
  static final _generics = RegExp(r"<[^>]*>\s*$");

  /// The name a line that starts a declaration gives, or every word of it where
  /// the line ends before that.
  static Iterable<String> _named(String line) {
    final end = line.indexOf(_end);
    if (end < 0) return [for (final word in _word.allMatches(line)) word[0]!];
    final before = line
        .substring(0, end)
        .trimRight()
        .replaceFirst(_generics, "");
    final words = _word.allMatches(before);
    return words.isEmpty ? const [] : [words.last[0]!];
  }

  /// A name that may be any: that of a file with an extension others can use,
  /// whose members they call without naming it.
  static const anything = "*";

  /// What stands for the text of the file.
  final String digest;

  /// The files it imports, exports or has as parts, or null where that cannot
  /// be told.
  final Set<String>? uses;

  /// The classes and other types it declares.
  final Set<String> types;

  /// The functions, values and extensions it declares.
  final Set<String> names;

  /// Every word in it outside comments.
  final Set<String> words;

  /// Whether it is a part of another file.
  final bool isPart;

  /// The file as JSON.
  Map<String, Object?> toJson() => {
    "digest": digest,
    "uses": uses?.toList(),
    "types": types.toList(),
    "names": names.toList(),
    "words": words.toList(),
    "isPart": isPart,
  };
}

/// Which files of a talk each of its slides can be made of.
///
/// A slide can be made of every file its own file reaches, of every file that
/// reaches it, since that may build it in another way, and of everything else
/// those use, such as the theme of the deck. What cannot be told belongs to
/// every slide.
class SlideCode {
  /// The code of a talk whose slides have the classes [slides].
  SlideCode(this.files, Iterable<String> slides) : _slides = slides.toSet();

  /// Every file by its name.
  final Map<String, CodeFile> files;

  final Set<String> _slides;

  late final Map<String, Set<String>> _uses = () {
    final uses = {
      for (final file in files.entries)
        file.key: {
          for (final name in file.value.uses ?? const <String>{})
            if (files.containsKey(name)) name,
        },
    };
    for (final MapEntry(key: name, value: used) in {...uses}.entries) {
      for (final other in used) {
        if (files[other]!.isPart) uses[other]!.add(name);
      }
    }
    return uses;
  }();

  final _reached = <String, Set<String>>{};

  /// Every file [name] reaches, itself included.
  Set<String> reachedFrom(String name) => _reached[name] ??= () {
    final found = <String>{};
    final open = [name];
    while (open.isNotEmpty) {
      final next = open.removeLast();
      if (found.add(next)) open.addAll(_uses[next]!);
    }
    return found;
  }();

  /// The one file that declares the class [slide], or null when none or several
  /// do.
  String? fileOf(String slide) {
    final found = [
      for (final file in files.entries)
        if (file.value.types.contains(slide)) file.key,
    ];
    return found.length == 1 ? found.single : null;
  }

  late final Set<String> _slideFiles = {
    for (final slide in _slides) ?fileOf(slide),
  };

  /// The files that can build a slide: those that reach one and hold none.
  late final Set<String> _builders = {
    for (final name in files.keys)
      if (!_slideFiles.contains(name) &&
          reachedFrom(name).any(_slideFiles.contains))
        name,
  };

  /// The files every slide can be made of.
  late final Set<String> _everywhere = {
    for (final file in files.entries)
      if (file.value.uses == null) file.key,
    for (final builder in _builders) ...[
      builder,
      for (final used in _uses[builder]!)
        if (!_builders.contains(used) && !_slideFiles.contains(used))
          ...reachedFrom(used),
      for (final slide in _slideFiles)
        if (_lends(files[slide]!, files[builder]!)) ...reachedFrom(slide),
    ],
  };

  /// Whether [builder] can take more from [slide] than its slides.
  bool _lends(CodeFile slide, CodeFile builder) =>
      slide.names.contains(CodeFile.anything) ||
      slide.names.any(builder.words.contains) ||
      slide.types.difference(_slides).any(builder.words.contains);

  /// The files the slide of the class [slide] can be made of, or null when that
  /// cannot be told.
  Set<String>? of(String slide) {
    final own = fileOf(slide);
    if (own == null) return null;
    return {
      ...reachedFrom(own),
      ..._everywhere,
      for (final name in files.keys)
        if (reachedFrom(name).contains(own)) name,
    };
  }
}
