import AudioToolbox
import Foundation

private struct Note {
  var a: Double, b: Double
  var pitch: Int, velocity: Int
}
private struct Control {
  var beat: Double, status: Int, a: Int, b: Int
}
struct ImportOptions {
  var instrument: String?
  var attack = false, bend = false, vibrato = false, glide = false, humanize = false
  var includeExtendedDrums = false
  var foldOctaves = true
  var range = 24.0
  var amount = 0.3
}
func midi(_ url: URL, _ options: ImportOptions = ImportOptions()) throws -> Project {
  var seq: MusicSequence?
  NewMusicSequence(&seq)
  guard let seq else { throw Fault("MusicSequence") }
  defer { DisposeMusicSequence(seq) }
  guard MusicSequenceFileLoad(seq, url as CFURL, .midiType, .smf_ChannelsToTracks) == noErr else {
    throw Fault("Некорректный MIDI")
  }
  func seconds(_ beat: Double) -> Double {
    var t = 0.0
    MusicSequenceGetSecondsForBeats(seq, beat, &t)
    return t
  }
  var count: UInt32 = 0
  MusicSequenceGetTrackCount(seq, &count)
  var p = Project()
  p.title = url.deletingPathExtension().lastPathComponent
  p.tracks = []
  p.range = options.range
  p.duration = 0
  for i in 0..<count {
    var track: MusicTrack?
    var it: MusicEventIterator?
    MusicSequenceGetIndTrack(seq, i, &track)
    guard let track else { continue }
    NewMusicEventIterator(track, &it)
    guard let it else { continue }
    defer { DisposeMusicEventIterator(it) }
    var notes = [Note]()
    var controls = [Control]()
    var channel = 0
    var has = DarwinBoolean(false)
    MusicEventIteratorHasCurrentEvent(it, &has)
    while has.boolValue {
      var beat = 0.0
      var kind: MusicEventType = 0
      var data: UnsafeRawPointer?
      var size: UInt32 = 0
      MusicEventIteratorGetEventInfo(it, &beat, &kind, &data, &size)
      if let data, kind == kMusicEventType_MIDINoteMessage {
        let n = data.load(as: MIDINoteMessage.self)
        channel = Int(n.channel)
        if channel != 9 || options.includeExtendedDrums || (35...81).contains(Int(n.note)) {
          notes.append(
            Note(
              a: beat, b: beat + Double(n.duration), pitch: Int(n.note) - 69,
              velocity: Int(n.velocity)))
        }
      } else if let data, kind == kMusicEventType_MIDIChannelMessage {
        let c = data.load(as: MIDIChannelMessage.self)
        controls.append(
          Control(beat: beat, status: Int(c.status) & 0xf0, a: Int(c.data1), b: Int(c.data2)))
      }
      MusicEventIteratorNextEvent(it)
      MusicEventIteratorHasCurrentEvent(it, &has)
    }
    let pedals = controls.filter { $0.status == 176 && $0.a == 64 }
    let bends = controls.filter { $0.status == 224 }
    func upper(_ events: [Control], _ beat: Double) -> Int {
      var l = 0
      var h = events.count
      while l < h {
        let m = (l + h) / 2
        if events[m].beat <= beat { l = m + 1 } else { h = m }
      }
      return l
    }
    // Snapshot channel volume and expression together. Multiple CCs on one tick
    // take effect together, including changes while a key or sustain pedal is held.
    var dynamics = [Control]()
    var channelVolume = 100
    var expression = 127
    for event in controls where event.status == 176 && (event.a == 7 || event.a == 11) {
      if event.a == 7 { channelVolume = event.b } else { expression = event.b }
      let state = Control(beat: event.beat, status: 176, a: channelVolume, b: expression)
      if dynamics.last?.beat == event.beat {
        dynamics[dynamics.count - 1] = state
      } else {
        dynamics.append(state)
      }
    }
    var lanes = [[Note]]()
    // A repeated attack damps the sustained tail of the same key on this channel.
    var nextAttack = [Int: Double]()
    var nextSameKey = Array(repeating: Double.infinity, count: notes.count)
    for index in notes.indices.reversed() {
      let note = notes[index]
      nextSameKey[index] = nextAttack[note.pitch] ?? .infinity
      nextAttack[note.pitch] = note.a
    }
    for (index, original) in notes.enumerated() {
      var n = original
      guard n.b > n.a else { continue }
      let k = upper(pedals, n.b)
      if k > 0, pedals[k - 1].b >= 64, let off = pedals[k...].first(where: { $0.b < 64 }) {
        n.b = max(n.b, min(off.beat, nextSameKey[index]))
      }
      if options.foldOctaves {
        let extent = max(1, options.range)
        let excess = abs(Double(n.pitch)) - extent
        if excess > 0 {
          let shift = Int(ceil(excess / 12)) * 12
          let candidate = n.pitch + (n.pitch > 0 ? -shift : shift)
          if abs(candidate) < abs(n.pitch) { n.pitch = candidate }
        }
      }
      let j = lanes.firstIndex { ($0.last?.b ?? 0) <= n.a } ?? lanes.count
      if j == lanes.count { lanes.append([]) }
      lanes[j].append(n)
      p.duration = max(p.duration, seconds(n.b))
    }
    for lane in lanes {
      var t = Track()
      var parts = [String]()
      var amps = [String]()
      t.color = p.nextTrackColor()
      t.name = "MIDI \(channel+1) · \(p.tracks.count+1)"
      let program = controls.first { $0.status == 192 }?.a ?? 0
      t.instrument =
        channel == 9
        ? "Percussion"
        : [
          "Soft Piano", "Music Box", "Soft Organ", "Plucked Strings", "Deep Bass", "Ambient Pad",
          "Ambient Pad", "Cinematic Lead", "Flute", "Flute", "Retro Synth", "Ambient Pad", "Bell",
          "Plucked Strings", "Percussion", "Percussion",
        ][program / 8]
      if let c = controls.first(where: { $0.status == 176 && $0.a == 10 }) {
        t.pan = Double(c.b) / 63.5 - 1
      }
      t.volume = 1
      t.noteOnsets = lane.map { seconds($0.a) }
      var previous = lane.first?.pitch ?? 0
      for n in lane {
        let a = seconds(n.a)
        let b = seconds(n.b)
        // Taper both edges so consecutive strikes of the same key stay distinct.
        let velocity = Double(n.velocity) / 127
        let edge = min(0.003, (b - a) / 4)
        var ccIndex = upper(dynamics, n.a)
        var segmentStart = n.a
        while segmentStart < n.b {
          let end = ccIndex < dynamics.count ? min(n.b, dynamics[ccIndex].beat) : n.b
          let state = ccIndex > 0 ? dynamics[ccIndex - 1] : nil
          let level = velocity * Double(state?.a ?? 100) * Double(state?.b ?? 127) / (127 * 127)
          amps.append(
            "\(seconds(segmentStart))<=x<\(seconds(end)),\(level)*min(1,min((x-\(a))/\(edge),(\(b)-x)/\(edge)))"
          )
          segmentStart = end
          ccIndex += 1
        }
        var beat = n.a
        var k = upper(bends, beat)
        while beat < n.b {
          let end = k < bends.count ? min(n.b, bends[k].beat) : n.b
          let v = k == 0 ? 8192 : bends[k - 1].a + bends[k - 1].b * 128
          if end > beat {
            var pitch = String(Double(n.pitch) + Double(v - 8192) / 4096)
            let local = "(x-\(a))"
            if options.bend { pitch += "+\(options.amount)*exp(-25*\(local))" }
            if options.glide {
              pitch += "+\(Double(previous-n.pitch)*options.amount)*exp(-30*\(local))"
            }
            if options.vibrato { pitch += "+\(options.amount*0.25)*sin(32*\(local))" }
            if options.humanize { pitch += "+\(0.055*options.amount*sin(a*37+Double(n.pitch)))" }
            parts.append("\(seconds(beat))<=x<\(seconds(end)),\(pitch)")
          }
          beat = end
          k += 1
        }
        previous = n.pitch
      }
      t.formula = "piecewise(\n" + parts.joined(separator: ",\n") + "\n)"
      if options.attack { t.attack = 0.01 + 0.07 * options.amount }
      t.gainFormula = "piecewise(" + amps.joined(separator: ",") + ")"
      p.tracks.append(t)
    }
  }
  guard !p.tracks.isEmpty else { throw Fault("В MIDI нет нот") }
  if let instrument = options.instrument { p.setInstrumentForAllTracks(instrument) }
  _ = try p.compiled()
  return p
}

