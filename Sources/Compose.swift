import Foundation

let genres = [
  "Классика", "Ретро", "Электроника", "Синтвейв", "Чиптюн", "Джаз", "Эмбиент", "Кино", "Шкатулка",
]
func compose(
  _ genre: Int, _ seed: Int, _ length: Double, _ tempo: Double, _ voices: Int, _ key: Int,
  _ melody: Int = 2, _ harmony: Int = 2, _ mood: String = "Светлое", _ lead: String = "Авто",
  _ vibrato: Double = 0
) -> Project {
  var p = Project()
  p.title = genres[genre] + " · " + String(seed)
  p.tempo = tempo
  p.duration = length
  p.tracks = []
  var state = UInt64(bitPattern: Int64(seed))
  func pick(_ n: Int) -> Int {
    state = state &* 6_364_136_223_846_793_005 &+ 1
    return Int(state >> 32) % n
  }
  let minor = mood == "Задумчивое" || genre == 5 || genre == 7
  let scale = [0, 2, minor ? 3 : 4, 5, 7, 9, genre == 5 ? 10 : 11]
  func note(_ degree: Int) -> Int { key - 9 + 12 * (degree / 7) + scale[degree % 7] }
  let motif = [0, 2, 4, 2, 1, 0, 2, 4]
  let palette = ["257c70", "9a6143", "686ba8", "aa8053", "47748a", "824957"]
  let leads = [0, 3, 1, 13, 4, 1, 12, 7, 5]
  let progression =
    harmony == 1
    ? [0, 0, 3, 4, 0, 0, 4, 0]
    : harmony == 3 ? [0, 5, 1, 4, 2, 3, 4, 0] : [0, 5, 3, 4, 0, 3, 4, 0]
  for j in 0..<voices {
    var t = Track()
    t.name = ["Тема", "Бас", "Гармония", "Арпеджио", "Пульс", "Ответ"][j % 6]
    t.color = "#" + palette[j % 6]
    t.instrument = presets[[leads[genre], 10, genre == 6 ? 12 : 6, 5, 14, 7][j % 6]]
    if j == 0, lead != "Авто" { t.instrument = lead }
    t.vibrato = vibrato
    t.volume = j == 0 ? 0.75 : 0.36
    t.pan = [0, -0.15, 0.32, -0.38, 0, 0.45][j % 6]
    var pairs = [String]()
    var x = 0.0
    var step = 0
    while x < length * tempo / 120 {
      let bar = Int(x / 2)
      let root = progression[bar % 8]
      let q = step % 8
      let d: Double
      let y: Int
      switch j % 6 {
      case 0:
        d =
          (genre == 6 ? 1 : melody == 1 ? 0.5 : melody == 3 ? 0.125 : 0.25)
          * (q == 7 ? 2 : q % 3 == 0 ? 2 : 1)
        y = note(root + motif[(q + genre) % 8] + (bar % 4 == 2 ? pick(2) : 0))
      case 1:
        d = 1
        y = note(root) - 12
      case 2:
        d = 2
        y = note(root + 2)
      case 3:
        d = 0.25
        y = note(root + [0, 2, 4, 7][q % 4])
      case 4:
        d = 0.5
        y = -24
      default:
        d = 0.75
        y = note(root + 4) + 12
      }
      let b = min(x + d * (j % 6 == 4 ? 0.24 : 0.93), length * tempo / 120)
      pairs.append(String(format: "%.4f<=x<%.4f,%d", x, b, y))
      x += d
      step += 1
    }
    t.formula = "piecewise(\n" + pairs.joined(separator: ",\n") + "\n)"
    p.tracks.append(t)
  }
  return p
}
