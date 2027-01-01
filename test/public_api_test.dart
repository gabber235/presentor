import "dart:io";

import "package:analyzer/dart/analysis/analysis_context_collection.dart";
import "package:analyzer/dart/analysis/results.dart";
import "package:analyzer/dart/element/element.dart";
import "package:analyzer/dart/element/type.dart";
import "package:flutter_test/flutter_test.dart";

/// Every element a value of this type gives access to.
extension on DartType {
  Iterable<Element> get mentioned sync* {
    if (element case final element?) yield element;
    if (alias case final alias?) {
      yield alias.element;
      for (final argument in alias.typeArguments) {
        yield* argument.mentioned;
      }
    }
    switch (this) {
      case final InterfaceType type:
        for (final argument in type.typeArguments) {
          yield* argument.mentioned;
        }
      case final FunctionType type:
        yield* type.returnType.mentioned;
        for (final parameter in type.formalParameters) {
          yield* parameter.type.mentioned;
        }
      case final RecordType type:
        for (final field in <RecordTypeField>[
          ...type.positionalFields,
          ...type.namedFields,
        ]) {
          yield* field.type.mentioned;
        }
    }
  }
}

extension on Element {
  bool get isOffered => !isPrivate && !metadata.hasInternal;

  /// What can be used of this element, with a name for each part.
  Iterable<(String, Iterable<DartType>)> get signatures sync* {
    switch (this) {
      case final InstanceElement it:
        if (it case final InterfaceElement it) {
          yield (displayName, it.allSupertypes);
          for (final constructor in it.constructors) {
            if (constructor.isOffered) yield* constructor.signatures;
          }
        }
        for (final part in <Element>[
          ...it.getters,
          ...it.setters,
          ...it.methods,
        ]) {
          if (part.isOffered) yield* part.signatures;
        }
      case final TypeAliasElement it:
        yield (displayName, [it.aliasedType]);
      case final ExecutableElement it:
        final owner = enclosingElement?.displayName;
        yield (
          [?owner, displayName].join("."),
          [
            it.returnType,
            for (final parameter in it.formalParameters)
              if (!parameter.metadata.hasInternal) parameter.type,
          ],
        );
    }
  }
}

void main() {
  test("the engine shows in no library but its own", () async {
    final root = Directory.current.absolute.path;
    final context = AnalysisContextCollection(
      includedPaths: ["$root/lib"],
      sdkPath: "${Platform.environment["FLUTTER_ROOT"]}/bin/cache/dart-sdk",
    ).contextFor("$root/lib/presentor.dart");
    Future<Iterable<Element>> offeredBy(String name) async {
      final library = await context.currentSession.getLibraryByUri(
        "package:presentor/$name",
      );
      library as LibraryElementResult;
      return library.element.exportNamespace.definedNames2.values;
    }

    final names = [
      for (final file in Directory("$root/lib").listSync().whereType<File>())
        file.uri.pathSegments.last,
    ];
    final libraries = {for (final name in names) name: await offeredBy(name)};
    final engine = {...libraries.remove("engine.dart")!};
    expect(
      engine.map((element) => element.displayName),
      contains("Animator"),
      reason: "the engine offers what plays a slide",
    );
    final leaks = {
      for (final MapEntry(key: library, value: offered) in libraries.entries)
        for (final element in offered)
          if (engine.contains(element))
            "$library offers ${element.displayName}"
          else
            for (final (name, types) in element.signatures)
              for (final type in types)
                if (type.mentioned.any(engine.contains))
                  "$library shows the engine in $name",
    };
    expect(
      leaks,
      isEmpty,
      reason:
          "a talk that uses the stable libraries must not come to depend on "
          "the engine, which may change in any release",
    );
  }, timeout: const Timeout(Duration(minutes: 2)));
}
