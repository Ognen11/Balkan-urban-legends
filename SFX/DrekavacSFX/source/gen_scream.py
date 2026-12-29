"""Drekavac scream generator. Layers: synthetic child/woman shriek (glottal source + formants,
with the 50-120 Hz roughness that makes a real scream alarming), subharmonic growl, squeal,
the creature's earlier recorded scream and roar for flesh, sub hit, forest echo.
usage: python -I gen_scream.py <src_dir with s1.wav,s4.wav> <out_dir>"""
import sys, numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt, sosfiltfilt, fftconvolve, lfilter
SR=44100
src,out=sys.argv[1],sys.argv[2]
def load(p):
    r,x=wavfile.read(p); x=x.astype(np.float64)/32768; return x/np.max(np.abs(x))
def bp(x,lo,hi,o=2): return sosfilt(butter(o,[lo,hi],'band',fs=SR,output='sos'),x)
def lp(x,f,o=2): return sosfilt(butter(o,f,'low',fs=SR,output='sos'),x)
def hp(x,f,o=2): return sosfilt(butter(o,f,'high',fs=SR,output='sos'),x)
def curve(t,pts):
    a=np.array(pts,float); return np.interp(t,a[:,0],a[:,1])
def smooth_noise(n,f,rng):
    k=int(n*f/SR)+4; return np.interp(np.linspace(0,k-2,n),np.arange(k),rng.standard_normal(k))
def norm(x): return x/(np.max(np.abs(x))+1e-9)
def resample(x,rate):
    return np.interp(np.arange(0,len(x)-1,rate),np.arange(len(x)),x)
def place(n,x,at,g):
    y=np.zeros(n); i=int(at*SR); m=min(n-i,len(x)); y[i:i+m]=x[:m]*g; return y
def formants(x,t,scale):
    # time-varying two-pole resonators, run in 12 ms blocks with carried state
    B=512; y=np.zeros_like(x)
    F=[(curve(t,[(0,780),(.6,1180),(2.2,980),(3.2,1280),(4.6,720),(7.5,620)])*scale,110,1.0),
       (curve(t,[(0,1500),(.6,1850),(2.2,1550),(3.2,2050),(4.6,1300),(7.5,1200)])*scale,150,.8),
       (np.full_like(t,3150)*scale,210,.95),(np.full_like(t,4350)*scale,300,.6)]
    for f,bw,g in F:
        r=np.exp(-np.pi*bw/SR); zi=np.zeros(2)
        for i in range(0,len(x),B):
            w=2*np.pi*f[i]/SR
            y[i:i+B]+=0  # keep length
            s,zi=lfilter([(1-r)*np.sqrt(1+r*r-2*r*np.cos(2*w))],[1,-2*r*np.cos(w),r*r],x[i:i+B],zi=zi)
            y[i:i+B]+=g*s
    return y
def voice(t,f0,rng,rough,chaos,sub,scale=1.0):
    n=len(t)
    jit=1+.012*smooth_noise(n,38,rng)*(1+3*chaos)+.02*smooth_noise(n,9,rng)
    ph=np.cumsum(f0*jit)/SR; p=ph%1.0
    # pressed glottal pulse: fast closure gives the hard bright edge of a real scream
    g=np.where(p<.55,.5*(1-np.cos(np.pi*p/.55)),np.where(p<.66,np.cos(np.pi*(p-.55)/.22),0))
    g=np.diff(g,prepend=0)*20
    half=.5+.5*np.sign(np.sin(np.pi*ph)); third=.5+.5*np.cos(2*np.pi*ph/3)
    g*=1-sub*(.55*half+.35*third)                     # period doubling / tripling: torn vocal folds
    n1=rng.standard_normal(n); g+=.22*n1*(.3+g.clip(0))*(1+2.5*chaos)
    y=formants(g,t,scale)
    fr=70+22*smooth_noise(n,3,rng); am=np.sin(2*np.pi*np.cumsum(fr)/SR)
    return y*(1-rough*(.5+.5*am))                     # roughness band
