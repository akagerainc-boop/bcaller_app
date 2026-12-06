import Flutter
import CallKit
import UIKit
import workmanager_apple

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if #available(iOS 13.0, *) {
      WorkmanagerPlugin.registerLaunchHandlers()
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    BCallNativeBridge.register(
      with: engineBridge.pluginRegistry.registrar(forPlugin: "BCallNativeBridge")
    )
  }
}

private final class BCallNativeBridge: NSObject, FlutterPlugin {
  private static let extensionSuffix = ".CallDirectory"

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "bcall/native",
      binaryMessenger: registrar.messenger()
    )
    let instance = BCallNativeBridge()
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getSharedDatabasePath":
      guard let container = FileManager.default.containerURL(
        forSecurityApplicationGroupIdentifier: Self.appGroupIdentifier
      ) else {
        result(FlutterError(
          code: "app_group_unavailable",
          message: "Configure the BCall App Group in the Apple Developer account and Xcode signing settings.",
          details: nil
        ))
        return
      }
      result(container.appendingPathComponent("bcall.db").path)
    case "isCallDirectoryEnabled":
      CXCallDirectoryManager.sharedInstance.getEnabledStatusForExtension(
        withIdentifier: Self.callDirectoryIdentifier
      ) { status, error in
        if let error = error {
          result(FlutterError(
            code: "call_directory_status_failed",
            message: error.localizedDescription,
            details: nil
          ))
          return
        }
        result(status == .enabled)
      }
    case "reloadCallDirectory":
      CXCallDirectoryManager.sharedInstance.reloadExtension(
        withIdentifier: Self.callDirectoryIdentifier
      ) { error in
        if let error = error {
          result(FlutterError(
            code: "call_directory_reload_failed",
            message: error.localizedDescription,
            details: nil
          ))
          return
        }
        result(true)
      }
    case "openCallDirectorySettings":
      guard let url = URL(string: UIApplication.openSettingsURLString) else {
        result(FlutterError(
          code: "settings_unavailable",
          message: "Open Settings → Phone → Call Blocking & Identification to enable BCall.",
          details: nil
        ))
        return
      }
      UIApplication.shared.open(url) { opened in
        result(opened)
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static let appGroupIdentifier =
    Bundle.main.object(forInfoDictionaryKey: "BCALL_APP_GROUP") as? String
    ?? "group.com.example.bcall"

  private static let callDirectoryIdentifier =
    (Bundle.main.bundleIdentifier ?? "com.example.bcall") + extensionSuffix
}
