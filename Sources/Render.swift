import AppKit
import CoreText

func rgb(_ hex: String) -> CGColor {
  let v = Int(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0x327467
  return CGColor(
    srgbRed: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255,
    blue: CGFloat(v & 255) / 255, alpha: 1)
}
func draw(_ c: CGContext, _ w: Double, _ h: Double, _ p: Project, _ fs: [Fn], _ time: Double) {
  guard time.isFinite, time >= 0, time <= 3600, w > 0, h > 0, (0.01...3600).contains(p.duration)
  else { return }
  let dark = ["Dark Mathematics", "Neon"].contains(p.style)
  let ink = rgb(dark ? "f2f1e8" : "202822")
  let bg = rgb(
    p.background ?? (dark ? "171b21" : p.style == "Vintage Notebook" ? "f6efd9" : "fbfbf7"))
  c.setFillColor(bg)
  c.fill(CGRect(x: 0, y: 0, width: w, height: h))
  let scale = min(w / 620, h / 620)
  let pad = w * 0.085
  let right = w - pad
  let top = h * 0.83
  let paged = p.pagedScore == true
  let bottom = h * (paged ? 0.45 : 0.34)
  func label(
    _ s: String, _ x: Double, _ y: Double, _ pt: Double, _ font: String = "TimesNewRomanPSMT",
    _ color: CGColor? = nil
  ) {
    let at = NSAttributedString(
      string: s,
      attributes: [
        .font: CTFontCreateWithName(font as CFString, pt * scale, nil),
        .foregroundColor: color ?? ink,
      ])
    c.textMatrix = .identity
    c.textPosition = CGPoint(x: x, y: y)
    CTLineDraw(CTLineCreateWithAttributedString(at), c)
  }
  func line(_ x: Double, _ y: Double, _ xx: Double, _ yy: Double) {
    c.move(to: CGPoint(x: x, y: y))
    c.addLine(to: CGPoint(x: xx, y: yy))
    c.strokePath()
  }
  let span =
    !paged && p.camera == "Full Composition" ? p.duration : min(max(0.1, p.window ?? 8), p.duration)
  let pages = max(1, Int(ceil(p.duration / span)))
  let page = min(pages - 1, Int(time / span))
  let start =
    paged
    ? Double(page) * span
    : p.camera == "Moving Camera" ? max(0, min(time - span * 0.42, p.duration - span)) : 0
  func X(_ t: Double) -> Double { pad + (t - start) / span * (right - pad) }
  func Y(_ v: Double) -> Double {
    bottom + (v + max(1, p.range ?? 24)) / (2 * max(1, p.range ?? 24)) * (top - bottom)
  }
  c.setStrokeColor(ink)
  c.setLineWidth(scale)
  let extent = Int(min(256, max(1, p.range ?? 24)))
  let tick = max(1, Int(ceil(Double(extent) / 24)) * 6)
  for i in stride(from: -(extent / tick) * tick, through: extent, by: tick) {
    let y = Y(Double(i))
    c.setAlpha((p.grid ?? true) ? 0.10 : 0)
    line(pad, y, right, y)
    c.setAlpha(1)
    label(String(i), pad - 27 * scale, y - 4 * scale, 12)
  }
  for i in Int(ceil(start))...max(Int(ceil(start)), Int(ceil(start + span)))
  where i % max(1, Int(ceil(span / 10))) == 0 && X(Double(i)) <= right {
    let x = X(Double(i))
    line(x, Y(0) - 3 * scale, x, Y(0) + 3 * scale)
    label(String(i), x + 2 * scale, Y(0) - 17 * scale, 12)
  }
  line(pad, bottom, pad, top + 9 * scale)
  line(pad, top + 9 * scale, pad - 3 * scale, top + 2 * scale)
  line(pad, top + 9 * scale, pad + 3 * scale, top + 2 * scale)
  line(pad, Y(0), right, Y(0))
  line(right, Y(0), right - 7 * scale, Y(0) + 3 * scale)
  line(right, Y(0), right - 7 * scale, Y(0) - 3 * scale)
  label("y", pad - 4 * scale, top + 16 * scale, 19)
  label("x", right + 5 * scale, Y(0), 19)
  if paged {
    label("\(page+1) / \(pages)", w * 0.46, h * 0.91, 23, "HelveticaNeue-Medium")
  } else {
    label(String(p.title.prefix(38)), pad, h * 0.92, 29)
  }
  let visible = p.tracks.indices.filter { !p.tracks[$0].hidden }
  for j in visible where fs.indices.contains(j) {
    let color = ["Neon", "Polyphonic Colors"].contains(p.style) ? rgb(p.tracks[j].color) : ink
    c.saveGState()
    c.clip(
      to: CGRect(
        x: pad - 5 * scale, y: bottom, width: right - pad + 10 * scale, height: top - bottom))
    for future in [true, false] {
      if future && p.drawing == "Progressive Drawing" { continue }
      let lo = future ? max(start, time) : start
      let hi = future ? min(start + span, p.duration) : min(time, start + span)
      guard hi > lo else { continue }
      c.setAlpha(future ? (p.ghost ?? 0.19) : 1)
      c.setLineWidth((p.thickness ?? 1.7) * scale)
      c.setStrokeColor(color)
      var last = Double.nan
      let steps = max(1, Int((hi - lo) / span * min(720, w)))
      for i in 0...steps {
        let t = lo + (hi - lo) * Double(i) / Double(steps)
        let y = fs[j](t * p.tempo / 120)
        if y.isFinite && abs(y) < 100 {
          let pt = CGPoint(x: X(t), y: Y(y))
          if last.isFinite && abs(last - y) < 2 { c.addLine(to: pt) } else { c.move(to: pt) }
        }
        last = y
      }
      c.strokePath()
    }
    let y = fs[j](time * p.tempo / 120)
    if y.isFinite && abs(y) <= (p.range ?? 24) {
      for r in [(p.radius ?? 3.8) * 2.4, p.radius ?? 3.8] {
        c.setAlpha(r > 5 ? 0.16 : 1)
        c.setFillColor(color)
        c.fillEllipse(
          in: CGRect(
            x: X(time) - r * scale, y: Y(y) - r * scale, width: 2 * r * scale, height: 2 * r * scale
          ))
      }
    }
    c.restoreGState()
  }
  c.setAlpha(1)
  if paged {
    drawPageScore(
      c, p, fs, clock: time * p.tempo / 120, playing: time < p.duration,
      interval: (start * p.tempo / 120)..<(min(start + span, p.duration) * p.tempo / 120),
      rect: CGRect(x: pad, y: h * 0.045, width: right - pad, height: h * 0.34), scale: scale,
      ink: ink)
    return
  }
  if (p.formulaMode ?? "Полифония") == "Полифония" {
    let x = time * p.tempo / 120
    let solo = p.tracks.contains { $0.solo }
    var captions = [(String, CGColor)]()
    for k in fs.indices where p.tracks.indices.contains(k) {
      let track = p.tracks[k]
      let hz = pitch(fs[k](x), p)
      guard !track.mute, !solo || track.solo, track.volume > 0, (p.master ?? 1) > 0,
        time < p.duration, hz.isFinite, hz > 0, hz < 22000
      else { continue }
      let caption = CaptionExpression.get(track)
      guard caption.gain(x) > 0 else { continue }
      let rhs = caption.expression(at: x).replacingOccurrences(of: "\n", with: " ")
      captions.append(("\(track.name)   f(x) = \(rhs)", rgb(track.color)))
    }
    guard !captions.isEmpty else { return }
    let columns = max(1, Int(ceil(sqrt(Double(captions.count) * (right - pad) / (h * 0.25 * 13)))))
    let rows = (captions.count + columns - 1) / columns
    let cell = (right - pad) / Double(columns)
    let lineHeight = min(26 * scale, h * 0.25 / Double(rows))
    for (i, item) in captions.enumerated() {
      let fontSize = min(19 * scale, lineHeight * 0.78)
      let font = CTFontCreateWithName("TimesNewRomanPSMT" as CFString, fontSize, nil)
      let line = CTLineCreateWithAttributedString(
        NSAttributedString(string: item.0, attributes: [.font: font, .foregroundColor: item.1]))
      let width = CTLineGetTypographicBounds(line, nil, nil, nil)
      let ratio = min(1, (cell - 4 * scale) / max(1, width))
      c.saveGState()
      c.translateBy(x: pad + Double(i / rows) * cell, y: h * 0.27 - Double(i % rows) * lineHeight)
      c.scaleBy(x: ratio, y: ratio)
      c.textMatrix = .identity
      c.textPosition = .zero
      CTLineDraw(line, c)
      c.restoreGState()
    }
    return
  }
  let j = visible.first ?? 0
  if p.tracks.indices.contains(j) {
    let source = p.tracks[j].formula
    let rows = source.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
    let clock = time * p.tempo / 120
    if p.formulaMode != "Страницы", rows.count > 3,
      rows.first?.contains("piecewise(") == true
    {
      let entries = Array(rows.dropFirst().dropLast())
      var active = 0
      var lo = 0
      var hi = entries.count
      while lo < hi {
        let mid = (lo + hi) / 2
        let first = entries[mid].prefix { $0 != "<" }
        if (Double(first) ?? 0) <= clock { lo = mid + 1 } else { hi = mid }
      }
      active = max(0, lo - 1)
      label(p.tracks[j].name, pad, h * 0.25, 18)
      for row in 0..<3 {
        let i = (active / 3) * 3 + row
        guard i < entries.count else { continue }
        let pair = entries[i].split(separator: ",", maxSplits: 1)
        let text =
          pair.count == 2
          ? "f(x) = " + pair[1].trimmingCharacters(in: CharacterSet(charactersIn: " ,")) + "     "
            + pair[0].replacingOccurrences(of: "<=", with: " ≤ ").replacingOccurrences(
              of: "<", with: " < ") : entries[i]
        c.setAlpha(i == active ? 1 : 0.5)
        label(text, pad, h * 0.20 - Double(row) * 22 * scale, 16, "TimesNewRomanPSMT")
      }
      c.setAlpha(1)
      label("\(active/3+1) / \((entries.count+2)/3)", pad, h * 0.068, 13, "Menlo")
    } else {
      let chars = Array(source.replacingOccurrences(of: "\n", with: " "))
      let width = max(10, Int((right - pad) / (10 * scale)))
      let pages = max(1, (chars.count + width * 3 - 1) / (width * 3))
      let page = min(pages - 1, Int(time / max(0.01, p.duration) * Double(pages)))
      label(p.tracks[j].name, pad, h * 0.25, 18)
      for row in 0..<3 {
        let i = (page * 3 + row) * width
        if i < chars.count {
          label(
            String(chars[i..<min(chars.count, i + width)]), pad,
            h * 0.20 - Double(row) * 21 * scale, 15, "Menlo")
        }
      }
      label("\(page+1) / \(pages)", pad, h * 0.068, 13, "Menlo")
    }
  }
}
func render(
  _ p: Project, _ fs: [Fn], _ url: URL, _ w: Int = 1080, _ h: Int = 1920, _ fps: Int = 60,
  _ progress: ((RenderStep) throws -> Void)? = nil
) throws {
  guard w >= 64, h >= 64, w <= 4096, h <= 4096, w % 2 == 0, h % 2 == 0, (1...120).contains(fps)
  else { throw Fault("Размер кадра или FPS вне диапазона") }
  let beginning = min(p.duration, max(0, p.regionStart ?? 0))
  let end = max(0, min(p.duration, p.regionEnd ?? p.duration))
  let length = end - beginning
  guard length > 0 else { throw Fault("Пустая область экспорта") }
  let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: temp) }
  let wav = temp.appendingPathComponent("audio.wav")
  let movie = temp.appendingPathComponent(url.pathExtension == "mov" ? "output.mov" : "output.mp4")
  try audio(p, fs, wav) { try progress?(.audio($0)) }
  let proc = Process()
  let pipe = Pipe()
  _ = fcntl(pipe.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
  proc.executableURL = URL(fileURLWithPath: "/opt/homebrew/bin/ffmpeg")
  var video: [String] =
    p.codec == "HEVC"
    ? ["-c:v", "libx265", "-pix_fmt", "yuv420p", "-preset", "fast", "-tag:v", "hvc1"]
    : p.codec == "ProRes"
      ? ["-c:v", "prores_ks", "-profile:v", "2", "-pix_fmt", "yuv422p10le"]
      : ["-c:v", "libx264", "-preset", "veryfast", "-crf", "17", "-pix_fmt", "yuv420p"]
  if p.codec != "ProRes" {
    let encoder = p.codec == "HEVC" ? "hevc_videotoolbox" : "h264_videotoolbox"
    let probe = Process()
    probe.executableURL = proc.executableURL
    probe.standardError = FileHandle.nullDevice
    probe.arguments = [
      "-v", "error", "-f", "lavfi", "-i", "color=size=\(w)x\(h):rate=\(fps)", "-frames:v", "1",
      "-c:v", encoder, "-f", "null", "-",
    ]
    try probe.run()
    probe.waitUntilExit()
    if probe.terminationStatus == 0 {
      video = [
        "-c:v", encoder, "-b:v", String(max(4_000_000, w * h * fps / 6)), "-pix_fmt", "yuv420p",
      ]
      if p.codec == "HEVC" { video += ["-tag:v", "hvc1"] }
    }
  }
  proc.arguments =
    [
      "-v", "error", "-f", "rawvideo", "-pix_fmt", "bgra", "-s", "\(w)x\(h)", "-r", "\(fps)", "-i",
      "pipe:0", "-ss", String(beginning), "-t", String(length), "-i", wav.path,
    ] + video + ["-c:a", "aac", "-b:a", "256k", "-movflags", "+faststart", movie.path]
  proc.standardInput = pipe
  try proc.run()
  defer {
    try? pipe.fileHandleForWriting.close()
    if proc.isRunning {
      proc.terminate()
      proc.waitUntilExit()
    }
  }
  var bytes = Data(count: w * h * 4)
  try bytes.withUnsafeMutableBytes { (ptr: UnsafeMutableRawBufferPointer) in
    guard
      let c = CGContext(
        data: ptr.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
          | CGBitmapInfo.byteOrder32Little.rawValue)
    else { throw Fault("Ошибка кадра") }
    let total = Int(ceil(length * Double(fps)))
    for frame in 0..<total {
      try progress?(.encoding(frame, total))
      if p.loadLimit == true { Thread.sleep(forTimeInterval: 0.012) }
      try autoreleasepool {
        draw(c, Double(w), Double(h), p, fs, beginning + Double(frame) / Double(fps))
        try pipe.fileHandleForWriting.write(
          contentsOf: Data(bytesNoCopy: ptr.baseAddress!, count: w * h * 4, deallocator: .none))
      }
    }
  }
  try pipe.fileHandleForWriting.close()
  while proc.isRunning {
    try progress?(.finalizing)
    Thread.sleep(forTimeInterval: 0.04)
  }
  proc.waitUntilExit()
  guard proc.terminationStatus == 0 else { throw Fault("Ошибка кодирования видео") }
  try progress?(.finalizing)
  try Data(contentsOf: movie, options: .mappedIfSafe).write(to: url, options: .atomic)
}

