/// The pictures a talk with 3D shows while that gets ready.
library;

import "dart:convert";

import "package:presentor_launcher/src/opening/folder_pictures_io.dart"
    if (dart.library.js_interop) "package:presentor_launcher/src/opening/folder_pictures_none.dart";
import "package:presentor_launcher/src/opening/stored_pictures.dart";

export "package:presentor_launcher/src/opening/stored_pictures.dart"
    show StoredPictures;

/// The pictures of each talk in [define], the `PRESENTOR_FIRST_PICTURES`
/// define `presentor run` and `presentor build` pass for the talks with 3D: per
/// talk id, what stands for the sources the app is built from, as JSON. They
/// are in the talks folder at [root], or without one among the assets of the
/// app.
Map<String, StoredPictures> firstPicturesFromDefine(
  String define, {
  String? root,
}) => define.isEmpty
    ? const {}
    : {
        for (final MapEntry(key: id, value: stamp)
            in (jsonDecode(define) as Map).cast<String, String>().entries)
          id: root == null
              ? BundledPictures(id, stamp: stamp)
              : folderPictures(root, id, stamp),
      };
