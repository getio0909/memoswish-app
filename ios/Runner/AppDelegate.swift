import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let communitySpeech = AVSpeechSynthesizer()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // 从签名应用的 bundle 读取发行身份及实际注册的回调。
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "MemoswishEdition") else { return }
    let speechChannel = FlutterMethodChannel(name: "com.memoswish.app/community-speech", binaryMessenger: registrar.messenger())
    speechChannel.setMethodCallHandler { [weak self] call, result in
      guard let speech = self?.communitySpeech else {
        result(FlutterError(code: "unavailable", message: "Speech unavailable", details: nil))
        return
      }
      switch call.method {
      case "stop":
        speech.stopSpeaking(at: .immediate)
      case "speak":
        guard let args = call.arguments as? [String: String], let text = args["text"],
              let language = args["language"], let voice = AVSpeechSynthesisVoice(language: language) else {
          result(FlutterError(code: "unavailable", message: "Voice unavailable", details: nil))
          return
        }
        speech.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        speech.speak(utterance)
      default:
        result(FlutterMethodNotImplemented)
        return
      }
      result(nil)
    }
    let channel = FlutterMethodChannel(name: "com.memoswish.app/edition", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      guard call.method == "identity" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let bundle = Bundle.main
      let types = bundle.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]]
      let schemes = types?.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] } ?? []
      result([
        "edition": bundle.object(forInfoDictionaryKey: "MemoswishEdition") as? String ?? "",
        "applicationId": bundle.bundleIdentifier ?? "",
        "callbackScheme": schemes.count == 1 ? schemes[0] : "",
        "namespace": bundle.object(forInfoDictionaryKey: "MemoswishNamespace") as? String ?? ""
      ])
    }
  }
}
