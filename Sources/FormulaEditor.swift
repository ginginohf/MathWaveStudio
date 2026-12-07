import SwiftUI

struct FormulaEditor: NSViewRepresentable {
  @Binding var text: String
  class Coordinator: NSObject, NSTextViewDelegate {
    var binding: Binding<String>
    init(_ value: Binding<String>) { binding = value }
    let regex = try! NSRegularExpression(pattern: #"([a-zA-Z_]\w*)(?=\s*\()|(\d+(?:\.\d+)?)"#)
    func highlight(_ view: NSTextView) {
      guard let layout = view.layoutManager else { return }
      let range = NSRange(location: 0, length: (view.string as NSString).length)
      layout.removeTemporaryAttribute(.foregroundColor, forCharacterRange: range)
      regex.enumerateMatches(in: view.string, range: range) { match, _, _ in
        guard let match else { return }
        layout.addTemporaryAttribute(
          .foregroundColor,
          value: match.range(at: 1).location == NSNotFound
            ? NSColor.systemOrange : NSColor.systemTeal, forCharacterRange: match.range)
      }
    }
    func textDidChange(_ notification: Notification) {
      if let view = notification.object as? NSTextView {
        binding.wrappedValue = view.string
        highlight(view)
      }
    }
  }
  func makeCoordinator() -> Coordinator { Coordinator($text) }
  func makeNSView(context: Context) -> NSScrollView {
    let scroll = NSTextView.scrollableTextView()
    let view = scroll.documentView as! NSTextView
    view.isRichText = false
    view.allowsUndo = true
    view.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
    view.isAutomaticQuoteSubstitutionEnabled = false
    view.isAutomaticDashSubstitutionEnabled = false
    view.isAutomaticSpellingCorrectionEnabled = false
    view.textContainerInset = NSSize(width: 8, height: 8)
    view.delegate = context.coordinator
    return scroll
  }
  func updateNSView(_ scroll: NSScrollView, context: Context) {
    context.coordinator.binding = $text
    guard let view = scroll.documentView as? NSTextView, view.string != text else { return }
    view.string = text
    context.coordinator.highlight(view)
  }
}
