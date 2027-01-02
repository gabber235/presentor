import "dart:io";

import "package:analyzer/dart/analysis/utilities.dart";
import "package:analyzer/dart/ast/ast.dart" hide Declaration;
import "package:presentor_cli/presentor_cli.dart";
import "package:test/test.dart";

void main() {
  group("a file is cut into what it declares", () {
    Map<String, Set<String>> cut(String source) => {
      for (final declaration in _read(source).declarations)
        declaration.names.join(" "): declaration.words,
    };

    test("by its classes, functions, values and types", () {
      final found = cut('''
import "other.dart";

/// A queue, as in {this} picture.
@immutable
class Queue<T extends List<int>> extends Actor with Moves {
  final gap = 2;
  void run() { start(); }
}
mixin class Moves {}
mixin Waits on Actor { int get late => 1; }
enum Side { left, right }
extension type const Mbps(int value) implements int {}
typedef Tick = void Function(int);
final List<int> Function(int)? maker = null;
const speed = 2.0, gap = 3;
late final Map<String, List<int>> table = {
  "a": [1],
};
Iterable<Script> enter(Ref ref) sync* {
  yield fade();
}
int get count => 3;
set count(int value) {}
external void outside();
''');

      expect(found.keys, [
        "Queue",
        "Moves",
        "Waits",
        "Side",
        "Mbps",
        "Tick",
        "Function maker",
        "speed gap",
        "table",
        "enter",
        "count",
        "outside",
      ], reason: "Every declaration is called by the names others use");
      expect(
        found["enter"],
        containsAll(["yield", "fade"]),
        reason: "It holds the words of its body",
      );
      expect(
        found["Queue"],
        isNot(contains("picture")),
        reason: "A comment names nothing",
      );
    });

    test("whatever its texts and comments hold", () {
      final found = cut(r"""
const poem = '''
class NotOne {}
final neither = "}";
''';
/* class Gone { /* inside */ } */
final shown = "a ${[for (final c in all) "$c}"].join('{')} b";
const raw = r'\';
const plain = "it's }";
final after = 1;
""");

      expect(found.keys, [
        "poem",
        "shown",
        "raw",
        "plain",
        "after",
      ], reason: "Brackets and words in a text or a comment cut nothing");
    });

    test("and an extension is called by its members", () {
      final found = cut("""
extension Shifts on Offset {
  Offset get up => this;
  Offset lift(double by) { return this; }
  static const most = 3;
}
extension on List<int> { int get total => 0; }
extension Adds on Side { Side operator +(Side other) => this; }
""");

      expect(
        found.keys.first.split(" "),
        containsAll(["Shifts", "up", "lift", "most"]),
        reason: "Others use a member without naming the extension",
      );
      expect(
        found.keys.elementAt(1).split(" "),
        contains("total"),
        reason: "One without a name has members too",
      );
      expect(
        found.keys.last,
        Declaration.anything,
        reason: "An operator is used without a name, so it may be anywhere",
      );
    });

    test("or stays whole when it cannot be read", () {
      for (final source in [
        "class Open {",
        'const text = "no end;\nfinal b = 2;',
        "class Done {} }",
        "final a = 1; what is this",
        "/* no end",
      ]) {
        final [only] = _read(source).declarations;
        expect(
          only.names,
          contains(Declaration.anything),
          reason: "Anything can come from: $source",
        );
      }
    });

    test("and every import belongs to all of it", () {
      List<String> digests(String top) => [
        for (final declaration in _read(
          "$top\nfinal a = 1;\nfinal b = 2;",
        ).declarations)
          declaration.digest,
      ];

      final before = digests('import "a.dart";');
      final after = digests('import "b.dart";');
      expect(
        [before.first == after.first, before.last == after.last],
        [false, false],
        reason: "A name can come from another file now",
      );
    });

    test("as Dart itself reads every file of this repository", () {
      final wrong = <String>[];
      var read = 0;
      for (final folder in ["lib", "packages", "examples", "test"]) {
        final files = Directory("../../$folder").listSync(recursive: true);
        for (final file in files.whereType<File>()) {
          final path = file.path;
          if (!path.endsWith(".dart") || path.contains("/build/")) continue;
          final source = file.readAsStringSync();
          final ours = _read(source).declarations;
          final theirs = _asDartReads(source);
          if (ours.length == 1 && ours.single.isAnything) continue;
          read++;
          if (ours.length != theirs.length) {
            wrong.add("$path: ${ours.length} and not ${theirs.length}");
            continue;
          }
          for (final (index, names) in theirs.indexed) {
            if (ours[index].isAnything) continue;
            final missing = names.difference(ours[index].names);
            if (missing.isNotEmpty) wrong.add("$path: $missing");
          }
        }
      }
      expect(read, greaterThan(500), reason: "It should find the files");
      expect(
        wrong,
        isEmpty,
        reason: "A name that is missed hides what a change does",
      );
    });

    test("and reads the same from JSON", () {
      final file = _read("class A {}\nfinal b = A();", uses: {"t/c.dart"});
      expect(
        CodeFile.fromJson(file.toJson()).toJson(),
        file.toJson(),
        reason: "The side that knows the slides reads it from a file",
      );
    });
  });

  group("a slide is made of", () {
    test("its own class and what that names, not of its neighbours", () {
      final talk = _Talk({
        "deck.dart": (
          {"slides.dart"},
          "final deck = Deck([First(), Second()], look: look);\n"
              "final look = 1;",
        ),
        "slides.dart": (
          {"helpers.dart"},
          "class First extends Slide { final a = rise; }\n"
              "class Second extends Slide { final a = fall; }\n"
              "const _pause = 2;",
        ),
        "helpers.dart": (
          const {},
          "final rise = slow;\nfinal fall = slow;\nfinal slow = 1;",
        ),
      });

      expect(
        talk.changedBy("slides.dart", "final a = rise;", "final a = -rise;"),
        {"First"},
        reason: "The body of a slide is its own",
      );
      expect(talk.changedBy("helpers.dart", "rise = slow", "rise = 2 * slow"), {
        "First",
      }, reason: "Only one slide names it");
      expect(talk.changedBy("helpers.dart", "slow = 1", "slow = 3"), {
        "First",
        "Second",
      }, reason: "Both use it through another");
      expect(talk.changedBy("deck.dart", "look = 1", "look = 2"), {
        "First",
        "Second",
      }, reason: "The deck shows every slide");
      expect(
        talk.changedBy("slides.dart", "_pause = 2", "_pause = 3"),
        isEmpty,
        reason: "Nothing uses it",
      );
    });

    test("an extension it uses, and one that can be used unseen", () {
      final talk = _Talk({
        "deck.dart": ({"slides.dart"}, "final deck = [First(), Second()];"),
        "slides.dart": (
          {"more.dart"},
          "class First { final a = 1.twice; }\nclass Second { final a = 1; }",
        ),
        "more.dart": (
          const {},
          "extension on int { int get twice => 2; }\n"
              "extension Adds on Side { Side operator +(Side o) => o; }",
        ),
      });

      expect(talk.changedBy("more.dart", "twice => 2", "twice => 3"), {
        "First",
      }, reason: "It names the member");
      expect(talk.changedBy("more.dart", "=> o;", "=> this;"), {
        "First",
        "Second",
      }, reason: "Nobody can tell where a plus sign is this one");
    });

    test("another slide that shows it", () {
      final talk = _Talk({
        "deck.dart": ({"slides.dart"}, "final deck = [First(), Second()];"),
        "slides.dart": (
          const {},
          "class First {}\nclass Second { final a = First(size); }\n"
              "final size = 1;",
        ),
      });

      expect(talk.changedBy("slides.dart", "size = 1", "size = 2"), {
        "First",
        "Second",
      }, reason: "The second builds the first with it");
    });

    test("all there is when its class or its imports cannot be told", () {
      final twice = _Talk({
        "a.dart": (const {}, "class First {}"),
        "b.dart": (const {}, "class First {}\nclass Second {}"),
      });
      expect(
        twice.code().of("First"),
        isNull,
        reason: "Two classes have this name",
      );

      final unclear = _Talk({
        "deck.dart": ({"slides.dart"}, "final deck = [First(), Second()];"),
        "slides.dart": (const {}, "class First {}\nclass Second {}"),
        "odd.dart": (null, "final odd = 1;"),
      });
      expect(unclear.changedBy("odd.dart", "odd = 1", "odd = 2"), {
        "First",
        "Second",
      }, reason: "Nobody knows who uses it");
    });

    test("no list of the slides beside it", () {
      const names = {"slides.dart": "slides.dart", "new.dart": "new.dart"};
      CodeFile deck(String source) => CodeFile.read(
        source,
        digest: source,
        uses: {
          for (final name in names.values)
            if (source.contains(name)) name,
        },
        names: names,
      );
      const before =
          'import "slides.dart";\n'
          "final deck = Deck(slides: [First(), Second(2), End()], look: 1);";
      List<String>? made(String slide, String source, {String more = ""}) =>
          SlideCode(
            {
              "deck.dart": deck(source),
              "slides.dart": _read(
                "class First {}\nclass Second {}\nclass End {}",
              ),
              "new.dart": _read("${more}class New { final a = 1; }"),
            },
            ["First", "Second", if (source.contains("New(")) "New"],
          ).of(slide);

      const added =
          'import "slides.dart";\nimport "new.dart";\n'
          "final deck = Deck(slides: [New(), First(), Second(2), End()], "
          "look: 1);";
      for (final slide in ["First", "Second"]) {
        final was = made(slide, before);
        expect(
          made(slide, added),
          was,
          reason: "$slide is the same beside a new slide",
        );
        for (final (what, source) in [
          ("the look", before.replaceFirst("look: 1", "look: 2")),
          ("what a slide is given", before.replaceFirst("(2)", "(3)")),
          ("what is no slide", before.replaceFirst("End()", "Other()")),
          (
            "a slide that is given something",
            before.replaceFirst("First()", "First(1)"),
          ),
          (
            "where a value stands",
            before.replaceFirst("First(), Second(2)", "Second(2), First()"),
          ),
        ]) {
          expect(
            made(slide, source),
            isNot(was),
            reason: "$slide may show $what",
          );
        }
        expect(
          made(slide, added, more: 'export "package:other/other.dart";\n'),
          isNot(was),
          reason: "$slide may now use what the new file exports",
        );
      }
    });

    test("nothing that names it and is not in the talk", () {
      List<String>? made({required String draft, String? deck}) => SlideCode(
        {
          "deck.dart": _read(
            "final deck = [First(), Second()];",
            uses: {"first.dart", "second.dart"},
          ),
          "first.dart": _read("class First {}"),
          "second.dart": _read("class Second {}\nfinal sketch = $draft;"),
        },
        const ["First", "Second"],
        deck: deck,
      ).of("First");

      const one = "Second()";
      const other = "[Second(), 2]";
      expect(
        made(draft: one, deck: "deck"),
        made(draft: other, deck: "deck"),
        reason: "The deck does not show the draft",
      );
      expect(
        made(draft: one),
        isNot(made(draft: other)),
        reason: "Without the name of the deck it may be the draft",
      );
    });

    test("the list of slides it shows itself", () {
      final talk = _Talk({
        "deck.dart": ({"slides.dart"}, "final deck = [First(), Second()];"),
        "slides.dart": (
          const {},
          "class First {}\n"
              "class Second { final all = [First(), Second()]; }",
        ),
      });
      expect(
        talk.changedBy("slides.dart", "[First(), Second()]", "[Second()]"),
        {"First", "Second"},
        reason: "It shows one fewer, and builds the other",
      );
    });

    test("a part of its file", () {
      final talk = _Talk({
        "deck.dart": ({"slides.dart"}, "final deck = [First(), Second()];"),
        "slides.dart": (
          {"part.dart"},
          'part "part.dart";\nclass First { final a = _own; }\n'
              "class Second {}",
        ),
        "part.dart": (const {}, 'part of "slides.dart";\nconst _own = 1;'),
      });
      expect(talk.changedBy("part.dart", "_own = 1", "_own = 2"), {
        "First",
      }, reason: "A part declares for its library");
    });
  });
}

