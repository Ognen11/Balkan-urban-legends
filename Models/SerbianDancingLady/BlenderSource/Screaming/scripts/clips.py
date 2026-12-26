"""The moves. python clips.py <clip> [nosim] -> data/clip_<name>.npz. Runs without Blender."""
import sys,os,time; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from engine import *
import sim
Z3=np.zeros(3); FOOT={s:H0[IX['Foot.'+s]] for s in'LR'}; BALL=np.array([0,-.115,-.109]); HEEL=np.array([0,.045,-.109]); PEL=H0[IX['Pelvis']]
def col(*a): return np.stack(np.broadcast_arrays(*[np.asarray(x,float) for x in a]),-1)
def ankle(g,lift,pitch,yaw):
    """Ankle position for a foot whose flat spot is g (x,y): heel-up turns on the ball, toe-up on the heel."""
    Q=rot(z=yaw)@rot(x=pitch); piv=np.where((np.asarray(pitch)>0)[:,None],BALL,HEEL); return col(g[:,0],g[:,1],.109+lift)+ap(rot(z=yaw),piv)-ap(Q,piv),Q
def legs(p,F,out=.12):
    for s in'LR':
        a,Q,yaw,toe=F[s]; f=ap(rot(z=yaw),np.array([out*SIDE[s],-1,0.])); p.limb('Thigh.'+s,'Shin.'+s,'Foot.'+s,a,f,(0.03*SIDE[s],-1,0),Q,0); p.L['Toes.'+s]=rot(x=-toe)
def arm(p,s,target,elbow,Qh,share=.55): p.limb('UpperArm.'+s,'Forearm.'+s,'Hand.'+s,target,np.broadcast_to(np.asarray(elbow,float),target.shape),(.35*SIDE[s],1,0),Qh,share)
def finish(name,p,loop,wind=(0,0,0),**k):
    p.jaw(); p.fk(); t0=time.time()
    if 'nosim' not in sys.argv: X,Y=sim.run(p,loop,wind,**k); sim.fit(p,X,Y,k.get('arms',False))
    cuffs(p,loop); p.fk(); q,loc=p.basis()
    if loop: q[-1]=q[0]; loc={a:np.concatenate([b[:-1],b[:1]]) for a,b in loc.items()}
    np.savez_compressed(f'{DATA}/clip_{name}.npz',q=q.astype(np.float32),P=p.P.astype(np.float32),Q=p.Q.astype(np.float32),loop=loop,**{'loc_'+a:b for a,b in loc.items()},**{'face_'+a:b for a,b in p.face.items()}); step=np.abs(np.diff(p.P[:,[IX[x] for x in('Hand.L','Hand.R','Head','Foot.L','Foot.R')]],2,axis=0)).max((0,2))*3600; print(name,p.n,'frames; sim %.0fs'%(time.time()-t0),'peak accelerations m/s2 (hands, head, feet)',step.round(0))
def cuffs(p,loop):
    """The bell sleeves lag behind the wrists and hang when the arm is raised."""
    for s in'LR':
        i,f=IX['Cuff.'+s],IX['Forearm.'+s]; d0=unit(T0[IX['Hand.'+s]]-H0[IX['Forearm.'+s]]); d=ap(p.Q[:,f],d0); h=p.P[:,i]; v=np.gradient(h,axis=0)*FPS; v=soft(v,2,loop); up=ss(.2,1,d[:,2]*.5+.5)[:,None]; w=unit(d+np.array([0,0,-.30])*(.4+up)-late(v,2,loop)*.055); w=soft(w,2.0,loop); p.world['Cuff.'+s]=between(d,unit(w))@p.Q[:,f]
def torso(p,pelvis,spine,chest,neck,head,clav=None):
    p.L['Pelvis'],p.L['Spine'],p.L['Chest'],p.L['Neck'],p.L['Head']=pelvis,spine,chest,neck,head
    for s in'LR':
        if clav is not None: p.L['Clavicle.'+s]=clav[s]
