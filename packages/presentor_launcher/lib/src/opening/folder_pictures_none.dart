import "package:presentor_launcher/src/opening/stored_pictures.dart";

/// A web page has no talks folder to keep pictures in.
StoredPictures folderPictures(String root, String talk, String stamp) =>
    throw UnsupportedError("A web page reads no talks folder");
