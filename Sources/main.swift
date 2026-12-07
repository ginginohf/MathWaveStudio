import AVFoundation
import AppKit
import SwiftUI

let args = Array(CommandLine.arguments.dropFirst())
if args.first == "inspect-editor", args.count == 2 {
  let app = NSApplication.shared
  app.setActivationPolicy(.accessory)
  let view = NSHostingView(rootView: Studio())
  let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 1180, height: 840), styleMask: [.titled, .resizable],
    backing: .buffered, defer: false)
  window.contentView = view
  window.orderFront(nil)
  RunLoop.main.run(until: Date().addingTimeInterval(0.7))
  view.layoutSubtreeIfNeeded()
  guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { exit(1) }
  view.cacheDisplay(in: view.bounds, to: rep)
  try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[1]))
} else if args.isEmpty && !CommandLine.arguments[0].hasSuffix("mathwave-cli") {
  StudioApp.main()
} else {
  do {
    guard args.count >= 2 else {
      throw Fault(
        "mathwave-cli validate|import-midi|render|export-audio|export-formulas FILE [--output FILE]"
      )
    }
    func opt(_ key: String) -> String? {
      guard let i = args.firstIndex(of: key), i + 1 < args.count else { return nil }
      return args[i + 1]
    }
    let input = URL(fileURLWithPath: args[1])
    let p = try (args[0] == "import-midi" ? midi(input) : Project.load(input))
    let fs = try p.compiled()
    if args[0] == "validate" {
      print("OK · \(p.tracks.count) · \(p.duration) s")
    } else {
      guard let out = opt("--output") else { throw Fault("--output FILE") }
      let u = URL(fileURLWithPath: out)
      switch args[0] {
      case "import-midi": try p.save(u)
      case "export-audio":
        if ["m4a", "flac"].contains(u.pathExtension) {
          try encodedAudio(p, fs, u)
        } else {
          try audio(p, fs, u)
        }
      case "export-midi": try writeMIDI(p, fs, u)
      case "snapshot": try snapshot(p, fs, u, 1080, 1920, Double(opt("--time") ?? "") ?? 0)
      case "render":
        try render(
          p, fs, u, Int(opt("--width") ?? "") ?? p.exportWidth ?? 1080,
          Int(opt("--height") ?? "") ?? p.exportHeight ?? 1920,
          Int(opt("--fps") ?? "") ?? p.exportFPS ?? 60)
      case "export-formulas":
        try p.tracks.map(\.formula).joined(separator: "\n\n").write(
          to: u, atomically: true, encoding: .utf8)
      default: throw Fault("Неизвестная команда")
      }
    }
  } catch {
    FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
    exit(1)
  }
}