def gait(ph,Tc,v,D,yf,swing,pitch,lat,yaw):
    """One foot of a walk or run. Planted, it moves back at exactly the speed she travels."""
    q=np.linspace(0,D,8); base=lambda f:yf+v*Tc*f; pi=lambda f:spline(pitch,f/D) if np.ndim(f) else 0; K=[]; pp=pi(q); g=col(0*q+lat,base(q)); a,_=ankle(g,0*q,pp,0*q)
    K=[(q[i],(a[i,1],a[i,2],pp[i])) for i in range(8)]+[(D+(1-D)*u,w) for u,w in swing]; c=spline(K,ph,1.0); on=ph<=D; f=ph[on]; aa,_=ankle(col(0*f+lat,base(f)),0*f,pi(f),0*f); A=np.c_[0*ph+lat,c[:,:2]]; P=c[:,2].copy(); A[on]=aa; P[on]=pi(f); toe=np.where(on,np.maximum(P,0)*.85,np.maximum(P,0)*.2); return A,rot(z=yaw)@rot(x=P),np.zeros_like(ph)+yaw,soft(toe,1,True)
def hands(p,t=None,**k):
    for s in'LR': fingers(p,s,**(k[s] if s in k else k),t=t)

def walk():
    N=63; Tc=N/60; v=1.2; p=Pose(N+1); f=np.arange(N+1)/N; w=2*np.pi*f; F={}
    for s,o in(('L',0),('R',.5)):
        F[s]=gait(np.mod(f+o,1),Tc,v,.62,-.345,[(.30,(.27,.225,50)),(.62,(-.12,.165,22)),(.86,(-.345,.150,-14))],[(0,-15),(.13,0),(.35,0),(.60,6),(1,44)],.105*SIDE[s],5*SIDE[s])
    up=lambda q:np.cos(q)   # left foot lands at w=0
    lean=np.sin(w-.35); p.root=col(.026*np.sin(w-.25),-.006*np.cos(2*w),-.058-.013*np.cos(2*w-.5))-[0,.0,0]
    yaw=-6.5*np.cos(w); roll=-4.2*np.sin(w-.1)
    torso(p,rot(3+1.0*np.cos(2*w),roll,yaw),rot(2,-.45*late(roll,3,True),-.55*late(yaw,2,True)),rot(5+1.2*np.sin(2*w-.6),-.75*late(roll,5,True),-1.25*late(yaw,4,True)),rot(11+1.4*np.sin(2*w-1.3),-2.5+1.2*np.sin(w-.9),.35*yaw),rot(-14-1.8*np.sin(2*w-1.9),-7+1.6*np.sin(w-1.4),.35*late(yaw,5,True)),
        {s:rot(0,(3+1.2*np.sin(2*w-1))*SIDE[s],0) for s in'LR'})
    for s in'LR':
        g=SIDE[s]; a=-g*np.cos(w-.30); b=-g*np.cos(w-.95); c=-g*np.cos(w-1.6)
        p.L['UpperArm.'+s]=rot(13*a-2,-(7+1.5*np.sin(2*w))*g,8*g); p.L['Forearm.'+s]=rot(-(12+9*np.maximum(-b,-.6)),2*g,6*g); p.L['Hand.'+s]=rot(-4+8*c,3*g,16*g); fingers(p,s,14+4*c,20+5*c,.6)
    p.face['Snarl']=.10+.05*np.sin(w); p.fk(); legs(p,F); finish('StreetWalk',p,True,(0,1.2,0))

