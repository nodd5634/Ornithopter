"""Original wing thrum and burrower call. NumPy only; writes 16-bit loopable WAV.

thrum: eight membranes beating 16 times a second. Each beat is a low air thump plus
a rattle of the skin, and the pairs are slightly detuned so the drone breathes.
groan: the burrower, a long subsonic slide with sand hissing off the hide.
"""
from pathlib import Path
import wave
import numpy as np

OUT = Path(__file__).resolve().parents[1]/'game/assets/sound'
RATE = 32000
TAU = 2*np.pi
rng = np.random.default_rng(90817)

def band(n, lo, hi, tilt=0.):
    """Periodic coloured noise: shaped in the frequency domain, so it loops exactly."""
    f = np.fft.rfftfreq(n, 1/RATE)
    gain = 1/(1+(lo/np.maximum(f, 1e-3))**6)/(1+(f/hi)**6)*np.maximum(f, 1.)**tilt
    x = np.fft.irfft(gain*np.exp(1j*rng.uniform(0, TAU, len(f))), n)
    return x/np.std(x)

def save(name, x, peak):
    x = x-np.mean(x, axis=0)
    x = np.tanh(x/np.std(x)*.42)
    x *= peak/np.max(np.abs(x))
    with wave.open(str(OUT/(name+'.wav')), 'wb') as w:
        w.setnchannels(x.shape[1]); w.setsampwidth(2); w.setframerate(RATE)
        w.writeframes((x*32767).astype('<i2').tobytes())
    mono = x.mean(1)
    spec = np.abs(np.fft.rfft(mono))**2
    f = np.fft.rfftfreq(len(mono), 1/RATE)
    seam = np.abs(x[0]-x[-1]).max()/(np.abs(np.diff(x, axis=0)).max()+1e-9)
    print('%-6s %.2fs peak %.3f rms %.3f centroid %.0f Hz  <120Hz %.0f%%  seam %.2f' % (
        name, len(x)/RATE, np.abs(x).max(), np.sqrt(np.mean(x**2)), (spec*f).sum()/spec.sum(),
        100*spec[f < 120].sum()/spec.sum(), seam))

def thrum():
    seconds = 4.
    n = int(seconds*RATE)
    t = np.arange(n)/RATE
    # Whole beats in the loop keep every pair periodic while they drift apart.
    out = np.zeros((n, 2))
    for beats, pan, amp, lag in [(64, -.7, 1., 0.), (64, .7, 1., .31), (65, -.35, .72, .5), (63, .35, .72, .77)]:
        ph = (t*beats/seconds+lag) % 1.
        jitter = 1+.10*np.interp(t, np.linspace(0, seconds, beats+1), np.r_[(j := rng.normal(size=beats)), j[0]])
        thump = np.exp(-ph*7.5)*(1-np.exp(-ph*70.))
        rattle = np.exp(-((ph-.17)/.085)**2)+.55*np.exp(-((ph-.62)/.10)**2)
        cycles = np.round(np.array([52., 78., 104.])*seconds)
        body = sum(a*np.sin(TAU*c*t/seconds+lag*k) for a, c, k in zip([1., .5, .34], cycles, [3., 5., 7.]))
        skin = band(n, 230, 780)*.5+band(n, 900, 2300)*.17
        buzz = np.sin(TAU*np.round(208*seconds)*t/seconds+1.6*np.sin(TAU*ph))*.24
        voice = amp*jitter*(thump*(1.7*body+.6*band(n, 40, 170))+rattle*(skin+buzz))
        out += voice[:, None]*np.array([np.sqrt((1-pan)/2), np.sqrt((1+pan)/2)])
    save('thrum', out, .8)

def groan():
    seconds = 6.5
    n = int(seconds*RATE)
    t = np.arange(n)/RATE
    z = t/seconds
    pitch = 34+17*np.sin(np.pi*z)**2-9*z+1.6*np.sin(TAU*.8*t)
    ph = TAU*np.cumsum(pitch)/RATE
    env = np.sin(np.pi*np.clip(z, 0, 1))**.7*(.75+.25*np.sin(TAU*2.6*t+2*np.sin(TAU*.31*t)))
    growl = np.sin(ph)+.62*np.sin(2.01*ph+.7*np.sin(ph*.5))+.34*np.sin(3.02*ph)+.2*np.sin(5.03*ph+np.sin(ph))
    # A throat over the rumble: small speakers cannot play the slide itself, but the
    # ear rebuilds it from its upper harmonics.
    throat = sum(np.sin(k*ph+.9*np.sin(ph*.5+k))*(np.exp(-((k*pitch-330)/120)**2)+.6*np.exp(-((k*pitch-780)/210)**2)) for k in range(5, 32))
    growl = growl+.42*throat*(.6+.4*np.sin(TAU*5.3*t+np.sin(TAU*.7*t)))
    left = env*(growl+.5*band(n, 26, 120))+.20*band(n, 900, 5200)*z*(1-z)*3
    right = env*(growl+.5*band(n, 26, 120))+.20*band(n, 900, 5200)*z*(1-z)*3
    x = np.stack([left, right], 1)
    fade = np.minimum(1, np.minimum(t/.25, (seconds-t)/.6))[:, None]
    save('groan', x*fade, .9)

if __name__ == '__main__':
    thrum()
    groan()
