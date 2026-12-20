"""Original offline sound design. Python + NumPy + SciPy + FFmpeg (Vorbis)."""
from pathlib import Path
import os
import subprocess
import shutil
import numpy as np
from scipy.signal import butter, sosfilt

OUT = Path(__file__).resolve().parents[1]/'game/assets/sound'
OUT.mkdir(parents=True,exist_ok=True)
FFMPEG = os.environ.get('FFMPEG') or shutil.which('ffmpeg')
if not FFMPEG:
    from imageio_ffmpeg import get_ffmpeg_exe
    FFMPEG=get_ffmpeg_exe()
RATE = 32000
TAU = 2*np.pi
rng = np.random.default_rng(74139)

def time(seconds):
    return np.arange(round(seconds*RATE),dtype=np.float64)/RATE

def sine(f, t, phase=0):
    return np.sin(TAU*f*t + phase)

def chirp(t, start, end, decay):
    return np.sin(TAU*(end*t+(start-end)*decay*(1.-np.exp(-t/decay))))

def smooth(f, hz, kind='lowpass', order=2):
    return sosfilt(butter(order,hz,btype=kind,fs=RATE,output='sos'),f)

def noise(t, lo, hi):
    sig = smooth(rng.normal(0,1,len(t)),[lo,hi],'bandpass')
    return sig / (np.std(sig)+1.e-9)

def attack(t, sec):
    return np.clip(t/sec,0.,1.)**1.37

def adsr(t,a,b,d):
    return attack(t,a)*np.minimum(1.,np.exp(-(t-b)/d))

def stereo(x,offset=.016, amount=.22):
    y = np.roll(x,int(RATE*offset))
    z = np.roll(x,int(RATE*offset*1.87))
    return np.stack([x+y*amount, x+z*amount],-1)

def reverb(x,wet=.28,extent=.74):
    # Early wall reflections followed by dispersed, damped grains.
    y = np.zeros_like(x)
    for i in range(27):
        dt = (.009+i*.0097+i*i*.00067)*extent
        j=int(dt*RATE)
        if j<len(x):
            y[j:]+=x[:-j]*rng.choice([-1,1])*np.exp(-dt/(.36*extent))
    return x+smooth(y,3550)*wet*.42