def run():
    N=27; Tc=N/60; v=6.45; p=Pose(N+1); f=np.arange(N+1)/N; w=2*np.pi*f; F={}
    for s,o in(('L',0),('R',.5)):
        F[s]=gait(np.mod(f+o,1),Tc,v,.30,-.335,[(.16,(.57,.27,78)),(.34,(.42,.38,88)),(.56,(.02,.36,60)),(.78,(-.34,.28,12)),(.93,(-.42,.17,-6))],[(0,-3),(.22,3),(.5,14),(1,62)],.075*SIDE[s],0)
    b=np.cos(2*(w-2*np.pi*.15)); p.root=col(.020*np.sin(w-.5),0*w-.05,-.165-.034*b); yaw=-15*np.cos(w-.35); roll=-5*np.sin(w-.3)
    torso(p,rot(16+3*np.sin(2*w),roll,yaw),rot(8,-.4*late(roll,1.5,True),-.7*late(yaw,1,True)),rot(13+2.5*np.sin(2*w-.7),-.6*late(roll,2,True),-1.15*late(yaw,2,True)),rot(19+3*np.sin(2*w-1.2),2*np.sin(w),.45*yaw),rot(-46-4*np.sin(2*w-1.8),-5+3*np.sin(w-1.),.42*late(yaw,1.5,True)),{s:rot(0,-6*SIDE[s],-12*SIDE[s]*np.ones_like(w)-7*np.cos(w-.3)) for s in'LR'})
    p.fk(); legs(p,F,.05); C=p.P[:,IX['Chest']]
    for s in'LR':   # arms out for you, clawing in turn
        g=SIDE[s]; q=w+(0 if g>0 else np.pi)-.45; r_=np.cos(q); tgt=C+col(g*(.155+.045*np.sin(q)),-.44-.105*r_,.125+.095*np.sin(q-.6)); d=col(-g*(.16+.12*np.sin(q)),-1+.0*q,.10+.40*np.sin(q-1.0)); arm(p,s,tgt,(g*1.0,.35,-.75),hand(s,d,col(-g*.45,-.25*np.ones_like(q),-.9)),.5); k=.5+.5*np.sin(q-1.7); fingers(p,s,-6+16*k,34+30*k,.15,24+12*k)
    p.face['Scream']=.80+.14*np.sin(2*w-.6); finish('StreetRun',p,True,(0,6.45,0),stiff=.8,sub=5,arms=True)

def scream():
    N=72; p=Pose(N+1); t=np.arange(N+1)/60; k=lambda *a:curve(a,t); sh=ss(.33,.40,t)*ss(1.10,.80,t); q1=hum(t,3,13)*sh; q2=hum(t,4,11)*sh; q3=hum(t,5,9)*sh; F={}
    # breath drawn in, thrown forward, held shaking, then coiling to run
    for s,st in(('L',(.20,.33)),('R',None)):
        g=SIDE[s]; u=ss(st[0],st[1],t) if st else 0*t; b=np.sin(np.pi*np.clip((t-.20)/.13,0,1)) if st else 0*t; a,Q=ankle(col(g*(.115+.03*u),.02-.20*u),.055*b,18*b+(k((0,0),(.18,8),(.34,24),(1.2,30)) if not st else 0),(8+4*u)*g); F[s]=(a,Q,8*g+0*t,0*t+(k((0,0),(.18,8),(.34,24),(1.2,30)) if not st else 0))
    p.root=col(q3*.004,k((0,0),(.17,.055),(.37,-.105),(.7,-.095),(1.2,-.13)),k((0,-.045),(.17,-.075),(.37,-.105),(.75,-.095),(1.2,-.15)))
    torso(p,rot(k((0,2),(.17,-7),(.37,12),(.8,11),(1.2,15)),q3*.8,0*t),rot(k((0,1),(.18,-8),(.38,7),(.8,6),(1.2,7)),0*t,q2*.8),rot(k((0,3),(.20,-13),(.40,13),(.8,12),(1.2,12))+q1*1.0,q2*1.2,0*t),
        rot(k((0,9),(.21,-12),(.42,34),(.85,32),(1.2,24))+q1*1.6,k((0,-2),(.2,6),(.42,0),(1.2,0)),q3*1.5),rot(k((0,-12),(.22,-16),(.43,-52),(.85,-50),(1.2,-48))+q2*2.6,k((0,-7),(.2,13),(.43,-3),(.8,4),(1.2,-4))+q3*2.2,q1*3.2),{s:rot(0,SIDE[s]*k((0,4),(.18,-15),(.38,-4),(1.2,-6)),SIDE[s]*k((0,0),(.18,8),(.40,14),(1.2,-8))) for s in'LR'})
    p.fk(); legs(p,F); C=p.P[:,IX['Chest']]
    for s in'LR':
        g=SIDE[s]; e=.02 if g>0 else 0; kk=lambda *a:curve([(x+(e if 0<x<1 else 0),y) for x,y in a],t); o=kk((0,(.105,-.03,-.42)),(.19,(.075,-.21,-.02)),(.40,(.29,.10,-.24)),(.62,(.31,.115,-.21)),(.85,(.30,.09,-.20)),(1.2,(.19,-.24,-.03))); tgt=C+o*[g,1,1]+col(q1,q2,q3)*.007
        fd=kk((0,(.0,-.12,-1)),(.19,(-.25,-.35,.75)),(.40,(.45,.15,-.75)),(.8,(.50,.12,-.70)),(1.2,(-.1,-1,.05)))*[g,1,1]; pd=kk((0,(-.8,.5,.0)),(.19,(-.6,.7,.2)),(.40,(-.35,-.9,-.3)),(.8,(-.35,-.9,-.3)),(1.2,(-.4,-.1,-.9)))*[g,1,1]; arm(p,s,tgt,(g*.9,.8,-.35),hand(s,fd,pd)); fingers(p,s,kk((0,14),(.19,40),(.40,-16),(1.2,-4))+q2*3,kk((0,20),(.19,62),(.42,38),(.8,46),(1.2,44))+q1*4,.1,kk((0,8),(.19,34),(.4,8),(1.2,20)))
    sc=curve([(0,0),(.16,.04),(.235,.12),(.37,1.0),(.48,.97),(.8,.98),(1.0,.93),(1.2,.86)],t); p.face['Scream']=np.clip(sc+q2*.035,0,1); p.face['Snarl']=np.clip(k((0,.12),(.15,.55),(.26,.5),(.36,0),(1.2,0)),0,1); finish('Scream',p,False,(0,0,0),sub=5)

