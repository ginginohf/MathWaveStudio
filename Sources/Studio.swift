import AVFoundation
import Combine
import SwiftUI
import UniformTypeIdentifiers

struct Plot: NSViewRepresentable {
  let p: Project, fs: [Fn], t: Double
  final class Surface: NSView {
    var scene: (Project, [Fn], Double)?
    override func draw(_ dirtyRect: NSRect) {
      if let (p, f, t) = scene, let c = NSGraphicsContext.current?.cgContext {
        drawScene(c, bounds, p, f, t)
      }
    }
  }
  func makeNSView(context: Context) -> Surface { Surface() }
  func updateNSView(_ v: Surface, context: Context) {
    v.scene = (p, fs, t)
    v.needsDisplay = true
  }
}
func drawScene(_ c: CGContext, _ b: CGRect, _ p: Project, _ fs: [Fn], _ t: Double) {
  draw(c, b.width, b.height, p, fs, t)
}
typealias LocalState<Value> = SwiftUI.State<Value>
struct Studio: View {
  @LocalState var p = Project()
  @LocalState var sel = 0
  @LocalState var fs: [Fn] = []
  @LocalState var t = 0.0
  @LocalState var status = ""
  @LocalState var busy = false
  @LocalState var loop = false
  @LocalState var preview = false
  @LocalState var player: AVAudioPlayer?
  @LocalState var url: URL?
  @LocalState var backward = [Project]()
  @LocalState var forward = [Project]()
  @LocalState var restoring = false
  @LocalState var rev = 0
  @LocalState var generating = false
  @LocalState var melody = 2
  @LocalState var harmony = 2
  @LocalState var mood = "Светлое"
  @LocalState var lead = "Авто"
  @LocalState var genVibrato = 0.0
  @LocalState var genre = 0
  @LocalState var seed = 41
  @LocalState var voices = 3
  @LocalState var key = 0
  @LocalState var midiSettings = false
  @LocalState var midiOptions = ImportOptions()
  @LocalState var visual = false
  @LocalState var speed = 1.0
  @LocalState var renderWindow: RenderWindow?
  @LocalState var advanced = false
  @LocalState var width = 1080
  @LocalState var height = 1920
  @LocalState var fps = 60
  let timer = Timer.publish(every: 1 / 30, on: .main, in: .common).autoconnect()
  var recovery: URL {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("MathWave Studio/Recovery.mathwave")
  }
  func check() {
    do {
      fs = try p.compiled()
      status = ""
    } catch {
      fs = []
      status = error.localizedDescription
    }
  }
  func stop() {
    player?.stop()
    player = nil
  }
  func history(_ undo: Bool) {
    if undo {
      guard let prior = backward.popLast() else { return }
      forward.append(p)
      restoring = true
      p = prior
    } else {
      guard let next = forward.popLast() else { return }
      backward.append(p)
      restoring = true
      p = next
    }
    sel = max(0, min(sel, p.tracks.count - 1))
  }
  var startTime: Double { max(0, min(p.duration, p.regionStart ?? 0)) }
  var endTime: Double { min(p.duration, p.regionEnd ?? p.duration) }
  var playTime: Double { t >= endTime || t < startTime ? startTime : t }
  func adopt(_ a: Project, _ file: URL?) {
    stop()
    restoring = true
    backward = []
    forward = []
    p = a
    sel = 0
    t = 0
    width = a.exportWidth ?? 1080
    height = a.exportHeight ?? 1920
    fps = a.exportFPS ?? 60
    url = file
    check()
  }
  func open(_ file: URL) {
    do {
      if ["mid", "midi"].contains(file.pathExtension.lowercased()) {
        var options = midiOptions
        options.range = max(1, p.range ?? 24)
        adopt(try midi(file, options), nil)
      } else {
        adopt(try Project.load(file), file)
      }
    } catch { status = error.localizedDescription }
  }
  func save(_ ext: String) -> URL? {
    let d = NSSavePanel()
    d.nameFieldStringValue = p.title + "." + ext
    return d.runModal() == .OK ? d.url : nil
  }
  func task(_ body: @escaping () throws -> Void, _ done: @escaping () throws -> Void = {}) {
    busy = true
    status = "Обработка…"
    DispatchQueue.global(qos: .userInitiated).async {
      do {
        try body()
        DispatchQueue.main.async {
          busy = false
          do {
            try done()
            status = ""
          } catch { status = error.localizedDescription }
        }
      } catch {
        DispatchQueue.main.async {
          busy = false
          status = error.localizedDescription
        }
      }
    }
  }
  func play() {
    if let player {
      if player.isPlaying {
        player.pause()
      } else {
        player.currentTime = playTime
        player.play()
      }
      return
    }
    let a = p
    let f = fs
    let r = rev
    let temp = FileManager.default.temporaryDirectory.appendingPathComponent(
      UUID().uuidString + ".wav")
    task(
      { try audio(a, f, temp) },
      {
        defer { try? FileManager.default.removeItem(at: temp) }
        guard r == rev else { return }
        let sound = try AVAudioPlayer(contentsOf: temp)
        sound.enableRate = true
        sound.rate = Float(speed)
        sound.currentTime = playTime
        sound.numberOfLoops = loop ? -1 : 0
        player = sound
        sound.play()
      })
  }
  var body: some View {
    VStack(spacing: 0) {
      if !preview {
        HStack {
          Menu("Проект") {
            Button("Сгенерировать…") { generating = true }
            Button("Копировать все функции") {
              NSPasteboard.general.clearContents()
              NSPasteboard.general.setString(
                p.tracks.map(\.formula).joined(separator: "\n\n"), forType: .string)
            }
            Button("Отменить правку") { history(true) }.disabled(backward.isEmpty)
            Button("Повторить правку") { history(false) }.disabled(forward.isEmpty)
            Button("Новый") { adopt(Project(), nil) }.keyboardShortcut("n")
            Button("Параметры MIDI…") { midiSettings = true }
            Button("Открыть проект или MIDI…") {
              let d = NSOpenPanel()
              if d.runModal() == .OK, let u = d.url { open(u) }
            }.keyboardShortcut("o")
            Button("Сохранить") {
              if let u = url ?? save("mathwave") {
                do {
                  try p.save(u)
                  url = u
                } catch { status = error.localizedDescription }
              }
            }.keyboardShortcut("s")
            Menu("Примеры") {
              ForEach(
                (Bundle.main.urls(forResourcesWithExtension: "mathwave", subdirectory: "Demos")
                  ?? []).sorted { $0.path < $1.path }, id: \.self
              ) { u in
                Button(u.deletingPathExtension().lastPathComponent) {
                  open(u)
                  url = nil
                }
              }
            }
          }
          TextField("Название", text: $p.title).textFieldStyle(.plain).font(.headline)
          Menu("Экспорт") {
            Button("Отдельные WAV-дорожки…") {
              let dialog = NSOpenPanel()
              dialog.canChooseDirectories = true
              dialog.canChooseFiles = false
              if dialog.runModal() == .OK, let parent = dialog.url {
                let project = p
                task({
                  let folder = parent.appendingPathComponent(
                    "MathWave-" + UUID().uuidString.prefix(8))
                  try FileManager.default.createDirectory(
                    at: folder, withIntermediateDirectories: false)
                  for (index, var tr) in project.tracks.enumerated() {
                    var one = project
                    tr.mute = false
                    tr.solo = false
                    one.tracks = [tr]
                    try audio(
                      one, try one.compiled(), folder.appendingPathComponent("Track-\(index+1).wav")
                    )
                  }
                })
              }
            }
            ForEach(["mp4", "wav", "m4a", "flac", "mid", "png", "txt", "json"], id: \.self) { ext in
              Button(ext.uppercased() + "…") {
                guard let u = save(ext == "mp4" && p.codec == "ProRes" ? "mov" : ext) else {
                  return
                }
                let a = p
                let f = fs
                let w = width
                let h = height
                let rate = fps
                if ext == "mp4" {
                  renderWindow?.panel.close()
                  let window = RenderWindow(
                    destination: u, format: "\(a.codec ?? "H.264") · \(w) × \(h) · \(rate) FPS")
                  renderWindow = window
                  task(
                    {
                      do {
                        var lastUpdate = -Double.infinity
                        try render(a, f, u, w, h, rate) { step in
                          if window.cancellation.isCancelled { throw Fault("Экспорт отменён") }
                          let now = ProcessInfo.processInfo.systemUptime
                          if now - lastUpdate >= 0.1 {
                            lastUpdate = now
                            DispatchQueue.main.async { window.update(step) }
                          }
                        }
                      } catch {
                        DispatchQueue.main.async { window.finish(error) }
                        throw error
                      }
                    },
                    {
                      window.finish(nil)
                      NSWorkspace.shared.activateFileViewerSelecting([u])
                    })
                  return
                }
                task(
                  {
                    switch ext {
                    case "wav": try audio(a, f, u)
                    case "m4a", "flac": try encodedAudio(a, f, u)
                    case "mid": try writeMIDI(a, f, u)
                    case "png": try snapshot(a, f, u, w, h, t)
                    case "json": try a.save(u)
                    default:
                      try a.tracks.map(\.formula).joined(separator: "\n\n").write(
                        to: u, atomically: true, encoding: .utf8)
                    }
                  }, { NSWorkspace.shared.activateFileViewerSelecting([u]) })
              }
            }
          }.disabled(fs.isEmpty || busy)
        }.padding()
        Divider()
      }
      HStack(spacing: 0) {
        if !preview {
          VStack(alignment: .leading) {
            Text("Дорожки").font(.headline)
            List(selection: Binding<Int?>(get: { sel }, set: { if let v = $0 { sel = v } })) {
              ForEach(p.tracks.indices, id: \.self) { j in
                HStack {
                  Circle().fill(Color(cgColor: rgb(p.tracks[j].color))).frame(width: 9, height: 9)
                  Text(p.tracks[j].name)
                }.tag(j)
              }
            }
            HStack {
              Button("+") {
                var track = Track()
                track.color = p.nextTrackColor()
                p.tracks.append(track)
                sel = p.tracks.count - 1
              }
              Button("Копия") {
                if p.tracks.indices.contains(sel) {
                  var track = p.tracks[sel]
                  track.color = p.nextTrackColor()
                  p.tracks.append(track)
                  sel = p.tracks.count - 1
                }
              }
              Button("−") {
                if p.tracks.count > 1 {
                  let old = sel
                  sel = 0
                  p.tracks.remove(at: old)
                }
              }
            }
            if p.tracks.indices.contains(sel) {
              TextField("Название", text: $p.tracks[sel].name)
              Picker("Тембр", selection: $p.tracks[sel].instrument) {
                ForEach(presets, id: \.self) { Text($0) }
              }
              Menu("Тембр всех дорожек") {
                ForEach(presets, id: \.self) { instrument in
                  Button(instrument) { p.setInstrumentForAllTracks(instrument) }
                }
              }
              Text("Громкость")
              Slider(value: $p.tracks[sel].volume, in: 0...1)
              Text("Панорама")
              Slider(value: $p.tracks[sel].pan, in: -1...1)
              ColorPicker(
                "Цвет",
                selection: Binding(
                  get: { Color(cgColor: rgb(p.tracks[sel].color)) },
                  set: { v in
                    if let c = NSColor(v).usingColorSpace(.sRGB) {
                      p.tracks[sel].color = String(
                        format: "#%02x%02x%02x", Int(c.redComponent * 255),
                        Int(c.greenComponent * 255), Int(c.blueComponent * 255))
                    }
                  }))
              Picker(
                "Генератор",
                selection: Binding(
                  get: { p.tracks[sel].waveform ?? "Preset" }, set: { p.tracks[sel].waveform = $0 })
              ) {
                ForEach(["Preset", "Sine", "Triangle", "Saw", "Square"], id: \.self) { Text($0) }
              }
              Button("Синтез и эффекты…") { advanced = true }
              Toggle("Mute", isOn: $p.tracks[sel].mute)
              Toggle("Solo", isOn: $p.tracks[sel].solo)
              Toggle("Скрыть график", isOn: $p.tracks[sel].hidden)
            }
          }.padding().frame(width: 235)
          Divider()
        }
        VStack {
          Plot(p: p, fs: fs, t: t).aspectRatio(
            CGFloat(width) / CGFloat(max(1, height)), contentMode: .fit
          ).frame(maxWidth: .infinity, maxHeight: .infinity)
          if !preview, p.tracks.indices.contains(sel) {
            FormulaEditor(text: $p.tracks[sel].formula).id(sel)
              .frame(height: 82).border(.quaternary)
          }
        }
        if !preview {
          Divider()
          VStack(alignment: .leading, spacing: 14) {
            Text("Композиция").font(.headline)
            field("Длительность, с", $p.duration)
            field("Темп, BPM", $p.tempo)
            field("База, Гц", $p.base)
            field("Транспозиция", $p.transpose)
            Picker("Стиль", selection: $p.style) { ForEach(styles, id: \.self) { Text($0) } }
            Toggle(
              "График по страницам",
              isOn: Binding(get: { p.pagedScore ?? false }, set: { p.pagedScore = $0 }))
            if p.pagedScore == true {
              adjust("Секунд на страницу", \.window, 8)
            } else {
              Picker("Камера", selection: $p.camera) {
                ForEach(["Moving Camera", "Fixed Camera", "Full Composition"], id: \.self) {
                  Text($0)
                }
              }
            }
            Picker("Линии", selection: $p.drawing) {
              ForEach(["Ghost Preview", "Progressive Drawing"], id: \.self) { Text($0) }
            }
            Divider()
            Button("График и область экспорта…") { visual = true }
            Text("Видео").font(.headline)
            HStack {
              TextField("Ширина", value: $width, format: .number.grouping(.never))
              Text("×")
              TextField("Высота", value: $height, format: .number.grouping(.never))
            }
            Picker("Кодек", selection: Binding(get: { p.codec ?? "H.264" }, set: { p.codec = $0 }))
            { ForEach(["H.264", "HEVC", "ProRes"], id: \.self) { Text($0) } }
            Picker("FPS", selection: $fps) {
              ForEach([24, 30, 60, 120], id: \.self) { Text(String($0)) }
            }
            Spacer()
          }.padding().frame(width: 230)
        }
      }
      if !preview {
        Divider()
        HStack {
          Button("⏮") {
            t = 0
            player?.currentTime = 0
          }
          Button(player?.isPlaying == true ? "Пауза" : "Играть") { play() }.keyboardShortcut(
            .space, modifiers: []
          ).disabled(fs.isEmpty || busy)
          Button("Стоп") {
            stop()
            t = 0
          }
          Slider(
            value: Binding(
              get: { t },
              set: {
                t = $0
                player?.currentTime = $0
              }), in: 0...max(0.01, p.duration))
          Text(String(format: "%.2f с", t)).monospacedDigit()
          Toggle("Цикл", isOn: $loop)
          Picker("Скорость", selection: $speed) {
            ForEach([0.5, 1.0, 1.5, 2.0], id: \.self) { Text(String(format: "%.1f×", $0)) }
          }.labelsHidden().frame(width: 70)
          Button(preview ? "Редактор" : "Просмотр") {
            preview.toggle()
            NSApp.keyWindow?.toggleFullScreen(nil)
          }
        }.padding()
      }
      if !status.isEmpty { Text(status).textSelection(.enabled).padding(5) }
    }.frame(minWidth: 900, minHeight: 590).onAppear {
      if let recovered = try? Project.load(recovery) { adopt(recovered, nil) } else { check() }
    }
    .onExitCommand {
      if preview {
        preview = false
        if NSApp.keyWindow?.styleMask.contains(.fullScreen) == true {
          NSApp.keyWindow?.toggleFullScreen(nil)
        }
      }
    }
    .onOpenURL { open($0) }
    .onChange(of: p) { before, after in
      if restoring {
        restoring = false
      } else {
        backward.append(before)
        if backward.count > 50 { backward.removeFirst() }
        forward = []
      }
      rev += 1
      stop()
      check()
      if !fs.isEmpty {
        try? FileManager.default.createDirectory(
          at: recovery.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? p.save(recovery)
      }
    }
    .sheet(isPresented: $generating) {
      VStack(alignment: .leading, spacing: 16) {
        Text("Новая композиция").font(.title2)
        Picker("Жанр", selection: $genre) {
          ForEach(genres.indices, id: \.self) { Text(genres[$0]) }
        }
        Stepper("Голоса · " + String(voices), value: $voices, in: 1...12)
        Stepper("Тоника MIDI · " + String(60 + key), value: $key, in: 0...11)
        TextField("Seed", value: $seed, format: .number)
        Stepper("Сложность мелодии · " + String(melody), value: $melody, in: 1...3)
        Stepper("Сложность гармонии · " + String(harmony), value: $harmony, in: 1...3)
        Picker("Настроение", selection: $mood) {
          ForEach(["Светлое", "Задумчивое"], id: \.self) { Text($0) }
        }
        Picker("Ведущий тембр", selection: $lead) {
          ForEach(["Авто"] + presets, id: \.self) { Text($0) }
        }
        Text("Вибрато")
        Slider(value: $genVibrato, in: 0...1)
        field("Длительность, с", $p.duration)
        field("Темп, BPM", $p.tempo)
        HStack {
          Button("Отмена") { generating = false }
          Button("Создать") {
            adopt(
              compose(
                genre, seed, max(1, min(240, p.duration)), max(20, min(300, p.tempo)), voices, key,
                melody, harmony, mood, lead, genVibrato),
              nil)
            generating = false
          }
        }
      }.padding(24).frame(width: 360)
    }
    .sheet(isPresented: $midiSettings) {
      VStack(alignment: .leading, spacing: 12) {
        Text("Преобразование MIDI").font(.headline)
        Picker("Тембр всех дорожек", selection: $midiOptions.instrument) {
          Text("Из MIDI-файла").tag(String?.none)
          ForEach(presets, id: \.self) { Text($0).tag(Optional($0)) }
        }
        Toggle("Переносить ноты в диапазон по октавам", isOn: $midiOptions.foldOctaves)
        Toggle("Включать ударные вне карты General MIDI", isOn: $midiOptions.includeExtendedDrums)
        Toggle("Мягкая атака", isOn: $midiOptions.attack)
        Toggle("Экспоненциальный изгиб", isOn: $midiOptions.bend)
        Toggle("Вибрато", isOn: $midiOptions.vibrato)
        Toggle("Портаменто", isOn: $midiOptions.glide)
        Toggle("Микроотклонения", isOn: $midiOptions.humanize)
        Text("Интенсивность")
        Slider(value: $midiOptions.amount, in: 0...1)
        Button("Точное соответствие") {
          midiOptions = ImportOptions()
          midiOptions.foldOctaves = false
        }
        Button("Готово") { midiSettings = false }
      }.padding(24).frame(width: 340)
    }
    .sheet(isPresented: $visual) {
      VStack(alignment: .leading, spacing: 10) {
        Picker(
          "Формулы",
          selection: Binding(get: { p.formulaMode ?? "Полифония" }, set: { p.formulaMode = $0 })
        ) { ForEach(["Сегменты", "Страницы", "Полифония"], id: \.self) { Text($0) } }
        adjust("Окно камеры, с", \.window, 8)
        Button("Подобрать масштаб по высоте") {
          var peak = 1.0
          for f in fs {
            for i in 0...512 {
              let y = f(p.duration * Double(i) / 512 * p.tempo / 120)
              if y.isFinite { peak = max(peak, abs(y)) }
            }
          }
          p.range = min(128, ceil(peak / 6) * 6 + 3)
        }
        adjust("Диапазон ± полутонов", \.range, 24)
        adjust("Толщина кривой", \.thickness, 1.7)
        adjust("Радиус точки", \.radius, 3.8)
        adjust("Прозрачность будущей линии", \.ghost, 0.19)
        adjust("Мастер-громкость", \.master, 1)
        adjust("Начало экспорта, с", \.regionStart, 0)
        adjust("Конец экспорта, с", \.regionEnd, p.duration)
        Toggle("Сетка", isOn: Binding(get: { p.grid ?? true }, set: { p.grid = $0 }))
        Toggle(
          "Снизить нагрузку при экспорте",
          isOn: Binding(get: { p.loadLimit ?? false }, set: { p.loadLimit = $0 }))
        Button("Готово") { visual = false }
      }.frame(width: 360).padding(24)
    }
    .onChange(of: speed) { player?.rate = Float($0) }
    .onChange(of: width) { p.exportWidth = $0 }.onChange(of: height) { p.exportHeight = $0 }
    .onChange(of: fps) { p.exportFPS = $0 }
    .sheet(isPresented: $advanced) {
      ScrollView {
        VStack(alignment: .leading, spacing: 10) {
          if p.tracks.indices.contains(sel) {
            param("Атака, с", \.attack, 0.006, 0.001...2)
            param("Спад, с", \.decay, 0.4, 0.01...5)
            param("Сустейн", \.sustain, 0, 0...1)
            param("Затухание, с", \.release, 0.007, 0.001...2)
            param("Вибрато, полутоны", \.vibrato, 0, 0...2)
            param("Портаменто, с", \.glide, 0, 0...1)
            param("ФНЧ, Гц", \.lowpass, 22000, 20...22000)
            param("ФВЧ, Гц", \.highpass, 0, 0...8000)
            param("Delay", \.echo, 0, 0...0.8)
            param("Реверберация", \.reverb, 0, 0...0.75)
          }
          Button("Готово") { advanced = false }
        }.padding()
      }.frame(width: 380, height: 480)
    }
    .onChange(of: loop) { v in player?.numberOfLoops = v ? -1 : 0 }
    .onReceive(timer) { _ in
      if let player, player.isPlaying {
        t = player.currentTime
        if t >= endTime {
          if loop {
            player.currentTime = startTime
            t = startTime
          } else {
            player.pause()
            t = endTime
          }
        } else if loop && t < startTime {
          player.currentTime = startTime
        }
      }
    }
    .onDrop(of: [UTType.fileURL], isTargeted: nil) { providers in
      guard let first = providers.first else { return false }
      first.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
        if let data, let u = URL(dataRepresentation: data, relativeTo: nil) {
          DispatchQueue.main.async { open(u) }
        }
      }
      return true
    }
  }
  func adjust(_ label: String, _ key: WritableKeyPath<Project, Double?>, _ defaultValue: Double)
    -> some View
  {
    field(label, Binding(get: { p[keyPath: key] ?? defaultValue }, set: { p[keyPath: key] = $0 }))
  }
  func param(
    _ title: String, _ key: WritableKeyPath<Track, Double?>, _ fallback: Double,
    _ range: ClosedRange<Double>
  ) -> some View {
    VStack(alignment: .leading) {
      Text(title)
      Slider(
        value: Binding(
          get: { p.tracks[sel][keyPath: key] ?? fallback },
          set: { p.tracks[sel][keyPath: key] = $0 }), in: range)
    }
  }
  func field(_ label: String, _ v: Binding<Double>) -> some View {
    HStack {
      Text(label)
      Spacer()
      TextField(label, value: v, format: .number).frame(width: 64)
    }
  }
}
struct StudioApp: App { var body: some Scene { WindowGroup("MathWave Studio") { Studio() } } }
