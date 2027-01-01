import "package:presentor_launcher/src/opening/stored_picture.dart";

/// A web page has no talks folder to keep a picture in.
StoredPicture folderPicture(String root, String talk, String stamp) =>
    throw UnsupportedError("A web page reads no talks folder");