def stare():
    N=240; Tc=4.; p=Pose(N+1); t=np.arange(N+1)/60; w=2*np.pi*t/Tc; br=np.sin(2*w-.5); h=lambda s,f:hum(t,s,f,Tc); F={}
    for s in'LR': g=SIDE[s]; a,Q=ankle(col(g*.100+0*t,(.015+.02*(g<0))+0*t),0*t,0*t,(9 if g>0 else 4)*g+0*t); F[s]=(a,Q,8*g+0*t,0*t)
    tw=curve([(0,0),(2.35,0),(2.42,1),(2.50,.62),(2.62,.80),(3.1,.7),(3.7,0)],t,Tc); sway=np.sin(w)
    p.root=col(.018+.010*sway,.004*h(1,.5),-.040-.004*br); torso(p,rot(1+.4*br,-2.5-1.2*sway,1.5*h(2,.4)),rot(1,1.5+.8*sway,0*t),rot(3-1.5*br,2+.7*np.sin(w-.5),-1.5+1.2*h(3,.4)),rot(12+1*br,-4-1.5*np.sin(w-.8)-3*tw,1.2*h(4,.5)),rot(-7-1.2*br+2*h(5,.6),-15-2.5*np.sin(w-1.1)-9*tw,1.5*h(6,.5)+3*tw),{s:rot(0,(5-1.6*br)*SIDE[s],0) for s in'LR'})
    for s in'LR': g=SIDE[s]; p.L['UpperArm.'+s]=rot(-1+1.2*h(7+g,.4),-(3+.8*br)*g,12*g); p.L['Forearm.'+s]=rot(-(9+1.5*h(9+g,.5)),1*g,12*g); p.L['Hand.'+s]=rot(-3+2*h(12+g,.5),2*g,18*g); c=curve([(0,0),(1.2,1),(2.0,.4),(2.45,1.3),(3.2,.3)],t,Tc); fingers(p,s,12+7*c,18+14*c,.55,None,3,t/2)
    p.face['Snarl']=np.clip(.10+.10*np.sin(w-1)+.35*tw,0,1); p.fk(); legs(p,F); finish('Stare',p,True)

