import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var bridge: NativeBridge?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    keepAdsOffAudioSession()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    bridge = NativeBridge(messenger: engineBridge.applicationRegistrar.messenger())
  }

  /// 신호음의 오디오 세션은 앱이 관리합니다. 광고 SDK가 바꾸지 못하게 해 둡니다.
  ///
  /// 광고 SDK는 플러그인 패키지 안에 있어 직접 import하지 않고 이름으로 찾습니다.
  private func keepAdsOffAudioSession() {
    func get(_ target: NSObject, _ name: String) -> NSObject? {
      let selector = NSSelectorFromString(name)
      guard target.responds(to: selector) else { return nil }
      return target.perform(selector)?.takeUnretainedValue() as? NSObject
    }
    guard let type = NSClassFromString("GADMobileAds"),
      let ads = type as AnyObject as? NSObject,
      let shared = get(ads, "sharedInstance"),
      let manager = get(shared, "audioVideoManager"),
      manager.responds(to: NSSelectorFromString("setAudioSessionIsApplicationManaged:"))
    else { return }
    manager.setValue(true, forKey: "audioSessionIsApplicationManaged")
  }
}
