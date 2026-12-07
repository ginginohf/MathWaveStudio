import AppKit
import AVFoundation

struct Track:Codable,Equatable { var name="Мелодия", formula="3*sin(2*x)", instrument="Soft Piano", color="#327467"; var volume=0.65, pan=0.0; var attack:Double?, decay:Double?, sustain:Double?, release:Double?, vibrato:Double?, glide:Double?, lowpass:Double?, highpass:Double?, echo:Double?, reverb:Double?; var mute=false,solo=false,hidden=false }
struct Project:Codable,Equatable {
    var version=1,title="Этюд", duration=8.0,tempo=120.0,base=440.0,transpose=0.0,style="Mathematical Paper",camera="Moving Camera",drawing="Ghost Preview"
    var master:Double?, window:Double?, range:Double?, thickness:Double?, radius:Double?, ghost:Double?, grid:Bool?, exportWidth:Int?,exportHeight:Int?,exportFPS:Int?,codec:String?
    var tracks=[Track()]
    func compiled()throws->[Fn] {guard version==1,duration.isFinite,(0.01...3600).contains(duration),(1...1000).contains(tempo),(1...20000).contains(base),tracks.count<=128 else{throw Fault("Недопустимые параметры проекта")};return try tracks.map{try formula($0.formula)}}
    func save(_ url:URL)throws {let e=JSONEncoder();e.outputFormatting=[.prettyPrinted,.sortedKeys];try e.encode(self).write(to:url,options:.atomic)}
    static func load(_ url:URL)throws->Self {let p=try JSONDecoder().decode(Self.self,from:Data(contentsOf:url));_=try p.compiled();return p}
}
let presets=["Soft Piano","Electric Piano","Warm Analog","Retro Synth","Chiptune","Music Box","Soft Organ","Flute","Bell","Plucked Strings","Deep Bass","Sub Bass","Ambient Pad","Cinematic Lead","Kick","Snare","Hi-Hat","Percussion"]
let styles=["Mathematical Paper","Dark Mathematics","Polyphonic Colors","Neon","Vintage Notebook"]
func pitch(_ y:Double,_ p:Project)->Double {p.base*exp2((y+p.transpose)/12)}
func audio(_ p:Project,_ fs:[Fn],_ url:URL)throws {
    let file=try AVAudioFile(forWriting:url,settings:[AVFormatIDKey:kAudioFormatLinearPCM,AVSampleRateKey:48000,AVNumberOfChannelsKey:2,AVLinearPCMBitDepthKey:16,AVLinearPCMIsFloatKey:false,AVLinearPCMIsBigEndianKey:false])
    let buf=AVAudioPCMBuffer(pcmFormat:file.processingFormat,frameCapacity:1024)!
    let n=Int((p.duration*48000).rounded()), solo=p.tracks.contains{$0.solo}
    for c in 0..<2 {buf.floatChannelData![c].initialize(repeating:0,count:1024)}
    var phases=Array(repeating:0.0,count:fs.count), ages=phases,last=phases,levels=phases, pitchLast=phases
    let decayDefaults=[2.5,2,0.3,1,1,3,0.1,0.4,1.8,5,1.5,0.4,0.1,0.5,18,14,32,12]
    var delayLines=fs.map{_ in Array(repeating:0.0,count:16384)}, reverbs=fs.map{_ in Array(repeating:0.0,count:4096)},lp=phases,hp=phases, smoothHz=phases
    let ids=p.tracks.map{presets.firstIndex(of:$0.instrument) ?? 0}
    var rng:UInt64=77
    for start in stride(from:0,to:n,by:1024){
        let size=min(1024,n-start);buf.frameLength=UInt32(size)
        for c in 0..<2 {buf.floatChannelData![c].update(repeating:0,count:size)}
        for (j,tr) in p.tracks.enumerated() where !tr.mute && (!solo || tr.solo){
            let id=ids[j], pan=max(-1,min(1,tr.pan)), gl=Float(cos((pan+1)*Double.pi/4)*tr.volume),gr=Float(sin((pan+1)*Double.pi/4)*tr.volume)
            let decay=max(0.001,tr.decay ?? (1/decayDefaults[id])), sustain=max(0,min(1,tr.sustain ?? 0)),attack=max(0.001,tr.attack ?? (id==12 ? 0.18:0.006)),release=max(0.001,tr.release ?? 0.007)
            let low=1-exp(-2 * Double.pi * max(10,min(22000,tr.lowpass ?? 22000))/48000),high=1-exp(-2 * Double.pi * max(0,min(16000,tr.highpass ?? 0))/48000)
            let glide=1-exp(-16/(48000*max(0.00001,tr.glide ?? 0))), echoes=min(0.8,max(0,tr.echo ?? 0)),rev=min(0.75,max(0,tr.reverb ?? 0))
            for k in stride(from:0,to:size,by:16){
                let t=Double(start+k)/48000, y=fs[j](t*p.tempo/120),hz=pitch(y,p)
                let active=hz.isFinite && hz>0 && hz<22000
                if active && (levels[j]==0 || abs(y-pitchLast[j])>0.8){ages[j]=0}
                if active {if smoothHz[j]==0{smoothHz[j]=hz};smoothHz[j]+=(hz-smoothHz[j])*glide;last[j]=smoothHz[j]*exp2((tr.vibrato ?? 0)*sin(2 * .pi*5*t)/12);pitchLast[j]=y}
                for s in k..<min(size,k+16){
                    levels[j]=max(0,min(1,levels[j]+(active ? 0.003 : -1/(48000*release))))
                    guard levels[j]>0 || echoes>0 || rev>0 else{continue}
                    phases[j]+=last[j]/48000;phases[j]-=floor(phases[j]);let a=phases[j]*2*Double.pi,age=ages[j];ages[j]+=1/48000
                    var z=sin(a)
                    switch id {
                    case 1,5,8,17:z=sin(a+(0.5+Double(id)/8)*exp(-4*age)*sin(a*(id==8 ? 2.71:2)))
                    case 2,3,4,6,9,13:for h in 2...(3+id%5) where last[j]*Double(h)<22000 {if id != 4 || h%2==1 {z+=sin(a*Double(h))/Double(h)*0.6}}
                    case 15,16:rng=rng &* 6364136223846793005 &+ 1;z=Double(rng>>32)/2147483648-1
                    default:if last[j]<10000 {z+=0.12*sin(2*a)}
                    }
                    let envelope=min(1,age/attack)*(sustain+(1-sustain)*exp(-age/decay))
                    var sample=z*envelope*levels[j]*0.55
                    lp[j]+=low*(sample-lp[j]);hp[j]+=high*(lp[j]-hp[j]);sample=lp[j]-hp[j]
                    if echoes>0{let index=(start+s)&16383;let delayed=delayLines[j][index];delayLines[j][index]=sample+0.38*delayed;sample+=echoes*delayed}
                    if rev>0{let index=(start+s)&4095;let tail=reverbs[j][index];reverbs[j][index]=sample+0.7*tail;sample+=rev*tail}
                    let v=Float(sample*(p.master ?? 1))
                    buf.floatChannelData![0][s]+=v*gl;buf.floatChannelData![1][s]+=v*gr
                }
            }
        }
        for c in 0..<2 {for k in 0..<size {buf.floatChannelData![c][k]=tanh(buf.floatChannelData![c][k])*Float(min(1,Double(n-start-k)/240))}}
        try file.write(from:buf)
    }
}
