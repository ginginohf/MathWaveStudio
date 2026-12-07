import json, math
from pathlib import Path
out=Path(__file__).resolve().parents[1]/'Demos'
theme=[-9,-5,-2,3,2,-2,-5,-7,-9,-5,0,3,2,0,-2,-5]
ode=[-5,-5,-4,-2,-2,-4,-5,-7,-9,-9,-7,-5,-5,-7,-7]
colors=['#2c786d','#b27548','#6767a6','#a55267','#578497']
def lane(name,notes,step,preset,index):
    return dict(name=name,formula='piecewise(\n'+',\n'.join(f'{i*step:g}<=x<{(i+.93)*step:g}, {y}' for i,y in enumerate(notes))+'\n)',instrument=preset,color=colors[index%5],volume=.68 if index==0 else .34,pan=[0,-.2,.35,-.4,0][index%5],mute=False,solo=False,hidden=False)
for i,title in enumerate(['Этюд на плоскости','Инвенция','Вечерние аккорды','Ретроорбита','Шкатулка','Ода к радости','Непрерывное движение','Меридиан']):
    lead=(ode if i==5 else theme)
    step=.5 if i not in (3,4) else .375
    if i==7:lead=theme+[x+3 for x in theme]+[x+5 for x in theme]+theme
    tracks=[lane('Тема',lead,step,['Soft Piano','Flute','Soft Piano','Retro Synth','Music Box','Soft Organ','Warm Analog','Electric Piano'][i],0)]
    duration=len(lead)*step
    if i in (1,2,3,7):tracks.append(lane('Бас',([-21,-16,-18,-14]*32)[:math.ceil(duration)],1,'Deep Bass',1))
    if i in (2,3,7):
        for j,offset in enumerate([4,7]):tracks.append(lane('Гармония '+str(j+1),([k+offset for k in [-9,-4,-6,-2]]*12)[:math.ceil(duration/2)],2,'Ambient Pad',j+2))
    if i==7:tracks.append(lane('Пульс',[-24]*32,1,'Kick',4))
    if i==6:tracks[0]['formula']='f(x) = 4*sin(pi*x/2) + 1.4*cos(2*pi*x/3) + 0.12*sin(32*x)'
    p=dict(version=1,title=title,duration=duration,tempo=120,base=440,transpose=0,style='Polyphonic Colors' if len(tracks)>1 else 'Mathematical Paper',drawing='Ghost Preview',camera='Moving Camera',tracks=tracks)
    (out/f'{i+1:02d} {title}.mathwave').write_text(json.dumps(p,ensure_ascii=False,indent=2))
