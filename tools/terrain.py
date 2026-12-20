"""Build a periodic topographic survey for the Khepri basin.
Stored in RGBA8: height in 1/32 metres (big endian), exposed stone, ambient light.
No GIS, texture packs or other source assets are needed.
"""
from pathlib import Path
import numpy as np
from scipy.ndimage import gaussian_filter

DEST = Path(__file__).resolve().parents[1] / "game/assets/world"
DEST.mkdir(parents=True, exist_ok=True)
N, STEP = 4096, 6.0
L = N * STEP
TAU = 2 * np.pi
# Every site is also a designated level landing area in the simulation.
SITES = [(0, 0, 95, 112), (-4470, -3720, 84, 151),
         (6330, -4860, 86, 243), (5550, 4440, 75, 109),
         (-6660, 6240, 78, 180), (-1800, -9072, 86, 222),
         (9100, 7920, 80, 215), (540, 8490, 72, 100)]
PINNACLES = [(-750, -1070, 328, 410, 185), (-458, -937, 105, 125, 111),
             (1250, -1690, 630, 480, 300), (770, -1590, 142, 183, 228),
             (640, -1800, 75, 131, 161), (1560, -1260, 162, 200, 171),
             (-1360, 840, 430, 650, 288), (1040, 1235, 294, 190, 159),
             (-260, -2840, 95, 199, 220), (210, -3210, 180, 270, 264),
             (75, -3450, 115, 115, 195), (-187, -3260, 105, 245, 178),
             (3180, -280, 1000, 780, 491), (-3200, -1650, 365, 795, 353),
             (-5420, -3450, 446, 775, 319), (-6050, -3940, 279, 130, 198),
             (5300, 4260, 360, 300, 268), (5030, 4510, 120, 125, 190),
             (-3030, 3860, 280, 814, 306), (-6470, 5240, 160, 200, 194),
             (6600, -4560, 170, 180, 227), (6890, -4900, 171, 178, 278),
             (8340, 7500, 570, 167, 355), (8060, 7930, 145, 168, 208)]

def mix(a, b, t):
    return a + (b-a)*t

def ramp(a, b, x):
    t = np.clip((x-a)/(b-a), 0, 1)
    return t*t*(3 - 2*t)

def noise(u, v, size, seed, ny=None):
    """Seamless gradient-interpolated random field."""
    nx, ny = size, ny or size
    rng = np.random.default_rng(seed)
    a = rng.uniform(-1, 1, size=(ny, nx)).astype('f4')
    x, y = nx*u, ny*v
    i, j = np.floor(x), np.floor(y)
    fx, fy = x-i, y-j
    fx = fx**3*(fx*(fx*6-15)+10)
    fy = fy**3*(fy*(fy*6-15)+10)
    i, j = i.astype('i4')%nx, j.astype('i4')%ny
    i1, j1 = (i+1)%nx, (j+1)%ny
    return mix(mix(a[j, i], a[j, i1], fx), mix(a[j1, i], a[j1, i1], fx), fy)

def dune(t, k=0.68):
    # Shallow windward slope and steep slip face with a rounded foot.
    p = t - np.floor(t)
    q = np.minimum(p/k, (1-p)/(1-k))
    return np.power(.5 - .5*np.cos(np.pi*q*.80), 1.12)