def dance():
    """The old dance: arms straight out, both feet jumping 25 cm from side to side, hips turning with every jump. 28 jumps in 10 s."""
    N=600; J=28; B=N/60/J; p=Pose(N+1); t=np.arange(N+1)/60; W=.25; ST=.46; k=np.floor(t/B+1e-6).astype(int); u=t/B-k; rg=np.random.default_rng(12); v=lambda a:(lambda r:(r[k%J],r[(k+1)%J]))(rg.uniform(-a,a,J))
    sd=np.where(k%2==0,-1.,1.); j0,j1=v(.012); x0,x1=sd*W/2+j0,-sd*W/2+j1; air=np.clip((u-ST)/(1-ST),0,1); T_=B*(1-ST); go=air*air*(3-2*air); fly=9.8*T_**2/2*air*(1-air); fx=x0+(x1-x0)*go
    # the body leans into the next jump before the feet leave and arrives a touch after them
    s_=-np.cos(np.pi*(t/B-ST/2-.02)); amp=1+.10*np.sin(2*np.pi*t/10*3+.5); bx=W/2*.86*s_
    v0=9.8*T_/2; dip=-v0*ST*B/np.pi*np.sin(np.pi*np.clip(u/ST,0,1))*(u<ST); pz=soft(fly*1.02+dip*1.1,1.2,True); p.root=col(bx,-.004-.010*np.cos(2*np.pi*t/B),-.046+pz)
    yaw=15*amp*-np.cos(np.pi*(t/B-ST/2-.10)); roll=5.0*np.cos(np.pi*(t/B-ST/2-.22)); bounce=soft(np.where(u<ST,-np.sin(np.pi*np.clip(u/ST,0,1)),.6*np.sin(np.pi*air)),1.5,True); slow=lambda s,f:hum(t,s,f,10.)
    torso(p,rot(3-2.5*bounce,roll,yaw),rot(1.5-1.5*late(bounce,2,True),-.55*late(roll,2,True),-.55*late(yaw,2,True)),rot(2-2.0*late(bounce,3,True),-.55*late(roll,3,True)+1.2*slow(3,.4),-.75*late(yaw,3,True)),
        rot(6-3.0*late(bounce,4,True),-2.5+2.5*late(s_,5,True)+2*slow(4,.3),.12*late(yaw,5,True)),rot(-7+4.0*late(bounce,6,True)+1.5*slow(5,.4),-6+4.5*late(s_,8,True)+3*slow(6,.3),.1*yaw),{s:rot(0,SIDE[s]*(-5-2.0*late(bounce,2,True)),0) for s in'LR'})
    FEET=.031      # ankles this far from the middle: the feet touch and turn as a pair
    F={}; hipyaw=.55*(yaw)
    for s in'LR':
        g=SIDE[s]; fy=soft(np.where(u<ST,hipyaw[np.minimum((np.round((k+ST/2)*B*60)).astype(int),N)],hipyaw),2,True)*.6; heel=26*np.exp(-((u-ST-.02)/.13)**2)+9*np.exp(-((u-.0)/.07)**2)+9*np.exp(-((u-1.)/.07)**2)+2; tuck=.012*np.sin(np.pi*air); q=fx; heel=soft(heel,1,True)
        c=np.radians(fy); a,Q=ankle(col(q+g*FEET*np.cos(c),g*FEET*np.sin(c)),fly+tuck,heel,fy-11*g); F[s]=(a,Q,fy,heel*(u<ST+.05)*.8+4)
    p.fk(); legs(p,F,.0)
    for s in'LR':
        g=SIDE[s]; sh=p.P[:,IX['UpperArm.'+s]]; w1=late(bounce,3,True); w2=late(bounce,6,True); w3=late(bounce,8,True); ya=.45*late(yaw,2,True); d=ap(rot(z=ya),col(g*np.ones_like(t),0*t,.012+.022*w1))
        arm(p,s,sh+unit(d)*.56,ap(rot(z=ya),np.array([0,.55,-.85])),rot(z=ya)@hand(s,col(g*np.ones_like(t),0*t,.012+.07*w2),col(0*t,0*t,-1+0*t))); fingers(p,s,1+3*w3,2+3*w3,.6,None,1.0,t/2.5)
    p.face['Snarl']=np.clip(.16+.10*slow(50,.4)+.35*np.exp(-((t-6.2)/.5)**2),0,1); finish('SerbianDance',p,True,stiff=.6,sub=5)
