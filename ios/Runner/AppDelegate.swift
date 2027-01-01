import Flutter
import Security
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
    let reader = FlutterMethodChannel(
      name: "app.jmcomic.jmcomic_h/reader_volume",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    reader.setMethodCallHandler { call, result in
      guard call.method == "keepAwake" else {
        result(FlutterMethodNotImplemented)
        return
      }
      UIApplication.shared.isIdleTimerDisabled = (call.arguments as? Bool) == true
      result(nil)
    }
    let info = FlutterMethodChannel(
      name: "app.jmcomic.jmcomic_h/app_info",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    info.setMethodCallHandler { call, result in
      switch call.method {
      case "version":
        result(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
      case "openGitHub":
        guard let value = call.arguments as? String, let url = URL(string: value),
              url.scheme == "https", url.host == "github.com" else {
          result(FlutterError(code: "url", message: nil, details: nil))
          return
        }
        UIApplication.shared.open(url) { opened in
          if opened { result(nil) }
          else { result(FlutterError(code: "browser", message: nil, details: nil)) }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    AccountSessionStorage.removeLegacyConnection()
    let channel = FlutterMethodChannel(
      name: "app.jmcomic.jmcomic_h/account_session",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      AccountSessionStorage.handle(call, result: result)
    }
  }
}

private enum AccountSessionStorage {
  private static var item: [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "app.jmcomic.jmcomic_h",
      kSecAttrAccount as String: "account_session",
    ]
  }

  static func removeLegacyConnection() {
    let defaults = UserDefaults.standard
    let flag = "removedLegacyConnection"
    guard !defaults.bool(forKey: flag) else { return }
    var query = item
    query[kSecAttrAccount as String] = "backup_dav"
    let status = SecItemDelete(query as CFDictionary)
    if status == errSecSuccess || status == errSecItemNotFound {
      defaults.set(true, forKey: flag)
    }
  }

  static func handle(_ call: FlutterMethodCall, result: FlutterResult) {
    let error = FlutterError(code: "session_storage", message: nil, details: nil)
    switch call.method {
    case "read":
      var query = item
      query[kSecReturnData as String] = true
      query[kSecMatchLimit as String] = kSecMatchLimitOne
      var value: CFTypeRef?
      let status = SecItemCopyMatching(query as CFDictionary, &value)
      if status == errSecItemNotFound {
        result(nil)
      } else if status == errSecSuccess, let data = value as? Data,
                let session = String(data: data, encoding: .utf8) {
        result(session)
      } else {
        result(error)
      }
    case "write":
      guard let session = call.arguments as? String else {
        result(error)
        return
      }
      let attributes: [String: Any] = [
        kSecValueData as String: Data(session.utf8),
        kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
      ]
      var status = SecItemUpdate(item as CFDictionary, attributes as CFDictionary)
      if status == errSecItemNotFound {
        let entry = item.merging(attributes) { _, new in new }
        status = SecItemAdd(entry as CFDictionary, nil)
      }
      result(status == errSecSuccess ? nil : error)
    case "clear":
      let status = SecItemDelete(item as CFDictionary)
      result(status == errSecSuccess || status == errSecItemNotFound ? nil : error)
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}
