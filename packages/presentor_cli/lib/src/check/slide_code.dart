import "package:presentor_cli/src/check/code_file.dart";

/// Which code of a talk each of its slides can be made of.
///
/// A slide can be made of everything its class names, and what that names in
/// turn, of the code that builds the slides, such as the deck with its theme,
/// and of every slide that names it, since that may build it in another way.
/// What cannot be told belongs to every slide.
class SlideCode {
  /// The code in [files], by name, of a talk whose slides have the classes
  /// [slides].
  SlideCode(this.files, Iterable<String> slides) {
    for (final MapEntry(key: name, value: file) in files.entries) {
      for (final declaration in file.declarations) {
        final part = _Part(name, declaration);
        _parts.add(part);
        for (final called in declaration.names) {
          (_byName[called] ??= []).add(part);
        }
      }
    }
    for (final slide in slides) {
      final found = [
        for (final part in _byName[slide] ?? const <_Part>[])
          if (part.declaration.type == slide) part,
      ];
      if (found.length == 1) _slides[slide] = found.single;
    }
  }

  /// Every file by its name.
  final Map<String, CodeFile> files;

  final _parts = <_Part>[];
  final _byName = <String, List<_Part>>{};
  final _slides = <String, _Part>{};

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
  Set<String> _reachedFrom(String name) => _reached[name] ??= () {
    final found = <String>{};
    final open = [name];
    while (open.isNotEmpty) {
      final next = open.removeLast();
      if (found.add(next)) open.addAll(_uses[next]!);
    }
    return found;
  }();

  final _named = <_Part, Set<_Part>>{};

  /// What [part] can name.
  Set<_Part> _namedBy(_Part part) => _named[part] ??= () {
    final reached = _reachedFrom(part.file);
    return {
      for (final word in {...part.declaration.words, Declaration.anything})
        for (final other in _byName[word] ?? const <_Part>[])
          if (other != part && reached.contains(other.file)) other,
    };
  }();

  /// [parts] and all they can name, and what that can name in turn, without
  /// [aside].
  Set<_Part> _madeOf(Iterable<_Part> parts, {Set<_Part> aside = const {}}) {
    final found = <_Part>{};
    final open = [...parts];
    while (open.isNotEmpty) {
      final next = open.removeLast();
      if (aside.contains(next) || !found.add(next)) continue;
      open.addAll(_namedBy(next));
    }
    return found;
  }

  /// What can name [parts], directly or through others, themselves included.
  Set<_Part> _above(Iterable<_Part> parts) {
    final found = <_Part>{};
    final open = [...parts];
    while (open.isNotEmpty) {
      final next = open.removeLast();
      if (found.add(next)) open.addAll(_users[next] ?? const []);
    }
    return found;
  }

  late final Map<_Part, Set<_Part>> _users = () {
    final users = <_Part, Set<_Part>>{};
    for (final part in _parts) {
      for (final used in _namedBy(part)) {
        (users[used] ??= {}).add(part);
      }
    }
    return users;
  }();

  /// What every slide can be made of.
  late final Set<_Part> _everywhere = () {
    final slides = _slides.values.toSet();
    return {
      for (final part in _parts)
        if (files[part.file]!.uses == null) part,
      ..._madeOf(_above(slides).difference(slides), aside: slides),
    };
  }();

  /// What stands for each declaration the slide of the class [slide] can be
  /// made of, or null when that cannot be told.
  List<String>? of(String slide) {
    final own = _slides[slide];
    if (own == null) return null;
    final builders = _above([own]).intersection(_slides.values.toSet());
    return [
      for (final part in {..._madeOf(builders), ..._everywhere})
        "${part.file} ${part.declaration.digest}",
    ]..sort();
  }
}

/// A declaration in a file of the talk.
class _Part {
  const _Part(this.file, this.declaration);

  final String file;
  final Declaration declaration;
}
