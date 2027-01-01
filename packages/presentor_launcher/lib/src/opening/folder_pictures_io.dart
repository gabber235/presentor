import "dart:io";
import "dart:isolate";
import "dart:typed_data";

import "package:path/path.dart" as p;
import "package:presentor_launcher/src/opening/stored_pictures.dart";
import "package:presentor_studio/presentor_studio.dart";

/// The pictures of [talk] in the talks folder at [root], for an app that was
/// built from the sources [stamp] stands for.
StoredPictures folderPictures(String root, String talk, String stamp) =>
    FolderPictures(root, talk, stamp: stamp);

/// The pictures an app that `presentor run` opened keeps itself. As soon as the
/// sources are not those it was built from, it finds none and keeps none.
class FolderPictures extends StoredPictures {
  /// Those of [talk] in the talks folder at [root].
  FolderPictures(this.root, this.talk, {required this.stamp});

  /// The talks folder.
  final String root;

  /// The id of the talk.
  final String talk;

  /// What stands for the sources the app was built from
  /// ([FirstPictureFolder.stampOf]).
  final String stamp;

  late final _folder = FirstPictureFolder.of(root, talk);

  @override
  Future<Map<String, String>> readFiles() => _run(
    (root, talk, stamp) => FirstPictureFolder.of(root, talk).filesFor(stamp),
    otherwise: const {},
  );

  @override
  Future<Uint8List> read(String file) =>
      File(p.join(_folder.path, file)).readAsBytes();

  @override
  Future<void> write(String look, Uint8List png) => _run(
    (root, talk, stamp) =>
        FirstPictureFolder.of(root, talk).keep(look, png, stamp: stamp),
    otherwise: null,
  );

  /// What [work] gives beside the frames, or [otherwise] when the sources have
  /// changed.
  Future<T> _run<T>(
    T Function(String root, String talk, String stamp) work, {
    required T otherwise,
  }) {
    final (root, talk, stamp) = (this.root, this.talk, this.stamp);
    return Isolate.run(
      () => FirstPictureFolder.stampOf(root, talk) == stamp
          ? work(root, talk, stamp)
          : otherwise,
    );
  }
}
