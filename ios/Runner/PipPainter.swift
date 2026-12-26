import CoreText
import UIKit

/// 작은 창의 그림. 앱 화면과 같은 글꼴, 같은 지평선, 같은 박자로 그립니다.
///
/// 만든 스레드에서만 씁니다.
final class PipPainter {
  let width: Int
  let height: Int

  private let w: CGFloat
  private let h: CGFloat
  private let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
  private let descriptor: CTFontDescriptor?
  private var outlines: [String: Outline] = [:]
  private var sky: (level: Int, image: CGImage)?
  private var caption: (text: String, line: CTLine, width: CGFloat)?

  /// 한 글자 높이를 1로 둔 글자 모양.
  private struct Outline {
    let path: CGPath
    let width: CGFloat
    let height: CGFloat
  }

  private typealias RGB = (r: Double, g: Double, b: Double)

  private static let ink: RGB = (0.043, 0.047, 0.071)
  private static let beam: [RGB] = [
    (0.133, 0.827, 0.961), (0.310, 0.420, 0.941),
    (0.545, 0.424, 0.949), (0.900, 0.640, 0.700),
  ]
  private static let stops: [CGFloat] = [0, 1.0 / 3, 2.0 / 3, 1]

  /// 선의 높이. 안드로이드와 웹의 작은 창과 같습니다.
  private static let lineAt = 0.80

  init(width: Int, height: Int, digits: URL?) {
    self.width = width
    self.height = height
    w = CGFloat(width)
    h = CGFloat(height)
    if let digits,
      let found = CTFontManagerCreateFontDescriptorsFromURL(digits as CFURL) as? [CTFontDescriptor]
    {
      descriptor = found.first
    } else {
      descriptor = nil
    }
  }

  func draw(_ scene: PipScene, now: Int64, in context: CGContext) {
    let beat = scene.beatAt - now
    let pulse = beat < 12_000_000 ? CGFloat(PipTimeline.beatPulse(-beat)) : 0
    let flood = CGFloat(PipTimeline.flood(-beat, flash: scene.flash))
    let line = h * CGFloat(Self.lineAt)

    context.saveGState()
    defer { context.restoreGState() }
    // 앱과 같은 좌표(왼쪽 위가 0)로 뒤집어 그립니다.
    context.translateBy(x: 0, y: h)
    context.scaleBy(x: 1, y: -1)

    drawSky(energy: PipTimeline.energy(beat: beat), in: context)
    drawLine(at: line, strength: 0.6 + 0.4 * pulse, in: context)
    if flood > 0 { drawFlood(flood, in: context) }
    drawCaption(scene.title, dark: flood > 0.6, in: context)
    if beat <= 11_000_000 && beat > -260_000 {
      drawSun(offset: -beat, line: line, in: context)
    }
    drawDigits(scene, now: now, beat: beat, pulse: pulse, dark: flood > 0.6, line: line, in: context)
  }

  // MARK: - 하늘

  /// 앱의 지평선 셰이더와 같은 식을 작은 그림에 계산해 두고 늘려 씁니다. 밝기가 눈에
  /// 띄게 달라질 때만 다시 계산합니다.
  private func drawSky(energy: Double, in context: CGContext) {
    let level = Int((energy * 60).rounded())
    if sky?.level != level, let image = Self.makeSky(energy: Double(level) / 60, space: space) {
      sky = (level, image)
    }
    context.interpolationQuality = .medium
    if let image = sky?.image {
      // 그림은 위아래가 뒤집힌 채로 들어오므로 되돌려 그립니다.
      context.saveGState()
      context.translateBy(x: 0, y: h)
      context.scaleBy(x: 1, y: -1)
      context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
      context.restoreGState()
    } else {
      context.setFillColor(color(Self.ink))
      context.fill(CGRect(x: 0, y: 0, width: w, height: h))
    }
  }

