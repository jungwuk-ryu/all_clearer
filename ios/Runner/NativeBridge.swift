import Flutter
import Foundation

/// Dart와 이야기하는 통로. 안드로이드의 `MainActivity`와 같은 약속을 따릅니다.
final class NativeBridge {
  private let channel: FlutterMethodChannel
  private let haptics = CueHaptics()
  private let speech = Speech()
  private let pip = PipController()

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "com.jungwuk.allclearer/native", binaryMessenger: messenger)
    pip.onActiveChanged = { [channel] active in
      channel.invokeMethod("pip.active", arguments: active)
    }
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return result(nil) }
      self.handle(call.method, call.arguments as? [String: Any] ?? [:], result)
    }
  }

  private func handle(_ method: String, _ data: [String: Any], _ result: @escaping FlutterResult) {
    switch method {
    case "haptics.schedule":
      haptics.schedule(
        at: (data["at"] as? [NSNumber] ?? []).map(\.int64Value),
        kinds: (data["kind"] as? [NSNumber] ?? []).map(\.intValue),
        now: Self.time(data["now"]),
        shared: data["sharedClock"] as? Bool ?? false)
      result(nil)
    case "haptics.play":
      haptics.play(kind: data["kind"] as? Int ?? 0)
      result(nil)
    case "haptics.cancel":
      haptics.cancel()
      result(nil)
    case "speech.prepare":
      speech.prepare()
      result(nil)
    case "speech.speak":
      speech.speak(data["text"] as? String ?? "")
      result(nil)
    case "speech.stop":
      speech.stop()
      result(nil)
    case "pip.isSupported":
      result(PipController.isSupported)
    case "pip.enter":
      guard let scene = Self.scene(data) else { return result(false) }
      pip.enter(scene) { result($0) }
    case "pip.update":
      if let scene = Self.scene(data) { pip.scene = scene }
      result(nil)
    case "pip.autoEnter":
      if let scene = Self.scene(data) { pip.scene = scene }
      pip.setAutoEnter(data["enabled"] as? Bool ?? false)
      result(nil)
    case "pip.exit":
      pip.exit()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static func time(_ value: Any?) -> Int64 {
    (value as? NSNumber)?.int64Value ?? AppClock.nowUs()
  }

  private static func scene(_ data: [String: Any]) -> PipScene? {
    guard let openAt = data["openAt"] as? NSNumber,
      let beatAt = data["beatAt"] as? NSNumber,
      let offset = data["clockOffset"] as? NSNumber
    else { return nil }
    return PipScene(
      title: data["title"] as? String ?? "",
      openAt: openAt.int64Value,
      beatAt: beatAt.int64Value,
      clockOffset: offset.int64Value,
      flash: data["flash"] as? Bool ?? true)
  }
}
