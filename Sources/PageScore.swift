import AppKit
import CoreText

/// Build the text from the page interval only. Playback changes its attributes, never its geometry.
func drawPageScore(
  _ context: CGContext, _ project: Project, _ voices: [Fn], clock: Double,
  playing: Bool, interval: Range<Double>, rect: CGRect, scale: Double, ink: CGColor
) {
  let score = NSMutableAttributedString(string: "")
  func append(_ text: String, highlight: CGColor? = nil) {
    var attributes: [NSAttributedString.Key: Any] = [.foregroundColor: highlight ?? ink]
    if highlight != nil { attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue }
    score.append(NSAttributedString(string: text, attributes: attributes))
  }
  let solo = project.tracks.contains { $0.solo }
  for index in project.tracks.indices where voices.indices.contains(index) {
    let track = project.tracks[index]
    let caption = CaptionExpression.get(track)
    var indices = caption.branches.indices[...]
    if !caption.starts.isEmpty {
      var low = 0
      var high = caption.ends.count
      while low < high {
        let mid = (low + high) / 2
        if caption.ends[mid] <= interval.lowerBound { low = mid + 1 } else { high = mid }
      }
      var end = low
      while end < caption.starts.count && caption.starts[end] < interval.upperBound { end += 1 }
      indices = low..<end
      if indices.isEmpty { continue }
    }
    let hz = pitch(voices[index](clock), project)
    let audible =
      playing && !track.mute && (!solo || track.solo) && track.volume > 0
      && (project.master ?? 1) > 0 && hz.isFinite && hz > 0 && hz < 22000 && caption.gain(clock) > 0
    let tint = rgb(track.color)
    if score.length > 0 { append("\n") }
    append(project.tracks.count == 1 ? "y = " : "y\(index+1) = ")
    if indices.isEmpty {
      append(caption.fallback, highlight: audible ? tint : nil)
      continue
    }
    append("piecewise(")
    var matched = false
    for i in indices {
      if i != indices.first { append(",  ") }
      let active = audible && !matched && caption.branches[i].0(clock) > 0
      if active { matched = true }
      let condition: String
      if !caption.starts.isEmpty {
        func boundary(_ value: Double) -> String {
          let short = String(format: "%.12g", locale: Locale(identifier: "en_US_POSIX"), value)
          if let rounded = Double(short), abs(rounded - value) <= 4 * value.ulp { return short }
          return String(value)
        }
        condition = "\(boundary(caption.starts[i])) ≤ x < \(boundary(caption.ends[i]))"
      } else {
        condition = caption.conditions[i].replacingOccurrences(of: "<=", with: "≤")
      }
      append(condition + ", " + caption.branches[i].1, highlight: active ? tint : nil)
    }
    append(")")
  }
  guard score.length > 0, rect.width > 0, rect.height > 0 else { return }
  let range = NSRange(location: 0, length: score.length)
  let paragraph = NSMutableParagraphStyle()
  paragraph.alignment = .center
  paragraph.lineBreakMode = .byWordWrapping
  score.addAttribute(.paragraphStyle, value: paragraph, range: range)
  let path = CGPath(rect: rect, transform: nil)
  func frame(_ size: Double) -> CTFrame {
    score.addAttribute(
      .font, value: CTFontCreateWithName("TimesNewRomanPSMT" as CFString, size, nil), range: range)
    return CTFramesetterCreateFrame(
      CTFramesetterCreateWithAttributedString(score), CFRange(), path, nil)
  }
  var size = 21 * scale
  var fitted = frame(size)
  while CTFrameGetVisibleStringRange(fitted).length < score.length && size > 0.5 {
    size *= 0.86
    fitted = frame(size)
  }
  context.saveGState()
  context.textMatrix = .identity
  CTFrameDraw(fitted, context)
  context.restoreGState()
}