def make(seed,name,shift,second):
    rng=np.random.default_rng(seed); T=7.6; n=int(T*SR); t=np.arange(n)/SR; O=.44
    # --- pitch: whooping attack, tear, second higher peak, falling child's wail broken by sobs
    f=curve(t,[(0,300),(O,430),(O+.13,980),(O+.32,1160),(1.75,1090),(1.95,1130),(2.02,640),(2.45,560),(2.62,900),(second,1480),(second+.45,1390),(3.95,1010),(4.5,690),(4.9,540),(5.4,420),(7.6,330)])*shift
    vib=curve(t,[(0,0),(1,.012),(2,.02),(3.1,.02),(3.7,.055),(4.6,.075),(7,.08)]); f=f*(1+vib*np.sin(2*np.pi*np.cumsum(5.6+1.3*smooth_noise(n,2,rng))/SR))
    amp=curve(t,[(0,0),(O-.01,0),(O+.05,1),(1.9,.92),(2.02,.6),(2.5,.72),(second,1),(3.7,.86),(4.4,.6),(4.85,.34),(5.3,0),(8,0)])
    sob=1-.92*np.clip(np.sin(2*np.pi*np.cumsum(curve(t,[(0,3.2),(4.2,3.4),(5.3,4.4)]))/SR),0,1)**1.4*curve(t,[(0,0),(3.75,0),(4.1,1),(8,1)])
    rough=curve(t,[(0,.2),(O,.45),(1.2,.72),(2,.85),(2.6,.8),(second,.6),(4,.5),(5.2,.35),(8,.3)])
    chaos=curve(t,[(0,.2),(O+.1,.25),(1.7,.5),(2.02,1),(2.55,.9),(second,.45),(3.9,.3),(8,.4)])
    sub=curve(t,[(0,0),(O+.4,.15),(1.6,.55),(2.02,1),(2.6,.9),(second,.35),(3.8,.3),(8,.5)])
    child=norm(voice(t,f,rng,rough,chaos,sub,1.0))*amp*sob
    # second throat, a sour quarter-tone off and late: two voices in one mouth
    late=np.interp(t-.06,t,f)
    twin=norm(voice(t,late*1.066,rng,rough*.8,chaos,sub*.6,1.12))*amp*sob*curve(t,[(0,0),(O+.25,.0),(O+.6,.8),(8,.8)])
    woman=norm(voice(t,late*.497,rng,np.minimum(1,rough*1.15),chaos,sub,.80))*amp*(.55+.45*sob)*curve(t,[(0,0),(O+.1,.25),(1.7,.8),(2.1,1),(3,.8),(8,.8)])
    # animal squeal: inharmonic ringing in the ear's most sensitive band
    q=sum(np.sin(2*np.pi*np.cumsum(f*k*(1+.004*smooth_noise(n,25,rng)))/SR)/(i+1) for i,k in enumerate([2.414,2.73,3.37]))
    squeal=bp(np.tanh(2.2*q*(1-.8*(.5+.5*np.sin(2*np.pi*np.cumsum(93+15*smooth_noise(n,4,rng))/SR)))),2300,6200)
    squeal=norm(squeal)*amp**1.5*curve(t,[(0,0),(O,.2),(1.2,.8),(2,.4),(2.7,.3),(second,1),(3.8,.4),(4.4,0),(8,0)])
    # flesh: the creature's existing scream and roar, slowed, so it is still the same animal
    old=load(src+'/s1.wav')[:int(2.5*SR)]; old*=np.clip((len(old)-np.arange(len(old)))/(1.1*SR),0,1)**1.5; roar=load(src+'/s4.wav')
    o1=resample(old,.86); o2=resample(old,.62)
    flesh=place(n,o1,O-.02,.9)+place(n,o1[::1],second-.12,.75)
    low=place(n,lp(o2,900),O,.8)+place(n,lp(resample(roar,.58),700),1.3,1.0)
    low*=curve(t,[(0,1),(1.9,.6),(2.02,1),(2.6,1),(second,.45),(3.7,.55),(4.6,.6),(5.8,.3),(7,0),(8,0)])
    flesh*=curve(t,[(0,1),(3.75,1),(4.3,.6),(5.6,0),(8,0)])*(.4+.6*sob)
    # indrawn rattle before it opens its mouth
    inh=norm(bp(rng.standard_normal(n),500,3400))*(.35+.65*(np.sin(2*np.pi*np.cumsum(curve(t,[(0,24),(O,52),(8,52)]))/SR)>.2))*curve(t,[(0,0),(.05,.25),(O-.09,1),(O-.03,0),(8,0)])
    # last air leaving it
    exh=norm(bp(rng.standard_normal(n),260,1700))*(.2+.8*np.clip(np.sin(2*np.pi*np.cumsum(curve(t,[(0,30),(5,27),(7,14)]))/SR),0,1)**3)*curve(t,[(0,0),(4.9,0),(5.35,1),(6.0,.5),(6.7,0),(8,0)])
    hit=np.sin(2*np.pi*np.cumsum(38+46*np.exp(-np.clip(t-O,0,9)*9))/SR)*np.where(t>=O,np.exp(-(t-O)*3.2),0)
    dry=1.0*child+.5*twin+.55*woman+.26*squeal+.36*norm(flesh)+.27*norm(low)+.16*inh+.16*exh+.5*hit
    fr=74+20*smooth_noise(n,2.5,rng); am=.5+.5*np.sin(2*np.pi*np.cumsum(fr)/SR); dry*=1-.62*rough*am**1.5
    dry=np.tanh(1.25*dry/np.percentile(np.abs(dry),99.3))
    # forest: slap echoes off trunks and slopes, then a dark diffuse tail
    irn=int(2.6*SR); ti=np.arange(irn)/SR
    ir=lp(rng.standard_normal(irn),2600)*np.exp(-ti*3.0)*np.clip(ti/.05,0,1)*.028
    for d,g in [(.117,.26),(.193,.19),(.31,.17),(.47,.12),(.71,.08)]: ir[int(d*SR)]+=g
    wet=lp(fftconvolve(dry,ir)[:n],3600); wet/=np.max(np.abs(wet))
    y=hp(dry+.33*wet,32)
    # presence where hearing is sharpest, then a firm limiter
    y+=.35*bp(y,2400,4600)
    y/=np.percentile(np.abs(y),99.7); y=np.tanh(1.05*y)
    y*=np.clip((T-t)/.7,0,1); y=y/np.max(np.abs(y))*.93
    wavfile.write(f'{out}/{name}.wav',SR,(y*32767).astype(np.int16)); return y
make(11,'drekavac_scream_a',1.0,2.95); make(27,'drekavac_scream_b',.91,3.1); make(63,'drekavac_scream_c',1.08,2.8)
