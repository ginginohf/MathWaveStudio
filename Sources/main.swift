import AppKit
import AVFoundation
let args=Array(CommandLine.arguments.dropFirst())
if args.isEmpty && !CommandLine.arguments[0].hasSuffix("mathwave-cli"){StudioApp.main()}else{
do{
    guard args.count>=2 else{throw Fault("mathwave-cli validate|import-midi|render|export-audio|export-formulas FILE [--output FILE]")}
    func opt(_ key:String)->String? {guard let i=args.firstIndex(of:key),i+1<args.count else{return nil};return args[i+1]}
    let input=URL(fileURLWithPath:args[1]),p=try (args[0]=="import-midi" ? midi(input):Project.load(input)),fs=try p.compiled()
    if args[0]=="validate"{print("OK · \(p.tracks.count) · \(p.duration) s")}else{
        guard let out=opt("--output") else{throw Fault("--output FILE")};let u=URL(fileURLWithPath:out)
        switch args[0]{case "import-midi":try p.save(u);case "export-audio":try audio(p,fs,u);case "render":try render(p,fs,u,Int(opt("--width") ?? "") ?? 1080,Int(opt("--height") ?? "") ?? 1920,Int(opt("--fps") ?? "") ?? 60);case "export-formulas":try p.tracks.map(\.formula).joined(separator:"\n\n").write(to:u,atomically:true,encoding:.utf8);default:throw Fault("Неизвестная команда")}
    }
}catch{FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
}
