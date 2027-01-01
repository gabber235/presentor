import "dart:async";
import "dart:isolate";
import "dart:typed_data";

import "package:presentor_launcher/src/opening/stored_picture.dart";
import "package:presentor_studio/presentor_studio.dart";
import "package:presentor_timing/host.dart";

/// The picture of [talk] in the talks folder at [root], for an app that [stamp]
/// stands for.
StoredPicture folderPicture(String root, String talk, String stamp) =>
    FolderPicture(root, talk, stamp);

/// The picture an app that `presentor run` opened keeps itself.
class FolderPicture extends StoredPicture {
  /// That of [talk] in the talks folder at [root].
  FolderPicture(this.root, this.talk, super.stamp);

  /// The talks folder.
  final String root;

  /// The id of the talk.
  final String talk;

  late final _file = FirstPictureFile.of(root, talk).file;

  @override
  bool get keeps => true;

  /// The app is built after its stamp was made, and a hot restart runs newer
  /// code. So it looks at the files once as it starts; what changes in the
  /// running app after that is for [stop].
  @override
  late final Future<bool> isAsBuilt = () {
    final (root, talk, stamp) = (this.root, this.talk, this.stamp);
    return Isolate.run(
      () => FirstPictureFile.isBuiltFromNow(stamp, root, talk),
    );
  }();

  @override
  Future<Uint8List?> read() async {
    unawaited(isAsBuilt);
    return await _file.exists() ? await _file.readAsBytes() : null;
  }

  @override
  Future<void> write(Uint8List bytes) {
    final file = _file;
    return Isolate.run(() => file.replaceWithBytes(bytes));
  }
}
