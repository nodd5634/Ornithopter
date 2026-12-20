"""Generate shaded contour-chart RGB data from the physical height survey."""
from pathlib import Path
import numpy as np
from scipy.ndimage import gaussian_filter
root = Path(__file__).resolve().parents[1]/'game/assets/world'
land=np.fromfile(root/'land.bin','u1').reshape(4096,4096,4)
h=land[:,:,0].astype('f4')*8+land[:,:,1]/32
h=gaussian_filter(h,2.3,mode='wrap').reshape(1024,4,1024,4).mean((1,3))
z,x=np.gradient(h,24.)
light=np.clip((.64+x*.82+z*.67)/np.sqrt(1+x*x+z*z),.06,1.)
warm=np.clip((h-62)/690,0,1)**.71
shading=(.4+.69*light)
lo=np.array([22.,38.,43.])
hi=np.array([169.,124.,74.])
rgb=lo+(hi-lo)*warm[:,:,None]
slope=np.sqrt(z*z+x*x)
def line(step,limit):
    separation=np.abs(h/step-np.rint(h/step))*step
    return np.clip(1-separation/(limit+1.*slope),0,1)
contour=line(30,1.43)*.18+line(150,3.54)*.23
grain=np.random.default_rng(40314).uniform(-2.8,2.8,h.shape)
rgb=rgb*shading[:,:,None]+(contour*113+grain+np.clip((light-.56)*57,-25,30))[:,:,None]
np.clip(rgb,0,255).astype('u1').tofile(root/'chart.bin')
