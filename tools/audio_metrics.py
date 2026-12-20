"""Measure the actual offline game audio mix from a movie capture."""
from pathlib import Path
import json,sys,subprocess,os,shutil
import numpy as np

def ffmpeg():
    binary=os.environ.get('FFMPEG') or shutil.which('ffmpeg')
    if binary:
        return binary
    from imageio_ffmpeg import get_ffmpeg_exe
    return get_ffmpeg_exe()

def measure(source):
    p=subprocess.run([ffmpeg(),'-v','error','-i',source,'-vn','-f','f32le','-ar','32000','-ac','2','-'],stdout=subprocess.PIPE,check=True)
    x=np.frombuffer(p.stdout,'<f4').reshape(-1,2)
    peak=np.max(np.abs(x))
    y=x[:len(x)//3200*3200].reshape(-1,3200,2)
    energy=np.abs(np.fft.rfft(y*np.hanning(3200)[None,:,None],axis=1))**2
    db=lambda value: round(float(20.*np.log10(value+1e-12)),2)
    return dict(seconds=round(len(x)/32000.,3),peak_dbfs=db(peak),rms_dbfs=db(np.sqrt(np.mean(x**2))),
        clipped=int(np.sum(np.abs(x)>.9998)),stereo_rms_db=db(np.std(x[:,0]-x[:,1])),
        high_band_fraction=round(float(np.sum(energy[:,260:])/np.sum(energy)),6),
        active_tenths=int(np.sum(np.max(np.abs(y),axis=(1,2))>.0003)))

if __name__=='__main__':
    print(json.dumps({str(Path(path).name):measure(path) for path in sys.argv[1:]},indent=2))