def old(clip,name):
    """The grab and the throw keep their old timing and hand paths, which the game's camera rides on; the body moves around them afresh."""
    d=np.load(DATA+'/old_clips.npz'); nm=[str(x) for x in d['names']]; A=d[clip]; R=np.einsum('tbij,bkj->tbik',A[...,:3,:3],d['rest'][:,:3,:3]); R=orth(R); return lambda b:orth(soft(R[:,nm.index(b)],2.2)),lambda b:A[:,nm.index(b),:3,3],len(A)
def carry(p,Q,P,t,F,neck=0,seed=1,amp=1.):
    n=p.n; p.root=soft(P('Pelvis'),2.2)-PEL; prev=np.eye(3)
    for b in('Pelvis','Spine','Chest','Neck','Head'): q=Q(b); p.L[b]=T(prev)@q if b!='Pelvis' else q; prev=q
    for i,b in enumerate(('Spine','Chest','Neck','Head')): p.L[b]=p.L[b]@rot(amp*.8*hum(t,seed+i,1.3)*(1+i*.5),amp*.8*hum(t,seed+9+i,1.0)*(1+i*.5),amp*.7*hum(t,seed+19+i,.9)*(1+i*.5))
    p.L['Neck']=p.L['Neck']@rot(neck); p.L['Head']=p.L['Head']@rot(-np.asarray(neck))
def grab():
    Q,P,n=old('GrabShakeEat','g'); p=Pose(n); t=np.arange(n)/60; F={}; gr=ss(0,.30,t); sh=np.sin(2*np.pi*5.4*(t-.35))*ss(.35,.52,t)*ss(1.48,1.22,t); lu=ss(1.80,2.20,t); eat=ss(2.24,2.32,t)*np.sin(2*np.pi*3.2*(t-2.24))
    carry(p,Q,P,t,F,14*gr+12*lu,1); p.root+=col(.012*late(sh,3),0*t,-.02*gr-.006*np.abs(sh)); p.L['Chest']=p.L['Chest']@rot(5*late(np.abs(sh),2),3*late(sh,2),-7*late(sh,1)); p.L['Head']=p.L['Head']@rot(-4*np.abs(late(sh,4))+9*eat,-5*late(sh,4)-11*lu,6*late(sh,5)+7*eat)
    for s in'LR':
        g=SIDE[s]; st=ss(.05,.28,t) if g<0 else 0*t; h=np.sin(np.pi*np.clip((t-.05)/.23,0,1)) if g<0 else 0*t; hl=20*gr if g>0 else 0*t+12*lu; a,q=ankle(col(g*.125+0*t,.03*(g>0)-.14*st*(g<0)+.02),.05*h,hl+14*h,8*g+0*t); F[s]=(a,q,8*g+0*t,np.maximum(hl,0))
    p.fk(); legs(p,F)
    for s in'LR':
        g=SIDE[s]; tg=soft(P('Hand.'+s),1.6); fd=curve([(0,(.1,-.5,-.8)),(.20,(.05,-1,.15)),(.36,(-.55,-.85,.15)),(1.8,(-.5,-.85,.2)),(2.2,(-.62,-.7,.35)),(2.55,(-.6,-.7,.35))],t)*[g,1,1]; pd=curve([(0,(-.8,.2,-.4)),(.20,(-.5,-.3,-.8)),(.36,(-.85,.45,-.2)),(2.55,(-.85,.5,-.1))],t)*[g,1,1]; arm(p,s,tg,(g*.9,.5,-.8),hand(s,fd,pd)); fingers(p,s,curve([(0,10),(.2,-14),(.36,26),(1.8,30),(2.2,40),(2.55,36)],t)+4*sh,curve([(0,20),(.2,34),(.36,40),(2.2,54),(2.55,50)],t),.35,curve([(0,8),(.2,4),(.36,30),(2.55,38)],t))
    p.face['Snarl']=np.clip(curve([(0,.1),(.15,.5),(.3,.2),(.5,0),(1.2,.1),(1.55,.8),(1.8,.5),(2.0,0),(2.22,0),(2.30,.6),(2.55,.5)],t),0,1); p.face['Scream']=np.clip(curve([(0,0),(.12,.05),(.30,.8),(.5,.92),(1.2,.86),(1.55,.12),(1.8,.25),(2.08,1),(2.21,1),(2.29,.08),(2.42,.28),(2.55,.1)],t)+.05*sh,0,1); finish('GrabShakeEat',p,False,sub=5,arms=True)
