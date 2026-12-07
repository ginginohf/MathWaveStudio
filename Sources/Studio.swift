import SwiftUI
import AVFoundation
import Combine
import UniformTypeIdentifiers
struct Plot:NSViewRepresentable {
    let p:Project,fs:[Fn],t:Double
    final class Surface:NSView {
        var scene:(Project,[Fn],Double)?
        override func draw(_ dirtyRect:NSRect){if let (p,f,t)=scene,let c=NSGraphicsContext.current?.cgContext{drawScene(c,bounds,p,f,t)}}
    }
    func makeNSView(context:Context)->Surface{Surface()}
    func updateNSView(_ v:Surface,context:Context){v.scene=(p,fs,t);v.needsDisplay=true}
}
func drawScene(_ c:CGContext,_ b:CGRect,_ p:Project,_ fs:[Fn],_ t:Double){draw(c,b.width,b.height,p,fs,t)}
typealias LocalState<Value> = SwiftUI.State<Value>
struct Studio:View {
    @LocalState var p=Project()
    @LocalState var sel=0
    @LocalState var fs:[Fn]=[]
    @LocalState var t=0.0
    @LocalState var status=""
    @LocalState var busy=false
    @LocalState var loop=false
    @LocalState var preview=false
    @LocalState var player:AVAudioPlayer?
    @LocalState var url:URL?
    @LocalState var rev=0
    @LocalState var generating=false
    @LocalState var genre=0
    @LocalState var seed=41
    @LocalState var voices=3
    @LocalState var key=0
    @LocalState var monitor:Progress?
    @LocalState var advanced=false
    @LocalState var width=1080
    @LocalState var height=1920
    @LocalState var fps=60
    let timer=Timer.publish(every:1/30,on:.main,in:.common).autoconnect()
    var recovery:URL{FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("MathWave Studio/Recovery.mathwave")}
    func check(){do{fs=try p.compiled();status=""}catch{fs=[];status=error.localizedDescription}}
    func stop(){player?.stop();player=nil}
    func adopt(_ a:Project,_ file:URL?){stop();p=a;sel=0;t=0;width=a.exportWidth ?? 1080;height=a.exportHeight ?? 1920;fps=a.exportFPS ?? 60;url=file;check()}
    func open(_ file:URL){do{if ["mid","midi"].contains(file.pathExtension.lowercased()){adopt(try midi(file),nil)}else{adopt(try Project.load(file),file)}}catch{status=error.localizedDescription}}
    func save(_ ext:String)->URL?{let d=NSSavePanel();d.nameFieldStringValue=p.title+"."+ext;return d.runModal() == .OK ? d.url:nil}
    func task(_ body:@escaping ()throws->Void,_ done:@escaping ()throws->Void={}){
        busy=true;status="Обработка…";DispatchQueue.global(qos:.userInitiated).async{do{try body();DispatchQueue.main.async{busy=false;monitor=nil;do{try done();status=""}catch{status=error.localizedDescription}}}catch{DispatchQueue.main.async{busy=false;monitor=nil;status=error.localizedDescription}}}
    }
    func play(){if let player{if player.isPlaying{player.pause()}else{player.currentTime=t;player.play()};return}
        let a=p,f=fs,r=rev,temp=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".wav")
        task({try audio(a,f,temp)},{defer{try? FileManager.default.removeItem(at:temp)};guard r==rev else{return};let sound=try AVAudioPlayer(contentsOf:temp);sound.currentTime=t>=p.duration ? 0:t;sound.numberOfLoops=loop ? -1:0;player=sound;sound.play()})
    }
    var body:some View {
        VStack(spacing:0){
            if !preview{HStack{
                Menu("Проект"){
                    Button("Сгенерировать…"){generating=true}
                    Button("Новый"){adopt(Project(),nil)}.keyboardShortcut("n")
                    Button("Открыть проект или MIDI…"){let d=NSOpenPanel();if d.runModal() == .OK,let u=d.url{open(u)}}.keyboardShortcut("o")
                    Button("Сохранить"){if let u=url ?? save("mathwave"){do{try p.save(u);url=u}catch{status=error.localizedDescription}}}.keyboardShortcut("s")
                    Menu("Примеры"){ForEach((Bundle.main.urls(forResourcesWithExtension:"mathwave",subdirectory:"Demos") ?? []).sorted{$0.path<$1.path},id:\.self){u in Button(u.deletingPathExtension().lastPathComponent){open(u);url=nil}}}
                }
                TextField("Название",text:$p.title).textFieldStyle(.plain).font(.headline)
                Menu("Экспорт"){ForEach(["mp4","wav","m4a","flac","png","txt","json"],id:\.self){ext in Button(ext.uppercased()+"…"){guard let u=save(ext=="mp4" && p.codec=="ProRes" ? "mov":ext) else{return};let a=p,f=fs,w=width,h=height,rate=fps;let tracker=Progress(totalUnitCount:1000);let started=Date();if ext=="mp4"{monitor=tracker};task({switch ext{case "mp4":try render(a,f,u,w,h,rate){v in if tracker.isCancelled{throw Fault("Экспорт отменён")};let n=Int(v*1000);if n != tracker.completedUnitCount{tracker.completedUnitCount=Int64(n);if n%10==0 && n>0{DispatchQueue.main.async{status=String(format:"Видео %.0f %% · осталось %.0f с",v*100,Date().timeIntervalSince(started)*(1-v)/v)}}}};case "wav":try audio(a,f,u);case "m4a","flac":try encodedAudio(a,f,u);case "png":try snapshot(a,f,u,w,h,t);case "json":try a.save(u);default:try a.tracks.map(\.formula).joined(separator:"\n\n").write(to:u,atomically:true,encoding:.utf8)}},{NSWorkspace.shared.activateFileViewerSelecting([u])})}}}.disabled(fs.isEmpty || busy)
            }.padding();Divider()}
            HStack(spacing:0){
                if !preview{VStack(alignment:.leading){Text("Дорожки").font(.headline)
                    List(selection:Binding<Int?>(get:{sel},set:{if let v=$0{sel=v}})){ForEach(p.tracks.indices,id:\.self){j in Text(p.tracks[j].name).tag(j)}}
                    HStack{Button("+"){p.tracks.append(Track());sel=p.tracks.count-1};Button("Копия"){if p.tracks.indices.contains(sel){p.tracks.append(p.tracks[sel]);sel=p.tracks.count-1}};Button("−"){if p.tracks.count>1{let old=sel;sel=0;p.tracks.remove(at:old)}}}
                    if p.tracks.indices.contains(sel){
                        TextField("Название",text:$p.tracks[sel].name)
                        Picker("Тембр",selection:$p.tracks[sel].instrument){ForEach(presets,id:\.self){Text($0)}}
                        Text("Громкость");Slider(value:$p.tracks[sel].volume,in:0...1)
                        Text("Панорама");Slider(value:$p.tracks[sel].pan,in:-1...1)
                        Button("Синтез и эффекты…"){advanced=true};Toggle("Mute",isOn:$p.tracks[sel].mute);Toggle("Solo",isOn:$p.tracks[sel].solo);Toggle("Скрыть график",isOn:$p.tracks[sel].hidden)
                    }
                }.padding().frame(width:235);Divider()}
                VStack{Plot(p:p,fs:fs,t:t).aspectRatio(CGFloat(width)/CGFloat(max(1,height)),contentMode:.fit).frame(maxWidth:.infinity,maxHeight:.infinity)
                    if !preview,p.tracks.indices.contains(sel){TextEditor(text:$p.tracks[sel].formula).font(.system(.body,design:.monospaced)).frame(height:82).border(.quaternary)}
                }
                if !preview{Divider();VStack(alignment:.leading,spacing:14){
                    Text("Композиция").font(.headline)
                    field("Длительность, с",$p.duration);field("Темп, BPM",$p.tempo);field("База, Гц",$p.base);field("Транспозиция",$p.transpose)
                    Picker("Стиль",selection:$p.style){ForEach(styles,id:\.self){Text($0)}}
                    Picker("Камера",selection:$p.camera){ForEach(["Moving Camera","Fixed Camera","Full Composition"],id:\.self){Text($0)}}
                    Picker("Линии",selection:$p.drawing){ForEach(["Ghost Preview","Progressive Drawing"],id:\.self){Text($0)}}
                    Divider();Text("Видео").font(.headline)
                    HStack{TextField("Ширина",value:$width,format:.number.grouping(.never));Text("×");TextField("Высота",value:$height,format:.number.grouping(.never))}
                    Picker("Кодек",selection:Binding(get:{p.codec ?? "H.264"},set:{p.codec=$0})){ForEach(["H.264","HEVC","ProRes"],id:\.self){Text($0)}}
                    Picker("FPS",selection:$fps){ForEach([24,30,60,120],id:\.self){Text(String($0))}}
                    Spacer()
                }.padding().frame(width:230)}
            }
            Divider();HStack{Button("⏮"){t=0;player?.currentTime=0};Button(player?.isPlaying==true ? "Пауза":"Играть"){play()}.keyboardShortcut(.space,modifiers:[]).disabled(fs.isEmpty || busy);Button("Стоп"){stop();t=0};Slider(value:Binding(get:{t},set:{t=$0;player?.currentTime=$0}),in:0...max(0.01,p.duration));Text(String(format:"%.2f с",t)).monospacedDigit();Toggle("Цикл",isOn:$loop);Button(preview ? "Редактор":"Просмотр"){preview.toggle()}}.padding()
            if busy,let monitor{Button("Отменить экспорт"){monitor.cancel()}}
            if !status.isEmpty{Text(status).textSelection(.enabled).padding(5)}
        }.frame(minWidth:900,minHeight:590).onAppear{if let recovered=try? Project.load(recovery){adopt(recovered,nil)}else{check()}}
        .onChange(of:p){_ in rev+=1;stop();check();if !fs.isEmpty{try? FileManager.default.createDirectory(at:recovery.deletingLastPathComponent(),withIntermediateDirectories:true);try? p.save(recovery)}}
        .sheet(isPresented:$generating){VStack(alignment:.leading,spacing:16){Text("Новая композиция").font(.title2);Picker("Жанр",selection:$genre){ForEach(genres.indices,id:\.self){Text(genres[$0])}};Stepper("Голоса · "+String(voices),value:$voices,in:1...12);Stepper("Тоника MIDI · "+String(60+key),value:$key,in:0...11);TextField("Seed",value:$seed,format:.number);Text("Длительность и темп из текущего проекта");HStack{Button("Отмена"){generating=false};Button("Создать"){adopt(compose(genre,seed,max(1,min(240,p.duration)),max(20,min(300,p.tempo)),voices,key),nil);generating=false}}}.padding(24).frame(width:360)}
        .onChange(of:width){p.exportWidth=$0}.onChange(of:height){p.exportHeight=$0}.onChange(of:fps){p.exportFPS=$0}
        .sheet(isPresented:$advanced){ScrollView{VStack(alignment:.leading,spacing:10){if p.tracks.indices.contains(sel){
            param("Атака, с",\.attack,0.006,0.001...2);param("Спад, с",\.decay,0.4,0.01...5);param("Сустейн",\.sustain,0,0...1);param("Затухание, с",\.release,0.007,0.001...2);param("Вибрато, полутоны",\.vibrato,0,0...2);param("Портаменто, с",\.glide,0,0...1);param("ФНЧ, Гц",\.lowpass,22000,20...22000);param("ФВЧ, Гц",\.highpass,0,0...8000);param("Delay",\.echo,0,0...0.8);param("Реверберация",\.reverb,0,0...0.75)
        };Button("Готово"){advanced=false}}.padding()}.frame(width:380,height:480)}
        .onChange(of:loop){v in player?.numberOfLoops=v ? -1:0}
        .onReceive(timer){_ in if let player,player.isPlaying{t=player.currentTime}}
        .onDrop(of:[UTType.fileURL],isTargeted:nil){providers in guard let first=providers.first else{return false};first.loadDataRepresentation(forTypeIdentifier:UTType.fileURL.identifier){data,_ in if let data,let u=URL(dataRepresentation:data,relativeTo:nil){DispatchQueue.main.async{open(u)}}};return true}
    }
    func param(_ title:String,_ key:WritableKeyPath<Track,Double?>,_ fallback:Double,_ range:ClosedRange<Double>)->some View {
        VStack(alignment:.leading){Text(title);Slider(value:Binding(get:{p.tracks[sel][keyPath:key] ?? fallback},set:{p.tracks[sel][keyPath:key]=$0}),in:range)}
    }
    func field(_ label:String,_ v:Binding<Double>)->some View{HStack{Text(label);Spacer();TextField(label,value:v,format:.number).frame(width:64)}}
}
struct StudioApp:App {var body:some Scene{WindowGroup("MathWave Studio"){Studio()}}}
