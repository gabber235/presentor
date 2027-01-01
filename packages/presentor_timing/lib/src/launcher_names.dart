/// The names of the defines with which `presentor` tells the launcher what it
/// runs.
abstract final class LauncherDefine {
  /// The id of the one talk to open.
  static const talk = "TALK";

  /// The folder of each talk by id, as JSON.
  static const talks = "PRESENTOR_TALKS";

  /// The talks folder.
  static const root = "TALKS_ROOT";

  /// The studio layer of each talk by id, as JSON.
  static const studio = "PRESENTOR_STUDIO";

  /// What stands for the app of each talk with 3D by id, as JSON.
  static const firstPictures = "PRESENTOR_FIRST_PICTURES";
}

/// The places among the assets of an app that `presentor build` fills and the
/// launcher reads.
abstract final class AppAssets {
  /// The folder of the sound of its talks.
  static const sound = "presentor_sound";

  /// The folder of the pictures its talks open with.
  static const pictures = "presentor_first_pictures";
}
