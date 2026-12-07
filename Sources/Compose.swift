import Foundation
let genres=["Классика","Ретро","Электроника","Синтвейв","Чиптюн","Джаз","Эмбиент","Кино","Шкатулка"]
func compose(_ genre:Int,_ seed:Int,_ length:Double,_ tempo:Double,_ voices:Int,_ key:Int)->Project {
    var p=Project();p.title=genres[genre]+" · "+String(seed);p.tempo=tempo;p.duration=length;p.tracks=[]
    var state=UInt64(bitPattern:Int64(seed))
    func pick(_ n:Int)->Int{state=state &* 6364136223846793005 &+ 1;return Int(state>>32)%n}
    let scale=[0,2,genre==5 || genre==7 ? 3:4,5,7,9,genre==5 ? 10:11]
    func note(_ degree:Int)->Int{key-9+12*(degree/7)+scale[degree%7]}
    let motif=[0,2,4,2,1,0,2,4],palette=["257c70","9a6143","686ba8","aa8053","47748a","824957"]
    let leads=[0,3,1,13,4,1,12,7,5], progression=[0,5,3,4,0,3,4,0]
    for j in 0..<voices {var t=Track();t.name=["Тема","Бас","Гармония","Арпеджио","Пульс","Ответ"][j%6];t.color="#"+palette[j%6];t.instrument=presets[[leads[genre],10,genre==6 ? 12:6,5,14,7][j%6]];t.volume=j==0 ? 0.75:0.36;t.pan=[0,-0.15,0.32,-0.38,0,0.45][j%6]
        var pairs=[String](),x=0.0,step=0
        while x<length*tempo/120 {let bar=Int(x/2),root=progression[bar%8],q=step%8;let d:Double,y:Int
            switch j%6{case 0:d=(genre==6 ? 1:0.25)*(q==7 ? 2:q%3==0 ? 2:1);y=note(root+motif[(q+genre)%8]+(bar%4==2 ? pick(2):0))
            case 1:d=1;y=note(root)-12
            case 2:d=2;y=note(root+2)
            case 3:d=0.25;y=note(root+[0,2,4,7][q%4])
            case 4:d=0.5;y = -24
            default:d=0.75;y=note(root+4)+12}
            let b=min(x+d*(j%6==4 ? 0.24:0.93),length*tempo/120)
            pairs.append(String(format:"%.4f<=x<%.4f,%d",x,b,y));x+=d;step+=1
        }
        t.formula="piecewise(\n"+pairs.joined(separator:",\n")+"\n)";p.tracks.append(t)
    }
    return p
}
