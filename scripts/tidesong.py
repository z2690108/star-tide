"""ST-015 原创《潮声》。从同一张八分音符网格渲染音轨及事件。依赖 numpy、scipy、ffmpeg。"""
from pathlib import Path
import subprocess
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt

RATE = 24000
STEP = 9000  # 80 BPM，每格 375 ms
LENGTH = 256 * STEP
OUT = Path("audio/tide")
NAMES = ["abyss", "stardust", "ember", "aurora", "silence"]
# 每个字母是一次起音，- 延长，. 休止。大写低八度，c 从 C5 开始。
KEYS = dict(zip("CDFGAcdfg", [60,62,65,67,69,72,74,77,79]))
MELODY = [
    "D-AG..F-", ".GD-....", "F-GA.c--", "..AG..D-",
    ".DA-c.A-", "G--.F...", "C.D-F-G.", "D---....",
    "D.AG..c-", "d--c.A..", ".FGA.cG-", "...AF.D-",
    "F-cA.G..", "A--.d-c.", ".AG.F-D.", "C--.....",
    "D---..A.", "..G-....", "F---....", "....D.G.",
    "A--.....", ".c--..G.", "F--.D...", "........",
    "D-AG..F-", ".GD-..C.", "F-GA.c--", "..Ad..c-",
    ".DA-c.A-", "G--.F..G", "A.G-F-C.", "D----...",
]
# 低音、五度及中声部。各章不重写和声；空境省去应答声部。
VOICING = {'d':(38,45,53),'f':(41,48,57),'c':(36,43,52),'g':(43,50,57),
           'b':(34,41,50),'a':(33,40,48)}
BASS = "dbfc bgad dbfc bgac dfbc bagg dbfc bgad".replace(" ","")
# 泛音频率比、起音秒数、衰减、早反射间隔、反射量
COLOR = [
    ([(1,1),(2.01,.23),(3.98,.21),(6.1,.064)],.006,.54,.089,.16),
    ([(1,1),(2.002,.17),(3.04,.09),(5.17,.16),(7.21,.05)],.004,.67,.067,.11),
    ([(1,1),(1.998,.31),(4.06,.25),(7.8,.094)],.003,.36,.034,.07),
    ([(1,1),(1.006,.37),(2,.37),(3,.15),(4,.08)],.071,.72,.142,.22),
    ([(1,1),(1.998,.32),(2.006,.16),(3.008,.15),(4.02,.054)],.014,.44,.048,.045),
]
TAU=2*np.pi

def hz(note):
    return 440*2**((note-69)/12)

def events():
    assert len(MELODY)==len(BASS)==32
    for bar,line in enumerate(MELODY):
        assert len(line)==8
        for i,ch in enumerate(line):
            if ch in KEYS:
                hold=1
                while i+hold<8 and line[i+hold]=='-':
                    hold+=1
                yield bar*8+i,KEYS[ch],hold,[1,.68,.83,.72,.94,.75,.82,.62][i]

def noise(t,seed,band):
    rng=np.random.default_rng(seed)
    samples=rng.normal(size=len(t))
    return sosfilt(butter(2,band,fs=RATE,btype='bandpass',output='sos'),samples)

def voice(k,f,duration,seed,hit=False):
    ratios,attack,decay,_,_=COLOR[k]
    if hit:
        attack=min(attack,.0028)
        decay=[.044,.046,.038,.050,.036][k]
    t=np.arange(round(RATE*duration))/RATE
    phase=TAU*f*t
    if k==3:
        phase+=.045*np.sin(t*TAU*4.6)
    if hit and k==0:
        phase+=.36*(1-np.exp(-t*125))
    y=np.zeros_like(t)
    for r,a in ratios:
        y+=a*np.sin(phase*r)*np.exp(-t*(1+.34*(r-1))/decay)
    y*=1-np.exp(-t/attack)
    air=noise(t,seed,[440,2600+400*k])
    y+=air*(.07 if k==3 else .11)*np.exp(-t/(.29 if k==3 and not hit else .012))
    return y*np.minimum(1,t/.001)*np.minimum(1,(duration-t)/min(.12,duration*.33))**2

def place(buf,sample,at,gain,pan=0):
    start=int(at)%len(buf)
    n=min(len(sample),len(buf)-start)
    mix=sample[:,None]*gain*np.sqrt([1-pan,1+pan])
    buf[start:start+n]+=mix[:n]
    if n<len(sample):
        buf[:len(sample)-n]+=mix[n:]

