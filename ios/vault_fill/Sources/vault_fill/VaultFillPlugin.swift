import Flutter
import UIKit

public class VaultFillPlugin: NSObject, FlutterPlugin {
  private let channel: FlutterMethodChannel

  init(channel: FlutterMethodChannel) {
    self.channel = channel
    super.init()
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "vault_fill", binaryMessenger: registrar.messenger())
    let instance = VaultFillPlugin(channel: channel)
    registrar.addMethodCallDelegate(instance, channel: channel)
    let center = NotificationCenter.default
    center.addObserver(
      instance,
      selector: #selector(captureChanged),
      name: UIScreen.capturedDidChangeNotification,
      object: nil
    )
    center.addObserver(
      instance,
      selector: #selector(screenshotTaken),
      name: UIApplication.userDidTakeScreenshotNotification,
      object: nil
    )
  }

  deinit {
    NotificationCenter.default.removeObserver(self)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "isCaptured":
      result(isCaptured())
    case "setSecure":
      result(nil)
    case "copyText":
      guard let arguments = call.arguments as? [String: Any],
        let text = arguments["text"] as? String
      else {
        result(false)
        return
      }
      UIPasteboard.general.setItems(
        [["public.utf8-plain-text": text]],
        options: [.localOnly: true]
      )
      result(true)
    case "hasInstallMarker":
      guard let key = markerKey(call) else {
        result(nil)
        return
      }
      result(UserDefaults.standard.bool(forKey: key))
    case "setInstallMarker":
      guard let key = markerKey(call) else {
        result(nil)
        return
      }
      UserDefaults.standard.set(true, forKey: key)
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func isCaptured() -> Bool {
    UIScreen.main.isCaptured
  }

  private func markerKey(_ call: FlutterMethodCall) -> String? {
    guard let name = call.arguments as? String,
      name.range(of: "^[0-9a-f]{64}$", options: .regularExpression) != nil
    else {
      return nil
    }
    return "vault_fill.installed.\(name)"
  }

  @objc private func captureChanged() {
    channel.invokeMethod("captureChanged", arguments: isCaptured())
  }

  @objc private func screenshotTaken() {
    channel.invokeMethod("screenshotTaken", arguments: nil)
  }
}
