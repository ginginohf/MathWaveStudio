import AudioToolbox
import Foundation
func midi(_ url:URL)throws->Project {
    var seq:MusicSequence?;NewMusicSequence(&seq);guard let seq else{throw Fault("MusicSequence")};defer{DisposeMusicSequence(seq)}
    guard MusicSequenceFileLoad(seq,url as CFURL,.midiType,.smf_ChannelsToTracks)==noErr else{throw Fault("Некорректный MIDI")}
    var count:UInt32=0;MusicSequenceGetTrackCount(seq,&count);var p=Project();p.title=url.deletingPathExtension().lastPathComponent;p.tracks=[];p.duration=0
    for i in 0..<count {var track:MusicTrack?,it:MusicEventIterator?;MusicSequenceGetIndTrack(seq,i,&track);guard let track else{continue};NewMusicEventIterator(track,&it);guard let it else{continue};defer{DisposeMusicEventIterator(it)}
        var lanes=[[(Double,Double,Int)]](),has=DarwinBoolean(false);MusicEventIteratorHasCurrentEvent(it,&has)
        while has.boolValue {var beat=0.0,kind:MusicEventType=0,data:UnsafeRawPointer?,size:UInt32=0;MusicEventIteratorGetEventInfo(it,&beat,&kind,&data,&size)
            if kind==kMusicEventType_MIDINoteMessage,let data {let n=data.load(as:MIDINoteMessage.self);var a=0.0,b=0.0;MusicSequenceGetSecondsForBeats(seq,beat,&a);MusicSequenceGetSecondsForBeats(seq,beat+Double(n.duration),&b)
                let j=lanes.firstIndex{($0.last?.1 ?? 0)<=a} ?? lanes.count;if j==lanes.count{lanes.append([])};lanes[j].append((a,b,Int(n.note)-69));p.duration=max(p.duration,b)}
            MusicEventIteratorNextEvent(it);MusicEventIteratorHasCurrentEvent(it,&has)
        }
        for lane in lanes{var t=Track();t.name="MIDI \(i+1) · \(p.tracks.count+1)";t.formula="piecewise("+lane.map{"\($0.0)<=x<\($0.1),\($0.2)"}.joined(separator:",")+")";p.tracks.append(t)}
    }
    guard !p.tracks.isEmpty else{throw Fault("В MIDI нет нот")};_=try p.compiled();return p
}