  private static func makeSky(energy: Double, space: CGColorSpace) -> CGImage? {
    let cols = 160
    let rows = 80
    var pixels = [UInt8](repeating: 255, count: cols * rows * 4)
    let spread = 0.26 + 0.36 * energy
    let reach = 0.07 + 0.51 * energy
    let glow = 0.34 + 0.58 * energy
    for x in 0..<cols {
      let px = (Double(x) + 0.5) / Double(cols)
      let hue = beamColor(px)
      let cx = px - 0.5
      let dome = exp(-cx * cx / (2 * spread * spread))
      let tall = reach * (0.30 + 0.70 * dome)
      for y in 0..<rows {
        let d = (Double(y) + 0.5) / Double(rows) - lineAt
        let fall =
          d < 0
          ? exp(-pow(-d / tall, 1.18))
          : exp(-d / (0.045 + 0.10 * energy)) * 0.5
        let light = fall * (0.30 + 0.70 * dome) * glow
        let at = (y * cols + x) * 4
        pixels[at] = byte(ink.r * (1 - 0.75 * light) + hue.r * light)
        pixels[at + 1] = byte(ink.g * (1 - 0.75 * light) + hue.g * light)
        pixels[at + 2] = byte(ink.b * (1 - 0.75 * light) + hue.b * light)
      }
    }
    guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
    return CGImage(
      width: cols, height: rows, bitsPerComponent: 8, bitsPerPixel: 32,
      bytesPerRow: cols * 4, space: space,
      bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
      provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
  }

  private static func beamColor(_ x: Double) -> RGB {
    let at = min(max(x, 0), 1) * 3
    let i = min(Int(at), 2)
    let t = at - Double(i)
    let s = t * t * (3 - 2 * t)
    let a = beam[i]
    let b = beam[i + 1]
    return (a.r + (b.r - a.r) * s, a.g + (b.g - a.g) * s, a.b + (b.b - a.b) * s)
  }

  private static func byte(_ v: Double) -> UInt8 { UInt8(min(max(v, 0), 1) * 255 + 0.5) }

  private func color(_ c: RGB, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
      colorSpace: space, components: [CGFloat(c.r), CGFloat(c.g), CGFloat(c.b), alpha])
      ?? UIColor(red: CGFloat(c.r), green: CGFloat(c.g), blue: CGFloat(c.b), alpha: alpha).cgColor
  }

  private func white(_ alpha: CGFloat) -> CGColor { color((1, 1, 1), alpha) }

  private func toward(_ c: RGB, _ t: Double) -> RGB {
    (c.r + (1 - c.r) * t, c.g + (1 - c.g) * t, c.b + (1 - c.b) * t)
  }

  private func gradient(_ colors: [CGColor], _ at: [CGFloat]) -> CGGradient? {
    CGGradient(colorsSpace: space, colors: colors as CFArray, locations: at)
  }

  // MARK: - 선과 해

  private func drawLine(at y: CGFloat, strength: CGFloat, in context: CGContext) {
    let thick = max(2, h * 0.007)
    let edge: [CGFloat] = [0.15, 1, 1, 0.15]
    let colors = zip(Self.beam, edge).map { color(toward($0, 0.62), $1 * strength) }
    guard let gradient = gradient(colors, Self.stops) else { return }
    context.saveGState()
    context.clip(to: CGRect(x: 0, y: y - thick / 2, width: w, height: thick))
    context.drawLinearGradient(
      gradient, start: .zero, end: CGPoint(x: w, y: 0), options: [])
    context.restoreGState()
  }

  private func drawSun(offset: Int64, line: CGFloat, in context: CGContext) {
    let r = h * 0.036
    let bounce = h * 0.15
    let height = CGFloat(PipTimeline.ballHeight(offset)) * bounce
    // 첫 박이 울리기 1초 전, 선 아래에서 떠오릅니다.
    let rise = min(max(CGFloat(offset + 11_000_000) / 260_000, 0), 1)
    let near = min(max(1 - height / (r * 1.6), 0), 1)
    let squash = 1 + 0.32 * near
    let center = CGPoint(x: w / 2, y: line - height - r / squash + (1 - rise) * r * 3)

    context.saveGState()
    context.clip(to: CGRect(x: 0, y: 0, width: w, height: line))
    let halo = [white(0.55), color(Self.beam[1], 0.22), color(Self.beam[1], 0)]
    if let gradient = gradient(halo, [0, 0.4, 1]) {
      context.drawRadialGradient(
        gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: r * 5,
        options: [])
    }
    context.setFillColor(white(1))
    context.fillEllipse(
      in: CGRect(
        x: center.x - r * squash, y: center.y - r / squash,
        width: r * squash * 2, height: r / squash * 2))
    context.restoreGState()
  }

  private func drawFlood(_ amount: CGFloat, in context: CGContext) {
    let colors = Self.beam.map { color(toward($0, 0.24), 0.94 * amount) }
    guard let gradient = gradient(colors, Self.stops) else { return }
    context.drawLinearGradient(
      gradient, start: .zero, end: CGPoint(x: w, y: 0), options: [])
  }

  // MARK: - 글자