def field(x, z):
    u, v = x/L+.5, z/L+.5
    warp = noise(u,v,26,19) + .4*noise(u,v,63,10) + .1*noise(u,v,202,7)
    wu, wv = u + .004*warp, v + .0033*noise(u,v,33,37)
    lo = noise(wu, wv, 9, 903)
    sub = noise(wu, wv, 23, 740)
    fine = noise(wu,wv,109,33)
    small = noise(wu,wv,358,35)
    central = np.hypot(x,z)
    erg = np.maximum(.8*ramp(3800,900,central), ramp(-.61,.55,lo+.28*sub))
    phase = 49*u+91*v + warp*.87 + .16*fine + .85*sub
    # Interference of two sand ridges gives merged crests and lee basins.
    a = dune(phase+.4*noise(u,v,66,552), .73)
    b = dune(4*u+112*v+.92*warp+.22*fine-.6*sub, .71)
    crescent = mix(a, np.maximum(.74*b, a), ramp(-.65,.35,sub))
    sand = 97 + 31*lo + 14*sub + 4.4*fine
    sand += erg*(58*crescent + 10*dune(115*u+177*v+.7*warp+.2*small, .7))
    sand += (1.1+3.5*erg)*small + .75*noise(u,v,800,862)
    # Broad mountain belts intersect fractured tablelands.
    ridge = np.abs(noise(wu,wv,7,47) - .23*sub)
    mask = ramp(3200,6150,central)*ramp(.44,.018,ridge)
    folds = 1-np.abs(noise(wu,wv,42,66)+.2*fine)
    mountains = mask*(250 + 370*folds + 135*sub + 303*(1-ridge))
    uplift = noise(wu,wv,13,121)+.25*lo+.11*fine
    h = ramp(2200,5100,central)*ramp(.18,.69,uplift)
    plateau = h*(161 + 250*ramp(.54,.66,uplift) + 155*ramp(.61,.92,uplift))
    # Cut a narrow, traversable channel through the northern bluff.
    valley_x = x - 750*np.sin(z*.00134+1.8) - 215*np.sin(z*.0032) - 67*warp
    bank_d = np.abs(valley_x)
    valley = ramp(-1840,-3410,z)*ramp(-8060,-6500,z)*ramp(2900,1390,bank_d)
    bank = ramp(75,342,bank_d+22*fine+15*small)
    fault = valley*(121*bank + 194*ramp(.36,.69,bank)+130*ramp(320,800,bank_d))
    rock = np.maximum(mountains, plateau)*(1-valley*(1-bank))
    rock = np.maximum(rock, fault)
    # Local sandstone outcrops with eroded rims.
    for px,pz,sx,sz,sz_y in PINNACLES:
        if z[0,0] > pz+sz*2 or z[-1,0] < pz-sz*2:
            continue
        r = np.hypot((x-px)/sx, (z-pz)/sz)
        r += fine*.188+small*.081+warp*.19
        body = .22*ramp(1.37,.48,r)+.5*ramp(.89,.64,r)+.18*ramp(.71,.28,r)
        body += .1*ramp(.56,.51,r)
        rock = np.maximum(rock, sz_y*body)
    rock_mask = ramp(3,56,rock)
    fracture = noise(wu,wv,720,113)+.62*noise(wu,wv,1545,881)
    relief = 11.3*small + 21.6*fine + 6.4*fracture
    rock += rock_mask*(relief*(.9+rock/560)+np.sin((sand+rock)*.19)*2)
    ground = sand + rock
    for px,pz,r,h in SITES:
        d = np.hypot(x-px,z-pz)
        f = ramp(r,2.9*r,d)
        ground = mix(h,ground,f)
        rock_mask *= f
    return np.clip(ground, 5, 2010),rock_mask

def build():
    height = np.empty((N,N), dtype='f4')
    rock = np.empty_like(height)
    pos = (np.arange(N, dtype='f4')-N//2)*STEP
    for i in range(0, N, 256):
        print('Terrain strip', i//256+1, '/', N//256, flush=True)
        height[i:i+256], rock[i:i+256] = field(pos[None,:],pos[i:i+256,None])
    shade = np.full_like(height, .96)
    for blur, weight in [(1.7,.035),(5.0,.012),(18,.004)]:
        shade += np.clip((height - gaussian_filter(height, blur, mode='wrap'))*weight,-.20,.045)
    values = np.rint(height*32).astype('u2')
    data = np.empty((N,N,4),'u1')
    data[:,:,0] = values>>8
    data[:,:,1] = values&255
    data[:,:,2] = np.clip(rock*255,0,255)
    data[:,:,3] = np.clip(shade*255,0,255)
    data.tofile(DEST/'land.bin')
    print('elevations', height.min(), height.mean(), height.max(), 'centre', height[N//2,N//2])

def detail():
    k = 1024
    t = np.arange(k,dtype='f4')/k
    x, y = t[None,:], t[:,None]
    n = lambda count,seed: noise(x,y,count,seed)
    flow = n(4,8) + .45*n(12,32) + .08*n(26,733)
    f = 32*y+14*x+1.17*flow+.10*n(52,20)
    ripples = dune(f,.61)+.28*dune(7*x+57*y+.8*flow+.11*n(65,47),.65)
    ripples += .1*n(114,23)+.098*n(356,50)
    windswept = noise(x,y,15,223,146)+.22*n(144,390)
    rough = sum(noise(x,y,2**i,i*271)*.68**(i-1) for i in range(2,10))
    grit = np.random.default_rng(2708).uniform(0,1,(k,k))
    detail = np.stack([np.clip(.45+.33*(np.roll(ripples,1,0)-np.roll(ripples,-1,0))*4,0,1),
                       .5+.42*windswept, .5+.27*rough, grit],axis=2)
    np.clip(detail*255,0,255).astype('u1').tofile(DEST/'grain.bin')

if __name__=='__main__':
    build()
    detail()
