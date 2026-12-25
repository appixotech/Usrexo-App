import Flutter
import Security
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    clearKeychainIfFreshInstall()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// iOS Keychain persists across app uninstall/reinstall, whereas UserDefaults is wiped.
  /// Clearing Keychain once on fresh install ensures users always re-login after reinstalling.
  private func clearKeychainIfFreshInstall() {
    let key = "usrexo_has_launched"
    let defaults = UserDefaults.standard
    if !defaults.bool(forKey: key) {
      let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword]
      SecItemDelete(query as CFDictionary)
      defaults.set(true, forKey: key)
    }
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