  private func drawDigits(
    _ scene: PipScene, now: Int64, beat: Int64, pulse: CGFloat, dark: Bool, line: CGFloat,
    in context: CGContext
  ) {
    let label = PipTimeline.label(
      left: scene.openAt - now, beat: beat, now: now + scene.clockOffset)
    let counting = beat > 0 && beat <= 10_000_000
    let outline = outline(
      label.text,
      width: counting ? min(151, label.width + 16 * Double(pulse)) : label.width,
      weight: counting ? min(1000, label.weight + 90 * Double(pulse)) : label.weight)
    guard outline.width > 0 else { return }

    // 해가 튀는 동안에는 지나갈 자리를 비워 둡니다.
    let make = min(max(CGFloat(12_000_000 - beat) / 1_000_000, 0), 1)
    let ease = beat <= 0 ? 0 : make * make * (3 - 2 * make)
    let top = h * (0.10 - 0.01 * ease)
    let bottom = h * 0.72 + (line - h * 0.225 - h * 0.72) * ease
    let size = min((bottom - top) / outline.height, w * 0.88 / outline.width)
      * (1 + 0.045 * pulse)

    context.saveGState()
    context.translateBy(
      x: w / 2 - outline.width * size / 2, y: (top + bottom) / 2 + outline.height * size / 2)
    context.scaleBy(x: size, y: -size)
    context.addPath(outline.path)
    context.setFillColor(dark ? color(Self.ink) : white(1))
    context.fillPath()
    context.restoreGState()
  }

  private func outline(_ text: String, width: Double, weight: Double) -> Outline {
    // 눈에 띄지 않는 차이는 같은 모양으로 보아 다시 만들지 않습니다.
    let wide = Int((width / 2).rounded()) * 2
    let bold = Int((weight / 16).rounded()) * 16
    let key = "\(text)/\(wide)/\(bold)"
    if let known = outlines[key] { return known }
    if outlines.count > 240 { outlines.removeAll(keepingCapacity: true) }

    let font = digitFont(width: Double(wide), weight: Double(bold))
    let unit = CTFontGetSize(font)
    let letters = text.contains { $0.isLetter }
    let gap = letters ? 0.02 : -0.018 + 0.020 * min(max((weight - 600) / 300, 0), 1)
    let cap = CTFontGetCapHeight(font) / unit
    let path = CGMutablePath()
    var x: CGFloat = 0
    for character in text {
      var units = Array(String(character).utf16)
      var glyphs = [CGGlyph](repeating: 0, count: units.count)
      CTFontGetGlyphsForCharacters(font, &units, &glyphs, units.count)
      var glyph = glyphs[0]
      var advance = CGSize.zero
      CTFontGetAdvancesForGlyphs(font, .horizontal, &glyph, &advance, 1)
      // 쌍점은 숫자 높이의 한가운데로 올립니다.
      let lift: CGFloat = character == ":" ? 0.085 : 0
      let place = CGAffineTransform(translationX: x, y: lift)
        .scaledBy(x: 1 / unit, y: 1 / unit)
      if let shape = CTFontCreatePathForGlyph(font, glyph, nil) {
        path.addPath(shape, transform: place)
      }
      x += advance.width / unit + CGFloat(gap)
    }
    var result = Outline(path: path, width: max(x - CGFloat(gap), 0), height: cap)
    if text.count == 1, !path.isEmpty {
      // 숫자 하나만 남으면 글자 칸이 아니라 눈에 보이는 모양을 가운데에 둡니다.
      let box = path.boundingBoxOfPath
      let centered = CGMutablePath()
      centered.addPath(
        path, transform: CGAffineTransform(translationX: x / 2 - box.midX, y: 0))
      result = Outline(path: centered, width: x, height: cap)
    }
    outlines[key] = result
    return result
  }

  private func digitFont(width: Double, weight: Double) -> CTFont {
    guard let descriptor else {
      return UIFont.monospacedDigitSystemFont(ofSize: 100, weight: weight > 800 ? .black : .bold)
        as CTFont
    }
    // 글꼴의 축 이름을 숫자로 적은 것: 'wdth', 'wght'.
    let axes: [NSNumber: NSNumber] = [
      0x7764_7468: NSNumber(value: width),
      0x7767_6874: NSNumber(value: weight),
    ]
    let varied = CTFontDescriptorCreateCopyWithAttributes(
      descriptor, [kCTFontVariationAttribute: axes] as CFDictionary)
    return CTFontCreateWithFontDescriptor(varied, 100, nil)
  }

  private func drawCaption(_ text: String, dark: Bool, in context: CGContext) {
    if caption?.text != text {
      let font = UIFont.systemFont(ofSize: h * 0.082, weight: .semibold)
      // 색은 그릴 때 정합니다.
      let attributes: [NSAttributedString.Key: Any] = [
        .font: font,
        NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
      ]
      let full = CTLineCreateWithAttributedString(
        NSAttributedString(string: text, attributes: attributes))
      let dots = CTLineCreateWithAttributedString(
        NSAttributedString(string: "…", attributes: attributes))
      let line = CTLineCreateTruncatedLine(full, Double(w * 0.88), .end, dots) ?? full
      caption = (text, line, CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)))
    }
    guard let caption else { return }
    context.saveGState()
    context.setFillColor(dark ? color(Self.ink, 0.8) : white(0.7))
    context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
    context.textPosition = CGPoint(x: (w - caption.width) / 2, y: h * 0.935)
    CTLineDraw(caption.line, context)
    context.restoreGState()
  }
}
