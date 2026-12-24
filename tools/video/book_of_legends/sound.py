"""The sound of the book: blender -b --python sound.py -- <SFX folder> <out.wav>
The creatures and the wind are the game's own files. The candle, the leather, the pages, the pen, the ink and the
low strings are made here."""
import sys,wave,aud,numpy as np
A=sys.argv[sys.argv.index('--')+1:];SFX,OUT=A[0].rstrip('/')+'/',A[1]
SR,LEN=44100,41.6;N=int(SR*LEN);rng=np.random.default_rng(6);out=np.zeros((N,2))
def band(x,lo,hi):
    f=np.fft.rfftfreq(len(x),1/SR);return np.fft.irfft(np.fft.rfft(x)/np.sqrt(1+(lo/np.maximum(f,1))**4)/np.sqrt(1+(f/hi)**6),len(x))
def noise(s,lo,hi):
    x=band(rng.normal(size=int(s*SR)),lo,hi);return x/np.abs(x).max()
def file(p,rate=1.):
    s=aud.Sound.file(SFX+p);d=s.data().mean(1);n=int(len(d)*SR/s.specs[0]/rate);x=np.interp(np.arange(n)*len(d)/n,np.arange(len(d)),d);return x/np.abs(x).max()
def env(x,a,r):
    n=len(x);e=np.ones(n);i,j=int(a*SR),int(r*SR)
    if i:e[:i]=np.linspace(0,1,i)**1.5
    if j:e[-j:]*=np.linspace(1,0,j)**1.5
    return x*e
def add(at,x,g,pan=0.):
    i=int(at*SR);n=min(len(x),N-i);a=(pan+1)*np.pi/4;out[i:i+n,0]+=x[:n]*g*np.cos(a)*1.414;out[i:i+n,1]+=x[:n]*g*np.sin(a)*1.414
def room(x,s=1.6,wet=.35):
    ir=rng.normal(size=int(s*SR))*np.exp(-np.arange(int(s*SR))/SR*5/s);ir=band(ir,150,3500);n=len(x)+len(ir);w=np.fft.irfft(np.fft.rfft(x,n)*np.fft.rfft(ir,n),n);w/=np.abs(w).max()+1e-9;y=np.concatenate([x,np.zeros(len(ir))]);return y*(1-wet)+w*wet*np.abs(x).max()
def turn(at,s,g=.5):
    "A heavy sheet: the lift, the sweep through the air, and the settle."
    n=int(s*SR);t=np.arange(n)/n;x=noise(s,700,6500)*(np.sin(np.pi*t**.8)**2*.55+.12);fl=np.interp(np.arange(n),np.linspace(0,n,60),rng.uniform(.3,1,60));x*=fl
    for _ in range(26):                                                        # the paper buckling
        i=int(rng.beta(2,2)*(n-900));c=noise(.018,1500,9000)*np.exp(-np.arange(int(.018*SR))/SR*260);x[i:i+len(c)]+=c*rng.uniform(.15,.7)
    add(at,room(x,.7,.2),g,.35);add(at+s*.55,room(x[::-1]*.5,.7,.2),g*.6,-.35);m=noise(.25,60,500)*np.exp(-np.arange(int(.25*SR))/SR*22);add(at+s-.06,m,g*.7,-.3)
def pen(a,b,g=.16):
    "The nib, eight strokes a second, never two the same."
    t=a
    while t<b:
        s=rng.uniform(.05,.12);x=env(noise(s,1800,7500),.012,.03)*np.linspace(1,rng.uniform(.4,1),int(s*SR));add(t,room(x,.5,.2),g*rng.uniform(.4,1)*min(1,(t-a)/1+.35),.2);t+=.125*rng.choice([1,1,1,2])
def drone(a,b,hz,g,det=.35):
    n=int((b-a)*SR);t=np.arange(n)/SR;x=sum(np.sin(2*np.pi*(hz*k*(1+d*.001)*t+.6*np.sin(2*np.pi*.11*t+k)))/k**1.3 for k in(1,2,3,5) for d in(-det*4,0,det*5));add(a,env(x/np.abs(x).max(),min(2,(b-a)*.4),min(1.5,(b-a)*.4)),g)
def beat(t,g):
    n=int(.35*SR);u=np.arange(n)/SR
    for d,k in((0,1),(.22,.7)):add(t+d,np.sin(2*np.pi*(46*u+9*np.exp(-u*30)*0+22*(1-np.exp(-u*40))/40))*np.exp(-u*14),g*k)
