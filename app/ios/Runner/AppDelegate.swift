import Flutter
import UIKit

#if canImport(FoundationModels)
import FoundationModels
#endif

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "NewsAIBridge") {
      NewsAIBridge.register(with: registrar)
    }
  }
}

// MARK: - Enhanced News (Apple Foundation Models, on-device)

#if canImport(FoundationModels)
/// Structured output for a game recap (guided generation fills exactly these fields).
@available(iOS 26.0, *)
@Generable
struct GameRecap {
  @Guide(description: "A punchy newspaper headline of at most 10 words, with no digits.")
  let headline: String
  @Guide(description: "One or two sentences telling the story of the game, with no digits or statistics.")
  let lede: String
}

/// Structured output for a tournament champion's story.
@available(iOS 26.0, *)
@Generable
struct TournamentRecap {
  @Guide(description: "A newspaper headline of at most 12 words naming the champion, with no digits.")
  let headline: String
  @Guide(description: "Two or three sentences: the champion's run and the title game, then the tournament's biggest upsets. No digits or statistics.")
  let lede: String
}
#endif

/// Method channel `campus_dynasty/news_ai`:
///  - `availability` -> "available" | "deviceNotEligible" | "appleIntelligenceNotEnabled" | "modelNotReady" | "osTooOld" | "unavailable"
///  - `recap` {instructions, facts, kind: "game" or "tournament"} -> {headline, lede}
///  - `prewarm` loads the model ahead of the first story
final class NewsAIBridge: NSObject {
  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "campus_dynasty/news_ai", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "availability":
        result(availability())
      case "recap":
        guard let args = call.arguments as? [String: Any],
              let facts = args["facts"] as? String,
              let instructions = args["instructions"] as? String else {
          result(FlutterError(code: "bad_args", message: "recap needs facts and instructions", details: nil))
          return
        }
        recap(instructions: instructions, facts: facts, kind: args["kind"] as? String ?? "game", result: result)
      case "prewarm":
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
          LanguageModelSession().prewarm()
        }
        #endif
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  static func availability() -> String {
    #if canImport(FoundationModels)
    if #available(iOS 26.0, *) {
      switch SystemLanguageModel.default.availability {
      case .available:
        return "available"
      case .unavailable(let reason):
        switch reason {
        case .deviceNotEligible: return "deviceNotEligible"
        case .appleIntelligenceNotEnabled: return "appleIntelligenceNotEnabled"
        case .modelNotReady: return "modelNotReady"
        @unknown default: return "unavailable"
        }
      @unknown default:
        return "unavailable"
      }
    }
    #endif
    return "osTooOld"
  }

  static func recap(instructions: String, facts: String, kind: String, result: @escaping FlutterResult) {
    #if canImport(FoundationModels)
    if #available(iOS 26.0, *) {
      Task {
        do {
          let session = LanguageModelSession(instructions: instructions)
          let options = GenerationOptions(temperature: 0.7)
          let out: [String: String]
          if kind == "tournament" {
            let r = try await session.respond(to: facts, generating: TournamentRecap.self, options: options).content
            out = ["headline": r.headline, "lede": r.lede]
          } else {
            let r = try await session.respond(to: facts, generating: GameRecap.self, options: options).content
            out = ["headline": r.headline, "lede": r.lede]
          }
          await MainActor.run { result(out) }
        } catch {
          await MainActor.run {
            result(FlutterError(code: "generation_failed", message: "\(error)", details: nil))
          }
        }
      }
      return
    }
    #endif
    result(FlutterError(code: "unavailable", message: "Foundation Models requires iOS 26", details: nil))
  }
}
