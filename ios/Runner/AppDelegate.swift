import Flutter
import UIKit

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
    let channel = FlutterMethodChannel(
      name: "app.vestitsky.readora/pdf",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      guard call.method == "extractText" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let bytes = call.arguments as? FlutterStandardTypedData else {
        result(FlutterError(code: "invalid", message: "PDF bytes are required.", details: nil))
        return
      }
      DispatchQueue.global(qos: .userInitiated).async {
        do {
          let text = try PDFTextExtractor.extract(bytes.data)
          DispatchQueue.main.async { result(text) }
        } catch {
          let code = (error as? PDFTextFailure)?.rawValue ?? "invalid"
          DispatchQueue.main.async {
            result(FlutterError(code: code, message: "PDF extraction failed.", details: nil))
          }
        }
      }
    }
  }
}