func writeMIDI(_ p: Project, _ fs: [Fn], _ url: URL) throws {
  var seq: MusicSequence?
  NewMusicSequence(&seq)
  guard let seq else { throw Fault("MusicSequence") }
  defer { DisposeMusicSequence(seq) }
  var tempo: MusicTrack?
  MusicSequenceGetTempoTrack(seq, &tempo)
  if let tempo { MusicTrackNewExtendedTempoEvent(tempo, 0, 120) }
  for j in p.tracks.indices {
    var track: MusicTrack?
    MusicSequenceNewTrack(seq, &track)
    guard let track else { throw Fault("MIDI track") }
    var previous: Int?
    var start = 0.0
    for tick in 0...Int(ceil(p.duration * 100)) {
      let t = min(p.duration, Double(tick) / 100)
      let hz = pitch(fs[j](t * p.tempo / 120), p)
      let current: Int? =
        t < p.duration && hz >= 8.17 && hz <= 12544
        ? Int((69 + 12 * log2(hz / 440)).rounded()) : nil
      if current != previous || t == p.duration {
        if let previous {
          var n = MIDINoteMessage(
            channel: UInt8(j % 16), note: UInt8(clamping: previous), velocity: 90,
            releaseVelocity: 64, duration: Float((t - start) * 2))
          MusicTrackNewMIDINoteEvent(track, start * 2, &n)
        }
        start = t
        previous = current
      }
    }
  }
  guard MusicSequenceFileCreate(seq, url as CFURL, .midiType, .eraseFile, 480) == noErr else {
    throw Fault("Ошибка записи MIDI")
  }
}