extension on Declaration {
  bool get isAnything => names.contains(Declaration.anything);
}

/// What others can call each declaration in [source] by, as Dart reads it.
List<Set<String>> _asDartReads(String source) => [
  for (final declaration in parseString(
    content: source,
    throwIfDiagnostics: false,
  ).unit.declarations)
    switch (declaration) {
      TopLevelVariableDeclaration(:final variables) => {
        for (final variable in variables.variables) variable.name.lexeme,
      },
      ExtensionDeclaration(:final name, :final body) => {
        ?name?.lexeme,
        for (final member in body.members)
          ...switch (member) {
            MethodDeclaration(:final name) => {name.lexeme},
            FieldDeclaration(:final fields) => {
              for (final field in fields.variables) field.name.lexeme,
            },
            _ => const <String>{},
          },
      },
      FunctionDeclaration(:final name) => {name.lexeme},
      ClassDeclaration(:final namePart) => {namePart.typeName.lexeme},
      EnumDeclaration(:final namePart) => {namePart.typeName.lexeme},
      ExtensionTypeDeclaration(:final namePart) => {namePart.typeName.lexeme},
      MixinDeclaration(:final name) => {name.lexeme},
      TypeAlias(:final name) => {name.lexeme},
      _ => {declaration.toSource().split(RegExp(r"\W+")).first},
    },
];

CodeFile _read(String source, {Set<String>? uses = const {}}) =>
    CodeFile.read(source, digest: "${source.hashCode}", uses: uses);

/// The code of a small talk with the slides First and Second.
class _Talk {
  const _Talk(this.files);

  /// By name what each file uses, and its text.
  final Map<String, (Set<String>?, String)> files;

  SlideCode code([String? changed, String? text]) => SlideCode(
    {
      for (final MapEntry(key: name, value: (uses, source)) in files.entries)
        name: _read(name == changed ? text! : source, uses: uses),
    },
    const ["First", "Second"],
  );

  /// The slides that are made of something else when [from] is [to] in [file].
  Set<String> changedBy(String file, String from, String to) {
    final source = files[file]!.$2;
    expect(source, contains(from), reason: "The change has to hit something");
    final before = code();
    final after = code(file, source.replaceFirst(from, to));
    return {
      for (final slide in const ["First", "Second"])
        if ("${before.of(slide)}" != "${after.of(slide)}") slide,
    };
  }
}