func snapshot(_ p: Project, _ fs: [Fn], _ url: URL, _ w: Int, _ h: Int, _ time: Double) throws {
  guard (64...4096).contains(w), (64...4096).contains(h),
    let c = CGContext(
      data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
  else { throw Fault("Размер кадра") }
  draw(c, Double(w), Double(h), p, fs, time)
  guard let cg = c.makeImage(),
    let data = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
  else { throw Fault("Ошибка PNG") }
  try data.write(to: url, options: .atomic)
}
func encodedAudio(_ p: Project, _ fs: [Fn], _ url: URL) throws {
  let wav = FileManager.default.temporaryDirectory.appendingPathComponent(
    UUID().uuidString + ".wav")
  let out = wav.deletingPathExtension().appendingPathExtension(url.pathExtension)
  defer {
    try? FileManager.default.removeItem(at: wav)
    try? FileManager.default.removeItem(at: out)
  }
  try audio(p, fs, wav)
  let proc = Process()
  proc.executableURL = URL(fileURLWithPath: "/opt/homebrew/bin/ffmpeg")
  proc.arguments = [
    "-v", "error", "-i", wav.path, "-c:a", url.pathExtension == "flac" ? "flac" : "aac", out.path,
  ]
  try proc.run()
  proc.waitUntilExit()
  guard proc.terminationStatus == 0 else { throw Fault("Ошибка аудиокодека") }
  try Data(contentsOf: out, options: .mappedIfSafe).write(to: url, options: .atomic)
}
