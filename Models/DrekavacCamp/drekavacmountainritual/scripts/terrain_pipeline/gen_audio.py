# Synthesised mountain ambience (original, no third-party samples). 44.1 kHz mono 16-bit WAV.
import numpy as np, scipy.signal as sg, scipy.io.wavfile as wf
SR=44100; OUT='/home/claude/ognen11/balkan-urban-legends/Models/DrekavacCamp/drekavacmountainritual/audio/'
rng=np.random.default_rng(99)
def norm(x,peak=0.6): return x/np.max(np.abs(x)+1e-9)*peak
def save(name,x,peak=0.6): wf.write(OUT+name,SR,(norm(x,peak)*32767).astype(np.int16)); print(name,len(x)/SR)
def loopify(x,fade=2.0):
    n=int(fade*SR); a=x[:n]; b=x[-n:]; t=np.linspace(0,1,n)
    y=x[:-n].copy(); y[:n]=b*np.cos(t*np.pi/2)+a*np.sin(t*np.pi/2); return y
def lfo(n,rate,depth,seed):
    r=np.random.default_rng(seed); k=int(n/SR*rate)+4; pts=r.random(k)
    return 1-depth+depth*np.interp(np.linspace(0,k-3,n),np.arange(k),pts)
def bandnoise(n,lo,hi,order=2):
    b,a=sg.butter(order,[lo/(SR/2),hi/(SR/2)],'band'); return sg.lfilter(b,a,rng.standard_normal(n))
def reverb(x,t60=2.5,mix=0.4,pre=0.03):
    n=int(t60*SR); ir=rng.standard_normal(n)*np.exp(-6.9*np.arange(n)/n); ir=sg.lfilter(*sg.butter(1,3000/(SR/2)),ir)
    ir=np.r_[np.zeros(int(pre*SR)),ir]; wet=sg.fftconvolve(x,ir)[:len(x)]; return x*(1-mix)+norm(wet,np.max(np.abs(x)))*mix
L=24*SR
# forest wind: broad rustle with gusts
w=bandnoise(L+2*SR,150,2200)*lfo(L+2*SR,0.25,0.75,1)+0.4*bandnoise(L+2*SR,2500,6000)*lfo(L+2*SR,0.6,0.9,2)
save('mr_wind_forest_loop.wav',loopify(w),0.45)
# ridge wind: stronger + whistling resonances
x=bandnoise(L+2*SR,80,1800)*lfo(L+2*SR,0.35,0.8,3)
for f,q in [(410,30),(655,40),(980,35)]:
    b,a=sg.iirpeak(f/(SR/2),q); x+=sg.lfilter(b,a,rng.standard_normal(L+2*SR))*6*lfo(L+2*SR,0.2,0.95,int(f))
save('mr_wind_ridge_loop.wav',loopify(x),0.55)
# narrow passage: hollow airflow + low resonance + long reverb
x=bandnoise(L+2*SR,60,500)*lfo(L+2*SR,0.15,0.6,7)
b,a=sg.iirpeak(118/(SR/2),12); x+=sg.lfilter(b,a,rng.standard_normal(L+2*SR))*3
x=reverb(x,3.5,0.55)
save('mr_passage_air_loop.wav',loopify(x),0.4)
# sanctuary: barely audible beating drone, unexplained
t=np.arange(L+2*SR)/SR
x=0.5*np.sin(2*np.pi*55*t)+0.45*np.sin(2*np.pi*55.7*t)+0.2*np.sin(2*np.pi*110.4*t)
x*=lfo(len(t),0.08,0.5,11); x+=0.15*bandnoise(len(t),200,900)*lfo(len(t),0.1,0.9,12)
save('mr_sanctuary_drone_loop.wav',loopify(reverb(x,4.0,0.5)),0.35)
# shelter interior: room tone + wind leaking through the roof
x=0.6*bandnoise(L+2*SR,90,700)*lfo(L+2*SR,0.3,0.6,13)+0.3*bandnoise(L+2*SR,1500,4000)*lfo(L+2*SR,0.5,0.95,14)
save('mr_shelter_room_loop.wav',loopify(x),0.3)
# loose stones trickling (one-shots)
for k in range(3):
    n=int(2.2*SR); x=np.zeros(n); tt=0.0
    while tt<1.6:
        i=int(tt*SR); d=int(SR*rng.uniform(0.004,0.02)); click=rng.standard_normal(d)*np.exp(-np.arange(d)/(d*0.25))
        click=sg.lfilter(*sg.butter(2,[800/(SR/2),6000/(SR/2)],'band'),click)
        x[i:i+d]+=click*rng.uniform(0.3,1.0)*np.exp(-tt*1.2); tt+=rng.exponential(0.06)
    save('mr_stones_trickle_%d.wav'%(k+1),reverb(x,1.6,0.35),0.5)
# distant knock with echo (passage)
n=int(4*SR); x=np.zeros(n)
for k,tm in enumerate([0.0,0.42]):
    i=int(tm*SR); d=int(0.12*SR); x[i:i+d]+=sg.lfilter(*sg.butter(2,300/(SR/2)),rng.standard_normal(d))*np.exp(-np.arange(d)/(d*0.15))*(1-0.3*k)
save('mr_knock_echo.wav',reverb(x,3.8,0.7),0.5)
# low groan of shifting stone (sanctuary, rare)
n=int(3.5*SR); t=np.arange(n)/SR
f=38+6*np.sin(2*np.pi*0.5*t); x=np.sin(2*np.pi*np.cumsum(f)/SR)*np.sin(np.pi*t/3.5)**2+0.3*bandnoise(n,60,400)*np.sin(np.pi*t/3.5)
save('mr_stone_groan.wav',reverb(x,3.0,0.5),0.5)
