import Foundation

/// Resolve the same ordered piecewise branches as the pitch evaluator.
final class CaptionExpression {
  static let cache = NSCache<NSString, CaptionExpression>()
  var branches: [(Fn, String)] = []
  var starts: [Double] = []
  var ends: [Double] = []
  var conditions: [String] = []
  let fallback: String
  let gain: Fn
  static func get(_ track: Track) -> CaptionExpression {
    let key = (track.formula + "\u{0}" + (track.gainFormula ?? "")) as NSString
    if let hit = cache.object(forKey: key) { return hit }
    let item = CaptionExpression(track)
    cache.totalCostLimit = 12_000_000
    cache.setObject(item, forKey: key, cost: key.length * 4)
    return item
  }
  init(_ track: Track) {
    gain = (try? formula(track.gainFormula ?? "1")) ?? { _ in 0 }
    var source = track.formula.trimmingCharacters(in: .whitespacesAndNewlines)
    if let assignment = source.range(of: #"^\w+\s*\(\s*x\s*\)\s*=\s*"#, options: .regularExpression)
    {
      source.removeSubrange(assignment)
    }
    fallback = source
    guard source.hasPrefix("piecewise("), source.last == ")" else { return }
    var depth = 0
    var part = ""
    var args = [String]()
    for ch in source.dropFirst(10).dropLast() {
      if ch == "," && depth == 0 {
        args.append(part)
        part = ""
        continue
      }
      if ch == "(" { depth += 1 }
      if ch == ")" { depth -= 1 }
      part.append(ch)
    }
    args.append(part)
    guard args.count % 2 == 0 else { return }
    var previousEnd = -Double.infinity
    var sorted = true
    for i in stride(from: 0, to: args.count, by: 2) {
      let condition = args[i].trimmingCharacters(in: .whitespacesAndNewlines)
      guard let predicate = try? formula(condition) else {
        branches = []
        starts = []
        return
      }
      conditions.append(condition)
      branches.append((predicate, args[i + 1].trimmingCharacters(in: .whitespacesAndNewlines)))
      let bounds = condition.filter { !$0.isWhitespace }.replacingOccurrences(of: "≤", with: "<=")
        .replacingOccurrences(of: "−", with: "-").components(separatedBy: "<=x<")
      if bounds.count == 2, let a = Double(bounds[0]), let b = Double(bounds[1]), a >= previousEnd,
        b > a
      {
        ends.append(b)
        starts.append(a)
        previousEnd = b
      } else {
        sorted = false
      }
    }
    if !sorted { starts = [] }
  }
  func expression(at x: Double) -> String {
    if !starts.isEmpty {
      var l = 0
      var h = starts.count
      while l < h {
        let m = (l + h) / 2
        if starts[m] <= x { l = m + 1 } else { h = m }
      }
      if l > 0 { return branches[l - 1].1 }
    }
    return branches.first { $0.0(x) > 0 }?.1 ?? fallback
  }
}
