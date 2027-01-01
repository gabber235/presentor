/// The picture a talk with 3D opens with while that gets ready.
library;

import "dart:convert";

import "package:presentor_launcher/src/opening/folder_picture_io.dart"
    if (dart.library.js_interop) "package:presentor_launcher/src/opening/folder_picture_none.dart";
import "package:presentor_launcher/src/opening/stored_picture.dart";

export "package:presentor_launcher/src/opening/stored_picture.dart"
    show StoredPicture;

/// The picture of each talk in [define], the `PRESENTOR_FIRST_PICTURES` define
/// `presentor run` and `presentor build` pass for the talks with 3D: per talk
/// id, what stands for the app, as JSON. It is in the talks folder at [root], or
/// without one among the assets of the app.
Map<String, StoredPicture> firstPicturesFromDefine(
  String define, {
  String? root,
}) => define.isEmpty
    ? const {}
    : {
        for (final MapEntry(key: id, value: stamp)
            in (jsonDecode(define) as Map).cast<String, String>().entries)
          id: root == null
              ? BundledPicture(id, stamp)
              : folderPicture(root, id, stamp),
      };
