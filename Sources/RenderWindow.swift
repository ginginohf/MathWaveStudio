import AppKit

enum RenderStep {
  case audio(Double)
  case encoding(Int, Int)
  case finalizing
  var fraction: Double {
    switch self {
    case .audio(let fraction): return 0.1 * fraction
    case .encoding(let frame, let total): return 0.1 + 0.88 * Double(frame) / Double(total)
    case .finalizing: return 0.98
    }
  }
  var title: String {
    switch self {
    case .audio: return "Синтез звука"
    case .encoding(let frame, let total): return "Кодирование видео · кадр \(frame) из \(total)"
    case .finalizing: return "Сохранение видео"
    }
  }
}

final class RenderWindow: NSObject {
  let panel = NSPanel(
    contentRect: NSRect(x: 0, y: 0, width: 480, height: 205), styleMask: [.titled],
    backing: .buffered, defer: false)
  let cancellation = Progress(totalUnitCount: 1)
  let phase = NSTextField(labelWithString: "Синтез звука")
  let percent = NSTextField(labelWithString: "0 %")
  let estimate = NSTextField(labelWithString: "Оценка времени…")
  let bar = NSProgressIndicator()
  let action = NSButton(title: "Отменить", target: nil, action: nil)
  let startTime = ProcessInfo.processInfo.systemUptime
  var finished = false
  init(destination: URL, format: String) {
    super.init()
    panel.title = "Экспорт видео"
    panel.hidesOnDeactivate = false
    panel.isReleasedWhenClosed = false
    let name = NSTextField(labelWithString: destination.lastPathComponent)
    name.font = .boldSystemFont(ofSize: 16)
    name.lineBreakMode = .byTruncatingMiddle
    let settings = NSTextField(labelWithString: format)
    settings.textColor = .secondaryLabelColor
    estimate.textColor = .secondaryLabelColor
    percent.alignment = .right
    percent.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
    bar.isIndeterminate = false
    bar.minValue = 0
    bar.maxValue = 1
    bar.style = .bar
    action.target = self
    action.action = #selector(pressed)
    let views: [(NSView, NSRect)] = [
      (name, NSRect(x: 24, y: 157, width: 432, height: 25)),
      (settings, NSRect(x: 24, y: 132, width: 432, height: 20)),
      (phase, NSRect(x: 24, y: 94, width: 370, height: 22)),
      (percent, NSRect(x: 392, y: 94, width: 64, height: 22)),
      (bar, NSRect(x: 24, y: 73, width: 432, height: 15)),
      (estimate, NSRect(x: 24, y: 25, width: 305, height: 24)),
      (action, NSRect(x: 342, y: 16, width: 118, height: 35)),
    ]
    for (view, frame) in views {
      view.frame = frame
      panel.contentView?.addSubview(view)
    }
    panel.center()
    panel.makeKeyAndOrderFront(nil)
  }
  @objc func pressed() {
    if finished {
      panel.close()
      return
    }
    cancellation.cancel()
    phase.stringValue = "Отмена экспорта…"
    action.isEnabled = false
  }
  func update(_ step: RenderStep) {
    guard !finished && !cancellation.isCancelled else { return }
    let fraction = step.fraction
    phase.stringValue = step.title
    bar.doubleValue = fraction
    percent.stringValue = "\(Int(fraction*100)) %"
    if case .encoding(let frame, let total) = step, frame > 0 {
      if encodingStarted == nil { encodingStarted = (ProcessInfo.processInfo.systemUptime, frame) }
      if let (start, first) = encodingStarted, frame > first {
        let seconds = Int(
          (ProcessInfo.processInfo.systemUptime - start) * Double(total - frame)
            / Double(frame - first))
        estimate.stringValue = String(format: "Осталось ≈ %d:%02d", seconds / 60, seconds % 60)
      }
    } else if case .finalizing = step {
      estimate.stringValue = "Завершение…"
    }
  }
  private var encodingStarted: (Double, Int)?
  func finish(_ error: Error?) {
    finished = true
    if let error {
      phase.stringValue = cancellation.isCancelled ? "Экспорт отменён" : "Ошибка экспорта"
      estimate.stringValue = error.localizedDescription
      estimate.toolTip = error.localizedDescription
    } else {
      bar.doubleValue = 1
      percent.stringValue = "100 %"
      phase.stringValue = "Видео сохранено"
      estimate.stringValue = String(
        format: "Прошло %.1f с", ProcessInfo.processInfo.systemUptime - startTime)
    }
    action.title = "Закрыть"
    action.isEnabled = true
  }
}
