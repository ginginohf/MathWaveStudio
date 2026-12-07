"""Integration regressions against the release CLI and decoded media streams."""
import array, json, math, struct, subprocess, tempfile, wave
from pathlib import Path
root=Path(__file__).resolve().parents[1]
cli=str(root/'dist/mathwave-cli')
def run(*a):return subprocess.check_output([cli,*map(str,a)])
def probe(file):
    return json.loads(subprocess.check_output(['ffprobe','-v','error','-show_streams','-of','json',file]))['streams']
with tempfile.TemporaryDirectory() as d:
    d=Path(d); project=d/'a.mathwave';wav=d/'a.wav';mp4=d/'a.mp4'
    examples=sorted((root/'Demos').glob('*.mathwave'))
    for file in examples:run('validate',file)
    p=json.loads(examples[0].read_text());p['duration']=1
    formula='f(x) = piecewise(0 ≤ x < .3, -2^2 + sqrt(16), .5 ≤ x < .9, 6 × 2)'
    p['tracks'][0].update(formula=formula,instrument='Sub Bass')
    def write():project.write_text(json.dumps(p))
    def samples():
        run('export-audio',project,'--output',wav)
        with wave.open(str(wav)) as f:
            assert f.getframerate()==48000 and f.getnchannels()==2
            return array.array('h',f.readframes(f.getnframes()))[::2]
    write();a=samples()
    for lo,hi,hz in [(.05,.25,440),(.55,.8,880)]:
        part=a[int(lo*48000):int(hi*48000)]
        cross=[k for k,(x,y) in enumerate(zip(part,part[1:])) if x<=0<y];freq=48000*(len(cross)-1)/(cross[-1]-cross[0])
        assert abs(freq-hz)<0.2,(freq,hz)
    assert max(map(abs,a[16000:23000]))==0
    assert max(map(abs,a))<32767
    assert max(abs(x-y) for x,y in zip(a,a[1:]))<3000
    run('render',project,'--output',mp4);v,s=probe(mp4)
    assert (v['width'],v['height'],v['r_frame_rate'],s['sample_rate'])==(1080,1920,'60/1','48000')
    assert abs(float(v['duration'])-float(s['duration']))<1/60
    tr=p['tracks'][0].copy();tr['formula']='12';p['tracks']+=[tr];write();b=samples()
    assert a!=b and max(map(abs,b[16000:23000]))>0
    p['tracks']= [dict(tr,volume=.005) for _ in range(128)];write();assert max(samples())>0
    p['tracks'][0]['formula']='sin(';write();assert subprocess.run([cli,'validate',project],capture_output=True).returncode
    # Two simultaneous notes across a tempo change at beat one.
    events=bytes.fromhex('00 ff5103 07a120 00 9045 50 00 9049 50 60 ff5103 0f4240 60 8045 00 00 8049 00 00 ff2f00')
    mid=d/'chord.mid';mid.write_bytes(b'MThd'+struct.pack('>IHHH',6,0,1,96)+b'MTrk'+struct.pack('>I',len(events))+events)
    run('import-midi',mid,'--output',project);q=json.loads(project.read_text())
    assert len(q['tracks'])==2 and abs(q['duration']-1.5)<.001,q
    run('validate',project);run('export-formulas',project,'--output',d/'score.txt')
    assert 'piecewise' in (d/'score.txt').read_text()
    # Repeated keys under sustain reuse their voices. Fold both ends by whole octaves.
    events=bytearray.fromhex('00 b0 40 7f')
    for key in [20,110,69]*50:
        events.extend([0,0x90,key,95,12,0x80,key,0])
    events.extend(bytes.fromhex('00 b0 40 00 00 ff 2f 00'))
    mid.write_bytes(b'MThd'+struct.pack('>IHHH',6,0,1,96)+b'MTrk'+struct.pack('>I',len(events))+events)
    run('import-midi',mid,'--output',project)
    folded=json.loads(project.read_text())['tracks']
    assert len(folded)==3
    pitches=[float(line.rstrip(',').split(',')[1]) for track in folded for line in track['formula'].splitlines()[1:-1]]
    assert len(pitches)==150 and set(pitches)=={-13,17,0}
    # Four controller levels within one held key, then an adjacent softer strike.
    events=bytes.fromhex('00 ff5103 07a120 00 b0077f 00 90457f 30 b00740 30 b00b40 30 b00b00 30 804500 00 b0077f 00 b00b7f 00 904540 60 804500 00 ff2f00')
    mid.write_bytes(b'MThd'+struct.pack('>IHHH',6,0,1,96)+b'MTrk'+struct.pack('>I',len(events))+events)
    run('import-midi',mid,'--output',project)
    dynamics=json.loads(project.read_text())
    trk=dynamics['tracks'][0]
    assert trk['noteOnsets']==[0,1]
    trk.update(waveform='Sine',attack=.08,sustain=1,volume=.25)
    project.write_text(json.dumps(dynamics));result=samples()
    def rms(t):
        values=result[int(t*48000):int((t+.015)*48000)]
        return math.sqrt(sum(x*x for x in values)/len(values))
    ref=rms(.15)
    assert .40<rms(.40)/ref<.60 and .19<rms(.65)/ref<.31
    assert rms(.90)==0 and .40<rms(1.15)/ref<.60
    assert rms(1.005)<.3*rms(1.15)
    # Verify a continuous pitch sweep against its phase integral.
    p['tracks']=[dict(tr,waveform='Sine',formula='12*x',sustain=1)]
    write();sweep=samples();cross=[i for i in range(4800,43200) if sweep[i]<=0<sweep[i+1]]
    expected=440*(2**.9-2**.1)/math.log(2)
    assert abs(len(cross)-expected)<1.5
    p['tracks'][0]['formula']='a=3; wob(z)=sin(z)*a; f(x)=wob(x)'
    write();run('validate',project)
    p['tracks'][0]['formula']='piecewise('+','.join(f'{i}<=x<{i+1},0' for i in range(16000))+')'
    write();run('validate',project)
    p['tracks'][0]['formula']='3*sin(x)';p.update(regionStart=.2,regionEnd=.45,exportWidth=320,exportHeight=240,exportFPS=24)
    for codec,ext,want in [('HEVC','mp4','hevc'),('ProRes','mov','prores')]:
        p['codec']=codec;write();out=d/('encoded.'+ext);run('render',project,'--output',out);stream=probe(out)[0]
        assert stream['codec_name']==want and abs(float(stream['duration'])-.25)<.001 and stream['width']==320
    for ext,want in [('flac','flac'),('m4a','aac')]:
        out=d/('encoded.'+ext);run('export-audio',project,'--output',out);assert probe(out)[0]['codec_name']==want
    run('snapshot',project,'--output',d/'frame.png');assert (d/'frame.png').read_bytes()[:4]==bytes.fromhex('89504e47')
print('PASS: demos, expression evaluation, domains, frequency, transitions, stereo PCM, 128 voices, MIDI tempo map and chord, project round-trip, H.264/AAC vertical render and timestamps')
