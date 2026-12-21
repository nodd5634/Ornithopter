"""Additional S-08 service, bay and damage sounds. Run beside sound.py."""
from sound import attack, chirp, noise, np, reverb, save, sine, stereo, time, rng

def clack(t, start, tone=112):
    x = np.maximum(t-start,0)
    return (x>0)*attack(x,.001)*(chirp(x,3*tone,tone,.009)*np.exp(-x*21)+
        .64*noise(t,480,6500)*np.exp(-x*73)+.17*sine(10*tone,x)*np.exp(-x*31))

def build():
    for opening in (False,True):
        t=time(.86)
        span=.41 if opening else .54
        env=attack(t,.042)*np.exp(-np.maximum(t-span,0)*49)
        a,b=(192,402) if opening else (377,121)
        servo=.13*chirp(t,a,b,.21)+.06*chirp(t,a*3.01,b*3,.24)
        motor=(servo+.081*noise(t,250,2600)+.18*sine(71,t))*env
        x=motor+.46*clack(t,.006)+.69*clack(t,span,92)+.3*clack(t,span+.053,162)
        save('bay_open' if opening else 'bay_close',stereo(reverb(x,.15,.23)),.77)
    for name,base in [('drop',81),('lob',54),('fracture',193)]:
        t=time(1.2)
        x=clack(t,.002,base)+.42*clack(t,.063,base*2)
        x+=.62*chirp(t,221,base,.019)*np.exp(-t*9)*attack(t,.008)
        x+=noise(t,48,1081)*.37*np.exp(-t*7)*attack(t,.016)
        if name=='fracture':
            for stamp in sorted(rng.uniform(.01,.45,10)):
                x+=clack(t,stamp,rng.uniform(236,510))*.39
        save(name,stereo(reverb(x,.28,.74)),.78)

if __name__=='__main__': build()
