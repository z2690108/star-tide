"""对导入前的最终 Ogg 做三频分析。先运行 tidesong.py，随后在仓库根目录运行本脚本。"""
from pathlib import Path
import subprocess
import numpy as np
from tidesong import NAMES, OUT, RATE, LENGTH, events

STEP = RATE//20
BANDS = [(35,200),(200,1700),(1700,7800)]


def analyze(name):
    pcm=subprocess.check_output(["ffmpeg","-v","error","-i",str(OUT/(name+".ogg")),
                                 "-ac","1","-f","f32le","-"])
    x=np.frombuffer(pcm,dtype="<f4")
    print(name,len(x),"rms",round(20*np.log10(np.std(x)),2),"seam",abs(x[0]-x[-1]))
    assert len(x)==LENGTH
    freq=np.fft.rfftfreq(2*STEP,1/RATE)
    frames=np.lib.stride_tricks.sliding_window_view(np.pad(x,STEP,mode="wrap"),2*STEP)[0:-1:STEP]
    power=abs(np.fft.rfft(frames*np.hanning(2*STEP)))
    return np.stack([np.linalg.norm(power[:,(freq>=a)&(freq<b)],axis=1) for a,b in BANDS],axis=1)


if __name__=="__main__":
    print("主旋律事件",len(list(events())))
    data=np.stack([analyze(n) for n in ['bed']+NAMES])
    data=np.clip(data/np.percentile(data,99,axis=(0,1)),0,1)
    rows=["extends RefCounted","# 共用低声部及五章旋律，统一参考电平。每帧打包低、中、高三段。",
          "const RATE = 20","const DATA = ["]
    for track in data:
        rows.append("[")
        for i in range(0,len(track),16):
            nums=[(int(a*255)<<16)|(int(b*255)<<8)|int(c*255) for a,b,c in track[i:i+16]]
            rows.append("\t"+",".join(map(str,nums))+",")
        rows.append("],")
    Path("art/envelope.gd").write_text("\n".join(rows+["]",""]),encoding="utf-8")
