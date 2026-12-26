import AVFoundation
import UIKit

/// 작은 창에 넣을 영상을 그 자리에서 그려 보냅니다.
///
/// iOS의 작은 창은 영상만 띄울 수 있습니다. 그래서 카운트다운을 한 장씩 그려 영상처럼
/// 흘려보냅니다. 앱이 뒤로 가면 Flutter는 화면을 그리지 않으므로 여기서 직접 그리고,
/// 시계도 Dart를 거치지 않고 바로 읽습니다.
final class PipRenderer {
  let layer: AVSampleBufferDisplayLayer

  private let queue = DispatchQueue(label: "com.jungwuk.allclearer.pip", qos: .userInteractive)
  private let digits: URL?
  private var painter: PipPainter
  private var pool: CVPixelBufferPool?
  private var format: CMVideoFormatDescription?
  private var timer: DispatchSourceTimer?
  private var scene: PipScene?
  private var pace = Pace.off
  private var isVisible = false

  /// 1초에 그리는 장수.
  private enum Pace: Int {
    case off = 0

    /// 앱을 벗어나는 순간을 기다리는 동안. 첫 장면만 준비해 둡니다.
    case waiting = 2
    case calm = 30
    case beat = 60
  }

  /// 그린 장면이 눈에 보이기까지 걸리는 시간.
  private static let lead: Int64 = 24_000

  init(layer: AVSampleBufferDisplayLayer, digits: URL?) {
    self.layer = layer
    self.digits = digits
    painter = PipPainter(width: 960, height: 480, digits: digits)
    layer.videoGravity = .resizeAspect
    layer.backgroundColor = UIColor.black.cgColor
  }

  func show(_ scene: PipScene) {
    queue.async {
      self.scene = scene
      if self.pace == .waiting { self.render() }
    }
  }

  /// 그리기를 시작합니다. `visible`이 false면 다음에 뜰 첫 장면만 준비해 둡니다.
  func start(visible: Bool) {
    queue.async {
      self.isVisible = visible
      self.render()
      self.adjust()
    }
  }

  func stop() {
    queue.async {
      self.setPace(.off)
      self.isVisible = false
      self.flush()
    }
  }

  /// 작은 창의 실제 픽셀 수에 맞춰 그립니다.
  func resize(width: Int32, height: Int32) {
    queue.async {
      let w = min(max(Int(width), 480), 1440) / 2 * 2
      guard w != self.painter.width else { return }
      self.painter = PipPainter(width: w, height: w / 2, digits: self.digits)
      self.pool = nil
      self.format = nil
      self.render()
    }
  }

  private func adjust() {
    guard isVisible else { return setPace(.waiting) }
    let beat = (scene?.beatAt ?? 0) - AppClock.nowUs()
    setPace(beat < 13_000_000 && beat > -4_000_000 ? .beat : .calm)
  }

  private func setPace(_ next: Pace) {
    guard next != pace else { return }
    pace = next
    timer?.cancel()
    timer = nil
    guard next != .off else { return }
    let source = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
    source.schedule(
      deadline: .now(), repeating: 1 / Double(next.rawValue),
      leeway: .milliseconds(next == .waiting ? 50 : 1))
    source.setEventHandler { [weak self] in
      self?.render()
      self?.adjust()
    }
    timer = source
    source.resume()
  }

  private func render() {
    guard let scene, let buffer = makeBuffer() else { return }
    CVPixelBufferLockBaseAddress(buffer, [])
    if let context = CGContext(
      data: CVPixelBufferGetBaseAddress(buffer),
      width: painter.width, height: painter.height, bitsPerComponent: 8,
      bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
      space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
        | CGBitmapInfo.byteOrder32Little.rawValue)
    {
      painter.draw(scene, now: AppClock.nowUs() + Self.lead, in: context)
    }
    CVPixelBufferUnlockBaseAddress(buffer, [])
    if let sample = makeSample(buffer) { enqueue(sample) }
  }

  private func makeBuffer() -> CVPixelBuffer? {
    if pool == nil {
      let attributes: [CFString: Any] = [
        kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey: painter.width,
        kCVPixelBufferHeightKey: painter.height,
        kCVPixelBufferCGBitmapContextCompatibilityKey: true,
        kCVPixelBufferIOSurfacePropertiesKey: [CFString: Any](),
      ]
      CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool)
    }
    guard let pool else { return nil }
    var buffer: CVPixelBuffer?
    CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
    return buffer
  }

  private func makeSample(_ buffer: CVPixelBuffer) -> CMSampleBuffer? {
    if format == nil {
      CMVideoFormatDescriptionCreateForImageBuffer(
        allocator: nil, imageBuffer: buffer, formatDescriptionOut: &format)
    }
    guard let format else { return nil }
    var timing = CMSampleTimingInfo(
      duration: .invalid,
      presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()),
      decodeTimeStamp: .invalid)
    var sample: CMSampleBuffer?
    CMSampleBufferCreateReadyWithImageBuffer(
      allocator: nil, imageBuffer: buffer, formatDescription: format,
      sampleTiming: &timing, sampleBufferOut: &sample)
    guard let sample else { return nil }
    // 영상의 시간표를 따르지 말고 받는 대로 바로 보여 주게 합니다.
    if let all = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true)
      as? [NSMutableDictionary], let first = all.first
    {
      first[kCMSampleAttachmentKey_DisplayImmediately] = true
    }
    return sample
  }

  private func enqueue(_ sample: CMSampleBuffer) {
    if #available(iOS 17.0, *) {
      let renderer = layer.sampleBufferRenderer
      if renderer.status == .failed || renderer.requiresFlushToResumeDecoding {
        renderer.flush()
      }
      renderer.enqueue(sample)
    } else {
      if layer.status == .failed || layer.requiresFlushToResumeDecoding { layer.flush() }
      layer.enqueue(sample)
    }
  }

  private func flush() {
    if #available(iOS 17.0, *) {
      layer.sampleBufferRenderer.flush()
    } else {
      layer.flush()
    }
  }
}