def save(name,x,peak=.86,loop=False,cross=.16):
    if x.ndim==1:
        x=x[:,None]
    x=x-np.mean(x,axis=0)
    if loop:
        k=min(len(x)//4,int(cross*RATE))
        # Rotate the tail to the head with an equal-power splice.
        w=np.linspace(0,np.pi/2,k)[:,None]
        x[:k]=x[:k]*np.sin(w)+x[-k:]*np.cos(w)
        x=x[:-k]
    else:
        k=min(96,len(x)//3)
        x[:k]*=np.linspace(0,1,k)[:,None]
        k=min(1300,len(x)//4)
        x[-k:]*=np.linspace(1,0,k)[:,None]
    x=np.tanh(x/(np.std(x)+.00001)*.247)
    x=x/(np.max(np.abs(x))+.00001)*peak
    args=[FFMPEG,'-hide_banner','-loglevel','error','-y','-f','f32le','-ar',str(RATE),'-ac',str(x.shape[1]),'-i','-','-c:a','libvorbis','-q:a','5',str(OUT/(name+'.ogg'))]
    subprocess.run(args,input=x.astype('<f4').tobytes(),check=True)
    print('%-12s %6.2f s' % (name,len(x)/RATE),flush=True)

def loops():
    t=time(6.25)
    vibrato=.104*sine(1.14,t)+.052*sine(11.26,t)
    carrier=58.65*t*TAU+vibrato
    grumble=noise(t,33,188)*.48+noise(t,313,1211)*.089
    x=.69*np.sin(carrier)+.29*np.sin(carrier*1.991)+.21*np.sin(carrier*3.011)+grumble
    x+=.099*np.sin(carrier*7.494)+.056*np.sin(carrier*11.979)+noise(t,1940,4780)*.033
    x*=.93+.061*sine(18.5,t)+.036*sine(37.55,t)
    save('rotor',stereo(x,.0064,.29),.78,True,.25)
    t=time(3.25)
    # A four-hertz reference loop is time-scaled by measured stroke rate.
    def edge(t,shift):
        phase=(t+shift)%.25
        puff=attack(phase,.028)*np.exp(-phase*22.7)
        thunk=attack(phase,.004)*np.exp(-phase*42.)
        body=chirp(phase,171,55,.023)*1.55+noise(t,68,347)
        up=(phase+.105)%.25
        sweep=noise(t,392,1922)*.36 + noise(t,44,241)*.61
        return puff*body+thunk*noise(t,730,3190)*.218+sweep*attack(up,.072)*np.exp(-up*11.8)
    wing1=edge(t,0.)
    wing2=edge(t,.071)
    save('wings',np.stack([wing1+wing2*.61,wing2+wing1*.69],-1),.88,True,.25)
    t=time(12.5)
    wind=(noise(t,36,278)*.73+noise(t,190,1720)*.34+noise(t,2260,6530)*.1)
    mod=.76+.12*sine(.22,t)+.07*sine(.79,t)+.039*sine(1.489,t)
    save('wind',stereo(wind*mod,.014,.52),.82,True,.5)
    t=time(17.5)
    gust=.5+.19*sine(.31,t)+.13*sine(.216,t)+.08*sine(1.367,t)
    storm=noise(t,39,157)*(.8+gust)+noise(t,155,1298)*gust+noise(t,1310,6730)*(.12+gust**3)
    storm+=.114*sine(219,t,4.*sine(.104,t))*gust+.122*sine(326,t,7*sine(.233,t))*(1.-gust)
    for j in range(380):
        start=int(rng.uniform(.0,17.4)*RATE)
        sp=time(rng.uniform(.014,.06))
        storm[start:start+len(sp)]+=noise(sp,1300,7800)*.48*np.exp(-sp*156.)
    save('storm',stereo(storm,.034,.57),.84,True,.5)
    t=time(6.5)
    hum=.23*noise(t,52,112)+.17*noise(t,288,722)+.31*sine(88.11,t)+.22*sine(88.53,t)
    hum+=.046*sine(529.,t)+.019*sine(1108.,t)
    save('cabin',stereo(hum),.52,True,.5)
    t=time(8.5)
    low=noise(t,21,83)*.92+noise(t,87,248)*.27+sine(44,t,1.4*sine(1.66,t))*.4
    save('subsurface',stereo(low*(.67+.31*sine(.74,t)),.024,.41),.85,True,.5)
    t=time(3.5)
    wave=.41*sine(196.,t)+.22*sine(199.,t)+.087*sine(393.,t)+.046*noise(t,130,740)
    save('field',stereo(wave*(.72+.28*sine(1.19,t))),.55,True,.5)

def rack():
    for name,sec,f0,f1 in [('extend',1.24,173.,487.),('fold',1.09,461.,122.),('gear',1.06,318.,158.)]:
        t=time(sec)
        z=t/sec
        motor=chirp(t,f0,f1,sec*.38)
        motor+=.17*chirp(t,f0*3.,f1*3.,sec*.386)+noise(t,221,1183)*.53
        main=motor*adsr(z,.081,.684,.056)*.7+noise(t,74,282)*adsr(z,.19,.65,.116)
        main+=.28*noise(t,1200,3660)*np.maximum(0,sine(31,t))**5*adsr(z,.11,.634,.06)
        for q in [.018,.09,.736,.818]:
            u=np.maximum(t-sec*q,.0)
            bang=chirp(u,368.,66.,.021)*2.4+noise(t,620,3200)*.81+noise(t,90,425)*3.
            main+=bang*attack(u,.003)*np.exp(-u*36.)
        save(name,stereo(reverb(main,.21)),.9)
    for name,sec,amp in [('land',.77,1.),('hit',.61,2.2),('gun',.34,1.7),('enemy',.51,1.1)]:
        t=time(sec)
        m=1.4 if name=='gun' else 1.
        u=np.maximum(t-.052,.0)
        x=(1.3*chirp(t,206*m,52*m,.029)+noise(t,58,263)*1.24)*np.exp(-t*(11.*m))
        x+=noise(t,690,4800)*amp*np.exp(-t*43.)
        x+=attack(u,.003)*(noise(t,415,1562)*.82+1.6*chirp(u,753,164,.007))*np.exp(-u*31.)
        save(name,reverb(x,.46,sec*.87),.97)
    for name,base in [('launch',230),('hunter',408),('flare',520)]:
        t=time(1.64)
        env=adsr(t,.013,.193,.273)
        fizzle=(noise(t,79,324)*.88+noise(t,424,2682)*.63+noise(t,3770,8900)*.18)
        x=(fizzle+chirp(t,base,71.,.277)*.68)*env
        x+=.92*noise(t,240,7285)*np.exp(-t*26.)
        if name=='flare':
            x=noise(t,1519,8910)*.84*adsr(t,.02,.126,.307)+x*.36
        if name=='hunter':
            x+=sine(746,t)*adsr(t,.02,.174,.07)*.36
        save(name,stereo(reverb(x,.18)),.94)
    t=time(.262)
    ray=chirp(t,2310.,356.,.021)+.41*sine(951.,t)+.21*noise(t,2600,9300)+.19*noise(t,62,608)
    save('laser',reverb(ray*attack(t,.002)*np.exp(-t*27.)),.76)
    for name,length,timbre in [('blast',2.6,1.02),('destroy',4.0,.81),('breach',4.6,.61),('tremor',3.7,.46)]:
        t=time(length)
        x=noise(t,24,110)*.56*np.exp(-t*1.4)+noise(t,380,1728)*.051*np.exp(-t*1.1)
        grains=7 if name in ['blast','destroy'] else 24
        for j in range(grains):
            start=t[0] if j==0 else rng.uniform(.04,.87 if grains==7 else 3.)
            u=np.maximum(t-start,0.)
            lo=(chirp(u,rng.uniform(177.,251.)*timbre,39.,.031)+noise(t,39,172)*1.11)*np.exp(-u*5.72)
            crack=noise(t,530,6200)*np.exp(-u*15.)*.67*timbre
            x+=attack(u,.003)*(lo+crack)*(2. if j==0 else .68)
        if name=='breach':
            x+=.86*chirp(t,121.,43.,.571)*adsr(t,.27,1.19,.57)
        save(name,stereo(reverb(x,.35,1.27),.026,.47),.981)
    t=time(.65)
    x=(chirp(t,1780.,174.,.12)*.54+noise(t,731,1743)*.58+noise(t,40,149)*.49)*np.exp(-t*8.4)
    save('absorb',reverb(x),.76)

def tones():
    tones={'alert':[712,508],'lock':[1108,1479],'inbound':[963,774,963,774],
           'select':[689],'ping':[869,581],'shield_on':[221,329,493],'shield_off':[493,329,221],
           'pass':[493.88,659.25,987.76],'ui':[427.],'accept':[587.33,880.],'back':[503.,329.63],
           'win':[220.,329.63,493.88,659.25,880.],'lose':[261.63,246.94,196.,146.83]}
    for name,notes in tones.items():
        ui=name in ['ui','accept','back','select']
        gap=.058 if ui else .129
        t=time(len(notes)*gap+(.071 if ui else .47))
        x=np.zeros_like(t)
        for j,hz in enumerate(notes):
            u=np.maximum(t-gap*j,0.)
            x+=(sine(hz,u)+.18*sine(hz*2.01,u)+.09*sine(hz*3.04,u))*adsr(u,.004,gap*.435,.027 if ui else .084)
        save(name,reverb(x,.11),.413 if ui else .51)

def music():
    # Original slow eight-bar soundscape "Dawn over Khepri".
    t=time(65.)
    x=np.zeros((len(t),2))
    def voice(start,duration,hz,amp=.2,pan=0.,kind=0):
        i=int(start*RATE)
        tt=t[:min(len(t)-i,int(duration*RATE))]
        if len(tt)==0:
            return
        base=TAU*hz*tt+.13*sine(.31,tt)+.044*sine(2.61,tt)
        tone=np.sin(base)
        if kind==0:
            tone+=.32*np.sin(base*2.002)+.17*np.sin(base*3.004)+.12*np.sin(base*3.991)
            tone+=.11*sine(hz*.991,tt)+.047*noise(tt,334.,1244.)
            tone*=adsr(tt,1.98,duration*.64,.74)*(.87+.08*sine(.377,tt))
        elif kind==1:
            tone+=.28*np.sin(base*2.)+.084*np.sin(base*4.27)+.06*noise(tt,534,2061)
            tone*=adsr(tt,.46,duration*.4,.57)
        elif kind==2:
            tone+=.32*np.sin(base*2.735)+.19*np.sin(base*4.709)+.11*noise(tt,580.,4611.)*np.exp(-21.*tt)
            tone*=attack(tt,.006)*np.exp(-tt*1.51)
        else:
            tone=(chirp(tt,119.,hz,.04)*1.1+.41*noise(tt,64,264))*attack(tt,.004)*np.exp(-tt*5.46)
        tone*=amp*np.clip((duration-tt)/.37,0,1)
        x[i:i+len(tt),0]+=tone*(1.-pan*.68)
        x[i:i+len(tt),1]+=tone*(1.+pan*.68)
    progression=[(55.,82.41,164.81),(55.,87.31,130.81),(65.41,98.,146.83),(49.,73.42,164.81),
                 (55.,82.41,123.47),(43.65,65.41,130.81),(49.,73.42,146.83),(55.,82.41,110.)]
    for bar,notes in enumerate(progression):
        start=bar*8.
        for j,f in enumerate(notes):
            voice(start+.12*j,12.,f,(.26,.113,.081)[j],(-.14,.53,-.43)[j])
        voice(start+.53,2.,42.,.285,0.,3)
        if bar>1:
            voice(start+4.24,2.,59.,.136,.37,3)
            voice(start+5.05,2.,41.,.147,-.16,3)
        for j in range(3):
            voice(start+1.1+j*1.8,3.85,notes[j]*4.,.038,(-1)**j*.5,2)
    for start,dur,hz in [(6.,4.,220.),(9.75,3.3,246.94),(12.4,5.34,329.63),(17.,3.5,293.66),
                         (21.,5.,196.),(29.,3.45,164.81),(33.4,6.,220.),(39.7,4.,329.63),
                         (43.,4.,349.23),(48.,7.,293.66),(54.,3.5,246.94),(57.,5.,220.)]:
        voice(start,dur,hz,.094,-.167,1)
    for j in range(2):
        x[:,j]=reverb(x[:,j],.48,3.97)
    x*=np.minimum(1.,np.clip((65.-t)/3.,0.,1.))[:,None]
    save('horizon',x,.82,True,1.)

if __name__=='__main__':
    loops()
    rack()
    tones()
    music()