# the room
w=band(file('SerbianDancingLady/StreetPilot/alley_wind_gust.mp3',.7),60,700);w=np.tile(w/np.abs(w).max(),int(N/len(w))+1)[:N];add(0,env(w,3,1.6),.16)
for _ in range(120):
    x=noise(.006,2000,9000)*np.exp(-np.arange(int(.006*SR))/SR*700);add(rng.uniform(.3,34),x,rng.uniform(.01,.06),-.6)
drone(.2,12.2,55,.10);drone(11.5,18.4,51.9,.13);drone(17.6,24.4,49,.15);drone(23.4,31,46.2,.15);drone(30.4,38,43.6,.17)
# the cover
x=file('BabaRogaSFX/wooden_latch.mp3',.62);add(2.25,room(x,1.0,.3),.42)
n=int(1.9*SR);t=np.arange(n)/SR;rate=np.cumsum(26+30*np.sin(np.pi*t/1.9)+4*np.interp(np.arange(n),np.linspace(0,n,25),rng.normal(size=25)))/SR;cr=np.diff(np.floor(rate),prepend=0);cr=band(np.convolve(cr,np.exp(-np.arange(500)/70)*np.sin(np.arange(500)*.11))[:n],180,2200);add(2.5,room(env(cr/np.abs(cr).max(),.2,.4),1,.3),.26)
x=noise(.4,45,420)*np.exp(-np.arange(int(.4*SR))/SR*14);add(4.42,x,.75,-.3)
for a,b in((6.0,7.5),(12.2,13.6),(18.0,19.4),(23.8,25.2),(29.8,31.4)):turn(a,b-a)
for a,b in((8.4,12.0),(14.5,17.8),(20.3,23.6),(26.1,29.6),(34.0,36.9)):pen(a,b)
# what the drawings let out, heard through paper
P=lambda x,lo=220,hi=3200:room(band(x,lo,hi)/np.abs(band(x,lo,hi)).max(),2.2,.5)
add(10.2,P(file('BabaRogaSFX/baba_roga_cackle.mp3',.92)),.38,.25)
add(15.3,P(env(file('DrekavacSFX/drekavac_scream_sustained.wav'),.25,.6)[:int(3.1*SR)]*np.interp(np.arange(int(3.1*SR)),[0,2.3*SR,3.1*SR],[1,1,0])),.42,.25)
add(20.9,P(file('DrekavacSFX/audiopapkin-monster-roar-ps-o23-326996.mp3',.62)[:int(3.6*SR)]*np.interp(np.arange(int(3.6*SR)),[0,.7*SR,2.6*SR,3.6*SR],[0,1,1,0]),60,1500),.42,.25)
m=file('SerbianDancingLadySFX/DancingMusic.mp3');u=np.arange(int(3.9*SR))/SR;sp=np.clip(1-np.maximum(0,u-2.95)*1.25,.02,1);pos=np.cumsum(sp);x=np.interp(pos,np.arange(len(m)),m)*np.clip((3.75-u)*2.5,0,1)*np.clip(u*2,0,1);add(25.9,P(x,300,2600),.40,.25)     # her record slows to a stop when she sees you
x=file('BabaRogaSFX/whispers.mp3',.85);add(29.4,P(env(x[:int(7.6*SR)],3,.4),300,4000),.26)
for k,t in enumerate((30.6,31.9,33.1,34.2,35.2,36.0,36.7,37.25)):beat(t,.34+.05*k)
n=int(1.5*SR);t=np.arange(n)/n;x=noise(1.5,40,900)*t**2.2+.5*noise(1.5,900,5000)*t**4;add(36.3,x,.55);x=noise(1.3,30,170)*np.exp(-np.arange(int(1.3*SR))/SR*3.2);add(37.75,x,.55)
x=file('BabaRogaSFX/breathing.mp3')[:int(1.7*SR)];add(38.1,env(x,.05,.4),.30)
e=np.ones(N);e[-int(1.6*SR):]=np.linspace(1,.0,int(1.6*SR));out*=e[:,None];out=np.tanh(out*1.25)*.86/np.tanh(np.abs(out).max()*1.25)
with wave.open(OUT,'wb') as f:f.setnchannels(2);f.setsampwidth(2);f.setframerate(SR);f.writeframes((out*32767).astype('<i2').tobytes())
r=[round(20*np.log10(np.sqrt((out[i*SR:(i+1)*SR]**2).mean())+1e-9)) for i in range(int(LEN))];print('SOUND',r)
