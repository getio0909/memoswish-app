import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, AVSpeechSynthesizerDelegate {
  private let communitySpeech = AVSpeechSynthesizer()
  private var speechRequest: (id: String, utterance: AVSpeechUtterance, result: FlutterResult)?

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
    communitySpeech.delegate = self
    let speechChannel = FlutterMethodChannel(name: "com.memoswish.app/community-speech", binaryMessenger: registrar.messenger())
    speechChannel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterError(code: "unavailable", message: "Speech unavailable", details: nil))
        return
      }
      let args = call.arguments as? [String: Any]
      switch call.method {
      case "stop":
        if let id = args?["id"] as? String, self.speechRequest?.id == id {
          self.stopCommunitySpeech()
        }
        result(nil)
      case "speak":
        guard let id = args?["id"] as? String, let text = args?["text"] as? String,
              let language = args?["language"] as? String,
              let voice = AVSpeechSynthesisVoice(language: language) else {
          result(FlutterError(code: "unavailable", message: "Voice unavailable", details: nil))
          return
        }
        self.stopCommunitySpeech()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        self.speechRequest = (id, utterance, result)
        self.communitySpeech.speak(utterance)
      default:
        result(FlutterMethodNotImplemented)
      }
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

  // 停止旧请求时先撤销所有权，避免迟到的代理回调结束新请求。
  private func stopCommunitySpeech() {
    guard let request = speechRequest else { return }
    speechRequest = nil
    communitySpeech.stopSpeaking(at: .immediate)
    request.result(nil)
  }

  private func finishCommunitySpeech(_ utterance: AVSpeechUtterance) {
    guard let request = speechRequest, request.utterance === utterance else { return }
    speechRequest = nil
    request.result(nil)
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
    finishCommunitySpeech(utterance)
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
    finishCommunitySpeech(utterance)
  }
}