def throw():
    Q,P,n=old('RoofThrow','t'); p=Pose(n); t=np.arange(n)/60; F={}; wi=ss(2.0,2.5,t)*ss(2.72,2.58,t); go=ss(2.56,2.74,t); carry(p,Q,P,t,F,10*ss(.3,.6,t)*(1-wi)+8*go,2,1.3); p.root[:,2]-=.012
    dang=hum(t,31,1.1)*ss(.5,.9,t)*ss(2.1,1.8,t); p.root+=col(.010*dang,0*t,0*t); p.L['Neck']=p.L['Neck']@rot(-27*ss(2.85,3.35,t)); p.L['Head']=p.L['Head']@rot(-27*ss(2.85,3.35,t)-3*go*np.exp(-np.maximum(t-2.76,0)*3),-9*ss(.7,1.6,t)*ss(2.2,1.9,t)-6*ss(3.0,3.8,t),0*t)
    for s in'LR':
        g=SIDE[s]; h=lambda a,b_:np.sin(np.pi*np.clip((t-a)/(b_-a),0,1)); st=ss(2.50,2.70,t) if g<0 else 0*t; hp=(8*ss(.35,.6,t)*ss(1,.7,t)) if g<0 else 26*ss(2.6,2.78,t); u=h(2.50,2.70) if g<0 else 0*t; a,q=ankle(col(g*.130+0*t,.035-.17*st),.06*u,hp+16*u,9*g+0*t); F[s]=(a,q,9*g+0*t,np.maximum(hp,0))
    p.fk(); legs(p,F)
    for s in'LR':
        g=SIDE[s]; tg=soft(P('Hand.'+s),1.3); fd=curve([(0,(.0,-.9,.1)),(.4,(-.45,-.85,.35)),(2.0,(-.4,-.85,.4)),(2.45,(-.3,-.8,.6)),(2.72,(.1,-1,.25)),(2.95,(.35,-.95,.1)),(3.5,(.2,-.8,-.5)),(4.2,(.05,-.5,-.9))],t)*[g,1,1]; pd=curve([(0,(-.7,-.2,-.5)),(.4,(-.8,.5,.0)),(2.45,(-.85,.45,.0)),(2.72,(-.2,-.5,-.9)),(2.95,(-.1,-.35,-1)),(4.2,(-.7,.4,-.5))],t)*[g,1,1]; arm(p,s,tg,(g*.9,.4,-.9),hand(s,fd,pd)); fingers(p,s,curve([(0,-6),(.35,28),(2.5,34),(2.74,-22),(2.95,-14),(3.4,2),(4.2,14)],t)+2*dang,curve([(0,30),(.35,46),(2.5,56),(2.74,6),(3.0,16),(4.2,26)],t),.3,curve([(0,8),(.35,32),(2.5,38),(2.74,-6),(4.2,10)],t))
    p.face['Snarl']=np.clip(curve([(0,.5),(.35,.2),(.7,.75),(1.4,.55),(1.9,.9),(2.35,.8),(2.55,.1),(2.95,.2),(3.3,.75),(4.2,.6)],t),0,1); p.face['Scream']=np.clip(curve([(0,.5),(.35,.7),(.65,.05),(1.9,0),(2.4,.1),(2.62,1),(2.85,.92),(3.15,.15),(3.4,0),(4.2,0)],t),0,1); finish('RoofThrow',p,False,sub=5,arms=True)
if __name__=='__main__': {'walk':walk,'run':run,'scream':scream,'stare':stare,'dance':dance,'grab':grab,'throw':throw}[sys.argv[1]]()
