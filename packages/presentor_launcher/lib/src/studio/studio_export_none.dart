import "package:presentor_launcher/src/studio/studio_export_types.dart";
import "package:presentor_launcher/src/studio/take_store.dart";

/// The local directory the film workers can open for this take.
String? takeExportFolder(TakeStore store, String id) => null;

/// Whether local Studio video export is available on this platform: never on
/// the web, which cannot spawn the local `presentor` CLI or write video files.
const canExportStudioVideo = false;

/// Creates the web stub [StudioExportRunner].
StudioExportRunner createStudioExportRunner() => const _WebStudioExportRunner();

class _WebStudioExportRunner implements StudioExportRunner {
  const _WebStudioExportRunner();

  @override
  bool get supported => false;

  @override
  String get unsupportedReason =>
      "Video export runs the local Presentor CLI and is only available in the "
      "desktop launcher.";

  @override
  String defaultOutputPath({
    required String talkId,
    required String workspacePath,
    StudioExportFormat format = StudioExportFormat.mp4,
  }) => "$talkId${format.extension}";

  @override
  String resolveOutputPath(String rawPath, {required String workspacePath}) =>
      rawPath.trim();

  @override
  String displayPath(String path) => path;

  @override
  bool fileExists(String path) => false;

  @override
  bool isDirectory(String path) => false;

  @override
  StudioExportJob start(StudioExportRequest request) =>
      throw UnsupportedError(unsupportedReason);

  @override
  Future<String?> pickOutputPath({required String currentPath}) async => null;

  @override
  Future<void> revealInFileManager(String path) async {}

  @override
  String get revealActionLabel => "Open folder";
}
