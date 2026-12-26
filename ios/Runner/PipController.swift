import AVKit
import Flutter
import UIKit

/// 카운트다운을 다른 앱 위의 작은 창으로 띄웁니다.
final class PipController: NSObject {
  static var isSupported: Bool { AVPictureInPictureController.isPictureInPictureSupported() }

  /// 작은 창이 뜨거나 닫힐 때.
  var onActiveChanged: ((Bool) -> Void)?

  var scene: PipScene? {
    didSet {
      if let scene { renderer.show(scene) }
    }
  }

  private let host = PipHostView(frame: .zero)
  private lazy var renderer = PipRenderer(layer: host.display, digits: Self.digits)
  private var controller: AVPictureInPictureController?
  private var autoEnter = false
  private var waiting: ((Bool) -> Void)?
  private var observers: [NSObjectProtocol] = []

  /// 앱 안에 든 숫자 글꼴.
  private static var digits: URL? {
    let key = FlutterDartProject.lookupKey(forAsset: "assets/fonts/AllClearDigits.ttf")
    return Bundle.main.url(forResource: key, withExtension: nil)
  }

  override init() {
    super.init()
    // 앱으로 돌아오면 같은 카운트다운이 화면에 있으므로 작은 창을 거둡니다.
    observers.append(
      NotificationCenter.default.addObserver(
        forName: UIScene.willEnterForegroundNotification, object: nil, queue: .main
      ) { [weak self] _ in
        guard let self, self.isActive else { return }
        self.controller?.stopPictureInPicture()
      })
  }

  deinit {
    observers.forEach(NotificationCenter.default.removeObserver)
  }

  private var isActive: Bool { controller?.isPictureInPictureActive ?? false }

  func enter(_ scene: PipScene, done: @escaping (Bool) -> Void) {
    self.scene = scene
    if isActive { return done(true) }
    guard prepare() else { return done(false) }
    finish(false)
    waiting = done
    attempt(0)
  }

  /// 앱을 벗어나는 순간 저절로 작은 창이 되게 합니다.
  func setAutoEnter(_ enabled: Bool) {
    autoEnter = enabled
    if enabled {
      guard prepare() else { return }
    } else if !isActive && waiting == nil {
      tearDown()
    }
    controller?.canStartPictureInPictureAutomaticallyFromInline = enabled
  }

  func exit() {
    if isActive { controller?.stopPictureInPicture() }
  }

  /// 작은 창의 재료가 되는 영상 층을 앱 화면 바로 뒤에 놓습니다. 화면에는 보이지
  /// 않지만, 창이 숫자가 있던 자리에서 떠오르게 해 줍니다.
  private func prepare() -> Bool {
    guard Self.isSupported else { return false }
    if host.window == nil {
      guard let window = Self.window else { return false }
      let width = window.bounds.width
      host.frame = CGRect(
        x: 0, y: window.bounds.height * 0.2, width: width, height: width / 2)
      host.autoresizingMask = [.flexibleWidth, .flexibleBottomMargin]
      window.insertSubview(host, at: 0)
    }
    if controller == nil {
      openAudio(sharing: true)
      let created = AVPictureInPictureController(
        contentSource: .init(sampleBufferDisplayLayer: host.display, playbackDelegate: self))
      created.delegate = self
      // 되감기와 건너뛰기 단추를 숨깁니다. 시간은 건너뛸 수 없으니까요.
      created.requiresLinearPlayback = true
      controller = created
    }
    renderer.start(visible: isActive)
    return true
  }

  private func tearDown() {
    renderer.stop()
    controller = nil
    host.removeFromSuperview()
  }

  private static var window: UIWindow? {
    let windows = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows)
    return windows.first(where: \.isKeyWindow) ?? windows.first
  }

  /// 막 만든 직후에는 시스템이 준비될 때까지 잠깐 기다려야 합니다.
  private func attempt(_ tries: Int) {
    guard waiting != nil, let controller else { return finish(false) }
    if controller.isPictureInPicturePossible {
      controller.startPictureInPicture()
      return
    }
    // 소리를 다른 앱과 나눠 쓰는 상태에서는 허락하지 않는 기기가 있습니다.
    if tries == 10 { openAudio(sharing: false) }
    if tries >= 40 { return finish(false) }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
      self?.attempt(tries + 1)
    }
  }

  private func finish(_ started: Bool) {
    let done = waiting
    waiting = nil
    done?(started)
  }

  private func openAudio(sharing: Bool) {
    let session = AVAudioSession.sharedInstance()
    let options: AVAudioSession.CategoryOptions = sharing ? .mixWithOthers : []
    if session.category != .playback || session.categoryOptions != options {
      try? session.setCategory(.playback, mode: .default, options: options)
    }
    try? session.setActive(true)
  }
}

extension PipController: AVPictureInPictureControllerDelegate {
  func pictureInPictureControllerWillStartPictureInPicture(
    _ pictureInPictureController: AVPictureInPictureController
  ) {
    renderer.start(visible: true)
  }

  func pictureInPictureControllerDidStartPictureInPicture(
    _ pictureInPictureController: AVPictureInPictureController
  ) {
    finish(true)
    onActiveChanged?(true)
  }

  func pictureInPictureController(
    _ pictureInPictureController: AVPictureInPictureController,
    failedToStartPictureInPictureWithError error: Error
  ) {
    finish(false)
    if autoEnter { renderer.start(visible: false) } else { tearDown() }
    onActiveChanged?(false)
  }

  func pictureInPictureControllerDidStopPictureInPicture(
    _ pictureInPictureController: AVPictureInPictureController
  ) {
    if autoEnter { renderer.start(visible: false) } else { tearDown() }
    onActiveChanged?(false)
  }

  func pictureInPictureController(
    _ pictureInPictureController: AVPictureInPictureController,
    restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler:
      @escaping (Bool) -> Void
  ) {
    completionHandler(true)
  }
}

extension PipController: AVPictureInPictureSampleBufferPlaybackDelegate {
  /// 시간은 멈출 수 없으므로 일시정지는 받아들이지 않습니다.
  func pictureInPictureController(
    _ pictureInPictureController: AVPictureInPictureController, setPlaying playing: Bool
  ) {
    pictureInPictureController.invalidatePlaybackState()
  }

  func pictureInPictureControllerIsPlaybackPaused(
    _ pictureInPictureController: AVPictureInPictureController
  ) -> Bool { false }

  /// 끝이 없는 생방송으로 알려야 재생 막대가 나타나지 않습니다.
  func pictureInPictureControllerTimeRangeForPlayback(
    _ pictureInPictureController: AVPictureInPictureController
  ) -> CMTimeRange {
    CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity)
  }

  func pictureInPictureController(
    _ pictureInPictureController: AVPictureInPictureController,
    didTransitionToRenderSize newRenderSize: CMVideoDimensions
  ) {
    renderer.resize(width: newRenderSize.width, height: newRenderSize.height)
  }

  func pictureInPictureController(
    _ pictureInPictureController: AVPictureInPictureController,
    skipByInterval skipInterval: CMTime, completion completionHandler: @escaping () -> Void
  ) {
    completionHandler()
  }
}

/// 영상 층을 담는 뷰.
private final class PipHostView: UIView {
  override class var layerClass: AnyClass { AVSampleBufferDisplayLayer.self }

  var display: AVSampleBufferDisplayLayer {
    // swiftlint:disable:next force_cast
    layer as! AVSampleBufferDisplayLayer
  }

  override init(frame: CGRect) {
    super.init(frame: frame)
    isUserInteractionEnabled = false
    isAccessibilityElement = false
    accessibilityElementsHidden = true
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }
}
