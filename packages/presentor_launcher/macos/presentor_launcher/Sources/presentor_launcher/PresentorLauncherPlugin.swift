import Cocoa
import FlutterMacOS

#if canImport(FoundationModels)
  import FoundationModels
#endif

/// Names sounds for what happens on a slide with the language model built
/// into macOS, which runs on the Mac itself. It answers nothing where there
/// is no such model, so the search goes on without it.
public class PresentorLauncherPlugin: NSObject, FlutterPlugin {
  private static let instructions = """
    You are a sound designer for animated presentations. Given what happens on screen, \
    name five different sound effects a designer would search for in a sound library. \
    Name sounds such as whoosh, riser, pop, not visuals. Use one or two plain English \
    words each. Answer with only the names, separated by commas.
    """

  private var thinking: Task<Void, Never>?

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "presentor_launcher/sound_ideas", binaryMessenger: registrar.messenger)
    registrar.addMethodCallDelegate(PresentorLauncherPlugin(), channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "ideas" else { return result(FlutterMethodNotImplemented) }
    guard let words = call.arguments as? String else { return result(nil) }
    #if canImport(FoundationModels)
      if #available(macOS 26.0, *) {
        guard SystemLanguageModel.default.isAvailable else { return result(nil) }
        thinking?.cancel()
        thinking = Task { @MainActor in
          let session = LanguageModelSession(instructions: Self.instructions)
          let answer = try? await session.respond(
            to: words, options: GenerationOptions(sampling: .greedy, maximumResponseTokens: 60))
          result(answer?.content)
        }
        return
      }
    #endif
    result(nil)
  }
}