def render(k):
    buf=np.zeros((LENGTH,2))
    for bar,chord in enumerate(BASS):
        root,fifth,third=VOICING[chord]
        at=bar*8*STEP
        if k<0:
            strength=.65 if 16<=bar<24 else 1
            # 弱拍保持呼吸，低音的二次泛音为小扬声器保留轮廓。
            for off,note,gain,pan in [(0,root,.62,0),(3,fifth,.29,-.18),(5,third,.21,.22)]:
                if off and (bar in [7,15,19,23,31] or (16<=bar<24 and off==3)):
                    continue
                t=np.arange(RATE*3)/RATE
                phase=TAU*hz(note)*t
                y=(np.sin(phase)+.35*np.sin(phase*2.001)+.12*np.sin(phase*3))*np.exp(-t/(.84 if off==0 else .55))
                y*=(1-np.exp(-t/.027))*np.clip(3-t,0,1)
                place(buf,y,at+off*STEP,gain*strength,pan)
        elif k!=4 and bar%2==1 and bar not in [7,15,23,31] and not 16<=bar<24:
            place(buf,voice(k,hz(third+7),.75,bar),at+6*STEP,.18,-.31)
    if k>=0:
        for step,note,hold,gain in events():
            wave=voice(k,hz(note),.375*hold+.62,step)
            pan=.11*np.sin(step*.81)
            place(buf,wave,step*STEP,gain,pan)
            echo,wet=COLOR[k][-2:]
            place(buf,wave,step*STEP+RATE*echo,gain*wet,.57)
            place(buf,wave,step*STEP+RATE*echo*1.41,gain*wet*.72,-.6)
    # 同轨跨边界回卷，静音区计入平均电平。
    buf*=min((.035 if k<0 else .041)/np.sqrt(np.mean(buf**2)),.49/abs(buf).max())
    return buf

# 同类音效五套等长。三档击中共用 D4 基频，音高由游戏的音级表控制。
LENS=dict(hit=.185, edge=.185, hair=.185, crack=.29, launch=.156, wall=.072,
          pad=.14, ball=.30, permanent=.30, temporary=.22, chain=.28,
          menu=.075, speed=.092, loss=1.14)

def effect(k,name):
    t=np.arange(round(RATE*LENS[name]))/RATE
    y=np.zeros_like(t)
    grit=noise(t,101+k,[550,3800])
    def add(start,note,amp,tail,percussion=True):
        i=round(start*RATE)
        a=voice(k,hz(note),min(tail,(len(t)-i)/RATE),i+note,percussion)
        y[i:i+len(a)]+=amp*a
    if name in ('hit','edge','hair'):
        add(0,62,1,.185)
        grade=['hit','edge','hair'].index(name)
        y+=.12*grade*np.sin(TAU*hz(62)*3*t)*np.exp(-t*36)
        y+=grit*(.095+.08*grade)*np.exp(-t*87)
        if grade==2:
            y+=np.where(t>.026,.32*grit*np.exp(-np.maximum(t-.026,0)*175),0)
    elif name=='crack':
        y+=grit*[.44,.55,.74,.31,.32][k]*np.exp(-t*35)
        add(.001,50,.91,.18)
        for i,n in enumerate([69,74,65,77]):
            add([.014,.042,.075,.119][i],n,[.34,.28,.17,.13][i],.121)
        if k==0:
            y+=.17*np.sin(TAU*(370*t+850*t*t))*np.exp(-12*t)
        elif k==2:
            y+=noise(t,71,[180,1130])*.82*np.exp(-21*t)
        elif k==3:
            y+=.3*np.sin(TAU*(440*t+325*t*t))*np.sin(np.pi*t/t[-1])**2
        elif k==4:
            y*=np.exp(-14*t)
    elif name=='loss':
        # 主题的下行收束，低 D 有中频倍音，后半句回到 D4。
        add(0,38,.76,.69,False)
        add(.003,50,.62,.53,False)
        for off,note,gain in [(.104,69,.48),(.257,67,.42),(.442,65,.41),(.626,62,.62)]:
            add(off,note,gain,.47,False)
    elif name in ('ball','permanent','temporary','chain'):
        a,b={'ball':(62,69),'permanent':(65,62),'temporary':(65,67),'chain':(60,55)}[name]
        add(0,a,.83,.14)
        add(.076 if name!='temporary' else .052,b,1,.215)
        if name=='chain': y+=grit*.49*np.exp(-24*t)
    else:
        base,sweep,decay={'launch':(172,1140,23),'wall':(216,-580,66),
                          'pad':(192,1340,28),'menu':(410,-620,63),'speed':(330,910,42)}[name]
        y+=np.sin(TAU*(base*t+sweep*t*t))*np.exp(-decay*t)
        y+=grit*(.4 if name=='launch' else .12)*np.exp(-decay*t)
        add(.002,55,.42,.071)
    y*=np.minimum(1,t/.001)*np.minimum(1,(t[-1]-t)/.018)
    y*=min(.117/np.sqrt(np.mean(y*y)),.55/np.max(abs(y)))
    return y

def encode(path,buf):
    subprocess.run(['ffmpeg','-v','error','-y','-f','f32le','-ar',str(RATE),'-ac','2',
                    '-i','pipe:0','-c:a','libvorbis','-q:a','3',str(path)],input=buf.astype('<f4').tobytes(),check=True)

if __name__=='__main__':
    OUT.mkdir(parents=True,exist_ok=True)
    encode(OUT/'bed.ogg',render(-1))
    for k,name in enumerate(NAMES):
        print(name,flush=True)
        encode(OUT/(name+'.ogg'),render(k))
        folder=OUT/name
        folder.mkdir(exist_ok=True)
        for key in LENS:
            wavfile.write(folder/(key+'.wav'),RATE,np.round(effect(k,key)*32767).astype('<i2'))
