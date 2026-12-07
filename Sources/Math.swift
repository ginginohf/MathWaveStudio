import Foundation

typealias Fn = (Double) -> Double
struct Fault: LocalizedError {
  let message: String
  init(_ message: String) { self.message = message }
  var errorDescription: String? { message }
}
final class Parser {
  let tokens: [String]
  let input: NSString
  let offsets: [Int]
  var names = [String: Fn](), functions = [String: Fn](), argument = "x"
  var i = 0, depth = 0
  var token: String { i < tokens.count ? tokens[i] : "" }
  init(_ source: String) throws {
    let s = source.replacingOccurrences(of: "≤", with: "<=").replacingOccurrences(
      of: "≥", with: ">="
    ).replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: "×", with: "*")
      .replacingOccurrences(of: "·", with: "*")
    let re = try NSRegularExpression(
      pattern: #"(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?|[A-Za-z_]\w*|<=|>=|==|!=|\S"#)
    let ns = s as NSString
    let matches = re.matches(in: s, range: NSRange(location: 0, length: ns.length))
    input = ns
    offsets = matches.map { $0.range.location }
    tokens = matches.map {
      ns.substring(with: $0.range)
    }
    if Array(tokens.prefix(5)).suffix(4).elementsEqual(["(", "x", ")", "="]) { i = 5 }
  }
  func take(_ s: String) -> Bool {
    guard token == s else { return false }
    i += 1
    return true
  }
  func expect(_ s: String) throws { if !take(s) { throw fault(s) } }
  func fault(_ expected: String) -> Fault {
    let pos = i < offsets.count ? offsets[i] : input.length
    let lines = input.substring(to: pos).components(separatedBy: "\n")
    return Fault(
      "Строка \(lines.count), позиция \((lines.last?.count ?? 0)+1): ожидалось \(expected), получено «\(token)»"
    )
  }
  func compile() throws -> Fn {
    let f = try expr(0)
    guard token == "" else { throw fault("конец формулы") }
    return f
  }
  let ranks = [
    "<": 1, ">": 1, "<=": 1, ">=": 1, "==": 1, "!=": 1, "+": 2, "-": 2, "*": 3, "/": 3, "^": 5,
  ]
  func expr(_ level: Int) throws -> Fn {
    depth += 1
    defer { depth -= 1 }
    guard depth < 120 else { throw fault("меньшая вложенность") }
    let name = token
    var f: Fn
    if take("-") {
      let a = try expr(4)
      f = { -a($0) }
    } else if take("+") {
      f = try expr(4)
    } else if take("(") {
      f = try expr(0)
      try expect(")")
    } else if let n = Double(name) {
      i += 1
      f = { _ in n }
    } else if take(argument) {
      f = { $0 }
    } else if let value = names[name] {
      i += 1
      f = value
    } else if take("pi") {
      f = { _ in .pi }
    } else if take("e") {
      f = { _ in exp(1) }
    } else {
      guard !name.isEmpty else { throw fault("выражение") }
      i += 1
      try expect("(")
      var args = [Fn]()
      var spans = [Range<Int>]()
      repeat {
        let begin = i
        args.append(try expr(0))
        spans.append(begin..<i)
      } while take(",")
      try expect(")")
      if name == "piecewise", args.count % 2 == 0 {
        let pairs = stride(from: 0, to: args.count, by: 2).map { (args[$0], args[$0 + 1]) }
        var intervals = [(Double, Double, Fn)]()
        for k in stride(from: 0, to: args.count, by: 2) {
          let parts = Array(tokens[spans[k]])
          guard parts.count == 5, parts[1] == "<=", parts[2] == "x", parts[3] == "<",
            let l = Double(parts[0]), let r = Double(parts[4]), l < r,
            l >= (intervals.last?.1 ?? -Double.infinity)
          else { break }
          intervals.append((l, r, args[k + 1]))
        }
        if intervals.count == pairs.count {
          f = { x in
            var lo = 0
            var hi = intervals.count
            while lo < hi {
              let mid = (lo + hi) / 2
              if intervals[mid].0 <= x { lo = mid + 1 } else { hi = mid }
            }
            guard lo > 0, x < intervals[lo - 1].1 else { return .nan }
            return intervals[lo - 1].2(x)
          }
        } else {
          f = { x in
            for (c, v) in pairs where c(x) > 0 { return v(x) }
            return .nan
          }
        }
      } else if args.count == 1, let op = functions[name] ?? Self.unary[name] {
        let a = args[0]
        f = { op(a($0)) }
      } else if args.count == 2, let op = Self.binary[name] {
        let a = args[0]
        let b = args[1]
        f = { op(a($0), b($0)) }
      } else {
        throw Fault("Неизвестная функция или число аргументов: " + name)
      }
    }
    var previous: Fn?
    var count = 0
    while let r = ranks[token], r >= level {
      count += 1
      guard count < 256 else { throw fault("более короткая цепочка операций") }
      let op = token
      i += 1
      let b = try expr(r + (op == "^" ? 0 : 1))
      let a = f
      if r == 1 {
        let left = previous ?? a
        let chain = previous != nil
        f = { x in
          if chain && a(x) == 0 { return 0 }
          let l = left(x)
          let v = b(x)
          let ok: Bool
          switch op {
          case "<": ok = l < v
          case ">": ok = l > v
          case "<=": ok = l <= v
          case ">=": ok = l >= v
          case "!=": ok = l != v
          default: ok = l == v
          }
          return ok ? 1 : 0
        }
        previous = b
      } else {
        let action = Self.binary[op]!
        f = { action(a($0), b($0)) }
      }
    }
    return f
  }
  static let unary: [String: (Double) -> Double] = [
    "sin": sin, "cos": cos, "tan": tan, "exp": exp, "ln": log, "log": log10, "sqrt": sqrt,
    "abs": abs, "floor": floor, "ceil": ceil, "round": round,
  ]
  static let binary: [String: (Double, Double) -> Double] = [
    "+": (+), "-": (-), "*": (*), "/": (/), "^": pow, "min": min, "max": max, "mod": fmod,
  ]
}

// Definitions precede the final expression and can only reference earlier definitions.
func formula(_ source: String) throws -> Fn {
  let parts = source.components(separatedBy: ";")
  var names = [String: Fn]()
  var functions = [String: Fn]()
  for statement in parts.dropLast() {
    let fields = statement.split(separator: "=", maxSplits: 1)
    guard fields.count == 2 else { throw Fault("Ожидалось определение через =") }
    let lhs = fields[0].trimmingCharacters(in: .whitespacesAndNewlines)
    let parser = try Parser(String(fields[1]))
    parser.names = names
    parser.functions = functions
    if let m = lhs.wholeMatch(of: /([A-Za-z_]\w*)\(([A-Za-z_]\w*)\)/) {
      parser.argument = String(m.2)
      functions[String(m.1)] = try parser.compile()
    } else {
      guard lhs.wholeMatch(of: /[A-Za-z_]\w*/) != nil else {
        throw Fault("Некорректное имя переменной")
      }
      let value = try parser.compile()(0)
      names[lhs] = { _ in value }
    }
    guard names.count + functions.count <= 64 else { throw Fault("Лимит определений: 64") }
  }
  let parser = try Parser(parts.last ?? "")
  parser.names = names
  parser.functions = functions
  return try parser.compile()
}
